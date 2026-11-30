SET search_path TO PETIT_MONDE, public;

/*HACEMOS UNA FUNCION TRANSACCIONAL: esta va a recibir el id del almacen, ademas de un array con los IDS de productos y arreglo con cantidades de todos los productso
Retorna ID de la venta*/

CREATE OR REPLACE FUNCTION sp_checkout_venta(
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

    IF v_stock < v_cant THEN
        RAISE EXCEPTION 'Error: stock insuficiente del producto % (disponible %,solicitado %)', v_prod, v_stock, v_cant;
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

    RETURN v_id_venta;
END;
$$;



CREATE OR REPLACE FUNCTION sp_transferencia_dual(
    p_id_origen   INT,
    p_id_destino  INT,
    p_id_producto INT,
    p_cantidad    INT
) RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO PETIT_MONDE, public
AS $$
DECLARE
    v_stock_origen  INT; -- Stock disponible en la bodega que envía la mercancía.
    v_id_transf     INT; -- ID autoincremental de la transferencia generada.
BEGIN
    -- 1. Validamos que ningún parámetro venga nulo.
    IF p_id_origen IS NULL OR p_id_destino IS NULL OR p_id_producto IS NULL OR p_cantidad IS NULL THEN
        RAISE EXCEPTION 'Transferencia: ningun parametro puede ser nulo';
    END IF;

    -- 2. Validamos que la cantidad a trasladar sea positiva.
    IF p_cantidad <= 0 THEN
        RAISE EXCEPTION 'Transferencia: la cantidad debe ser mayor a cero';
    END IF;

    -- 3. Validamos regla de negocio: no se puede transferir de un almacén hacia sí mismo.
    IF p_id_origen = p_id_destino THEN
        RAISE EXCEPTION 'Transferencia: el almacen de origen y el de destino no pueden ser el mismo';
    END IF;

    -- 4. Verificamos que ambos almacenes existan y estén activos (el conteo debe dar 2).
    IF (SELECT COUNT(*) FROM almacenes
         WHERE id_almacen IN (p_id_origen, p_id_destino) AND almacen_esta_activo) <> 2 THEN
        RAISE EXCEPTION 'Transferencia: los dos almacenes deben existir y estar activos';
    END IF;

    -- 5. Verificamos que el producto exista en el catálogo maestro.
    IF NOT EXISTS (SELECT 1 FROM productos WHERE id_producto = p_id_producto) THEN
        RAISE EXCEPTION 'Transferencia: el producto % no existe', p_id_producto;
    END IF;

    -- 6. Si el producto nunca había estado en el almacén destino, creamos su registro en 0.
    --    'ON CONFLICT DO NOTHING' evita error si el producto ya existía en esa sede.
    INSERT INTO inventario_en_almacen(id_producto, id_almacen, stock_actual)
    VALUES (p_id_producto, p_id_destino, 0)
    ON CONFLICT (id_producto, id_almacen) DO NOTHING;

    -- 7. Bloqueamos ambas filas de inventario (origen y destino) ordenadas por id_almacen
    --    para prevenir bloqueos mutuos (deadlocks) entre transacciones simultáneas.
    PERFORM 1
       FROM inventario_en_almacen
      WHERE id_producto = p_id_producto
        AND id_almacen IN (p_id_origen, p_id_destino)
      ORDER BY id_almacen
      FOR UPDATE;

    -- 8. Leemos el inventario actual en la bodega de origen.
    SELECT stock_actual INTO v_stock_origen
      FROM inventario_en_almacen
     WHERE id_producto = p_id_producto AND id_almacen = p_id_origen;

    -- Si el producto ni siquiera está registrado en origen, abortamos.
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Transferencia: el producto % no existe en el almacen de origen %', p_id_producto, p_id_origen;
    END IF;

    -- Si no hay suficientes unidades para enviar, lanzamos error y se revierte todo.
    IF v_stock_origen < p_cantidad THEN
        RAISE EXCEPTION 'Transferencia: stock insuficiente en origen (disponible %, solicitado %)',
            v_stock_origen, p_cantidad;
    END IF;

    -- 9. Restamos las unidades en el almacén de origen.
    UPDATE inventario_en_almacen
       SET stock_actual = stock_actual - p_cantidad,
           ultimo_cambio_en_stock = CURRENT_TIMESTAMP
     WHERE id_producto = p_id_producto AND id_almacen = p_id_origen;

    -- 10. Sumamos exactamente las mismas unidades en el almacén de destino.
    UPDATE inventario_en_almacen
       SET stock_actual = stock_actual + p_cantidad,
           ultimo_cambio_en_stock = CURRENT_TIMESTAMP
     WHERE id_producto = p_id_producto AND id_almacen = p_id_destino;

    -- 11. Guardamos el registro oficial de la transferencia y obtenemos su ID.
    INSERT INTO transferencias(id_almacen_origen, id_almacen_destino, id_producto, cantidad)
    VALUES (p_id_origen, p_id_destino, p_id_producto, p_cantidad)
    RETURNING id_transferencia INTO v_id_transf;

    -- 12. Insertamos la doble bitácora en movimientos_en_inventario:
    --     un asiento de salida en origen y un asiento de entrada en destino.
    INSERT INTO movimientos_en_inventario
        (id_producto, id_almacen, tipo_movimiento, cantidad, id_referencia, observaciones)
    VALUES
        (p_id_producto, p_id_origen,  'TRANSFERENCIA_SALIDA',  p_cantidad, v_id_transf,
         'Transferencia #' || v_id_transf || ' hacia almacen ' || p_id_destino),
        (p_id_producto, p_id_destino, 'TRANSFERENCIA_ENTRADA', p_cantidad, v_id_transf,
         'Transferencia #' || v_id_transf || ' desde almacen ' || p_id_origen);

    -- Retornamos el ID de la transferencia completada.
    RETURN v_id_transf;
END;
$$;