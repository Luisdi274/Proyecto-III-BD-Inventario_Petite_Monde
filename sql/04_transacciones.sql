SET search_path TO PETIT_MONDE, public;

/*HACEMOS UNA FUNCION TRANSACCIONAL: esta va a recibir el id del almacen, ademas de un array con los IDS de productos y arreglo con cantidades de todos los productso
Retorna ID de la venta*/

CREATE OR REPLACE FUNCTION checkout_en_venta(
    p_id_almacen INT,
    p_productos INT[],
    p_cantidades INT[]
) RETURNS INT
LANGUAGE plpgsql
SET search_path TO PETIT_MONDE, public
AS $$
DECLARE
    v_id_venta   INT;      
    --esto es lo que guarda el id serial de nueva venta         
    v_i          INT;  
    --indice para recorrer arreglos, como en un lenguaje como python             
    v_prod       INT; 
    --id de producto en cada vuelta           
    v_cant       INT;    
    --id de cantidad en cada vuelta           
    v_stock      INT;              
    --stock disponible en almacen 
    v_precio     NUMERIC(12,2); 
    -- precio de venta oficial obtenido de tabla de productos   
    v_total      NUMERIC(14,2) := 0;
    --contador del total del monto de la factura
BEGIN
    --primero tenemos que confirma que ninguna entrada este vacía
    IF p_id_almacen IS NULL OR p_productos IS NULL or p_cantidades IS NULL THEN
        RAISE EXCEPTION 'Error: ningun parámetro puede ser nulo';
    END IF;

    --ademas de eso, debemos comprobar que los arreglos no esten vacios, es decir que tengan al menos un elemento/producto
    IF COALESCE(array_length(p_productos,1),0)=0
    --coalesce lo que hace es devolver la primera entrada que no sea nula
        OR array_length(p_productos,1)<>COALESCE(array_length(p_cantidades,1),0) THEN
            RAISE EXCEPTION 'Error: la lista de productos y la de cantidades deben tener el mismo tamano y no estar vacias';
    END IF;

    --ahora debemos comprobar que la sucursal exista y que claramente este operando
    IF NOT EXISTS(SELECT 1 FROM almacenes WHERE id_almacen=p_id_almacen AND almacen_esta_activo) THEN
        RAISE EXCEPTION 'Error: el almacen % no existe o esta inactivo',p_id_almacen;
    END IF;

    --ahora insertar cabecera de factura con total 0 temporal y guardar su ID
     INSERT INTO ventas(id_almacen) VALUES (p_id_almacen)
     RETURNING id_venta INTO v_id_venta;

     --luego tendremos que recorrer cada posicion de los arreglos (hasta su ultimo elemento)
     FOR v_i IN 1 .. array_length(p_productos,1) LOOP
     v_prod :=p_productos[v_i];
     v_cant :=p_cantidades[v_i];

     IF v_prod IS NULL OR v_cant IS NULL OR v_cant<=0 THEN
        RAISE EXCEPTION 'Error: producto o cantidad invalida en posicion %',v_i;
    END IF;


    --esta parte es para hacer consultas del stock y su precio
    SELECT i.stock_actual, p.precio_venta
        INTO v_stock, v_precio
        FROM inventario_en_almacen i
        JOIN productos p ON p.id_producto = i.id_producto
        WHERE i.id_producto = v_prod
        AND i.id_almacen  = p_id_almacen
        FOR UPDATE OF i;


    --si esa consulta no tiene filas, no hay productos en ese almacen específico
    IF NOT FOUND THEN
        RAISE EXCEPTION 'error: el producto buscado % no existe en el almacen %',v_prod,p_id_almacen;
    END IF;

    --guardar linea en detalle_ventas
    INSERT INTO detalle_ventas(id_venta,id_producto,cantidad,precio_unitario)
    VALUES(v_id_venta,v_prod,v_cant,v_precio);

    --y ahora restamos las unidades vendidas para actualizar inventario en almacen
    UPDATE inventario_en_almacen
        SET stock_actual=stock_actual-v_cant,
        ultimo_cambio_en_stock=CURRENT_TIMESTAMP
        WHERE id_producto=v_prod AND id_almacen=p_id_almacen;


    INSERT INTO movimientos_en_inventario (id_producto,id_almacen,tipo_movimiento,cantidad,id_referencia,observaciones)
    VALUES (v_prod,p_id_almacen,'SALIDA',v_cant,v_id_venta, 'Venta #' || v_id_venta);

    --sumar monto total de esa linea 
    v_total :=v_total+ (v_cant* v_precio);
    END LOOP;

    UPDATE ventas SET total_venta= v_total WHERE id_venta=v_id_venta;

    RETURN v_id_venta
END;
$$;



