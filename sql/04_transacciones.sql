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

       

