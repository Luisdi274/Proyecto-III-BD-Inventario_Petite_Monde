DROP SCHEMA IF EXISTS PETIT_MONDE CASCADE;
CREATE SCHEMA PETIT_MONDE;
--siempre iniciamos eliminando en caso de existir para cuando se hagan pruebas y ejecutar desde cero

SET search_path TO PETIT_MONDE,public;
--nos ubicamos en el schema especifico para dinamismo


CREATE TABLE categoria(
    id_categoria SERIAL PRIMARY KEY,
    nombre_categoria VARCHAR(110) NOT NULL UNIQUE,
    descripcion VARCHAR(240)
);
/*primera tabla basado en el Anexo 1, esto porque por logica deberian primero existir las categorias y subcategorias para despues
almacenar ahi los productos*/

CREATE TABLE subcategorias(
    id_subcategoria SERIAL PRIMARY KEY,
    nombre_subcategoria VARCHAR(110) NOT NULL,
    id_categoria INT NOT NULL,
    --se pone esto, porque una subcategoria debe referencia una categoria
    CONSTRAINT fk_subcategoria FOREIGN KEY(id_categoria) REFERENCES categoria(id_categoria) ON UPDATE CASCADE ON DELETE RESTRICT,
    --en caso de que se actualice el id del padre se hace en cascada, pero no se pueden borrar categorias que tengan hijos
    CONSTRAINT criterio_unicidad_nombre_subcategoria UNIQUE (id_categoria,nombre_subcategoria)
    -- esta restriccion permite que una subcategoria se pueda repetir en distintas categorias, pero no en la misma. Por eso es fk compuesta
);

CREATE TABLE proveedores(
    id_proveedor SERIAL PRIMARY KEY,
    nombre_proveedor VARCHAR(150) NOT NULL UNIQUE,
    contacto_nombre_para_proveedor VARCHAR(120) NOT NULL,
    --es a la persona principal a la que se contacta para hablar con proveedor
    telefono_proveedor VARCHAR(35) NOT NULL,
    --aqui por el contexto, vamos a imponer que es un unico telefono de contacto
    --por eso mismo no se hace otra tabla, por no ser un atributo multivaluado
    pais_proveedor VARCHAR(70) NOT NULL DEFAULT 'Costa Rica'
    --pais de origen del proveedor, lo ponemos por defecto en Costa Rica
);
--es logico que la tabla de proveedores se cree antes que los productos, pues ellos son quienes manejan esos productos y se debe saber eso

CREATE TABLE almacenes(
    id_almacen SERIAL PRIMARY KEY,
    nombre_almacen VARCHAR(110) NOT NULL UNIQUE,
    ubicacion VARCHAR(200) NOT NULL,
    almacen_esta_activo BOOLEAN NOT NULL DEFAULT TRUE
    --dejamos por defecto establecido que el almacen si opera
);

CREATE TABLE productos(
    id_producto SERIAL PRIMARY KEY,
    sku VARCHAR(30) NOT NULL UNIQUE,
    nombre_producto VARCHAR(140) NOT NULL,
    id_subcategoria INT NOT NULL,  
    --sirve como fk normalizada (enlace a jerarquia normalizada)
    id_proveedor INT NOT NULL,
    --ayuda a conectar con proveedor principal
    --es un codigo de negocio unico por cada unidad o tipo de producto con sus variaciones
    costo_unitario NUMERIC(12,2) NOT NULL CHECK (costo_unitario>=0),
    precio_venta NUMERIC(12,2) NOT NULL CHECK (precio_venta>=costo_unitario),
    /*Hay una regla de negocio que especifica que el precio de venta no puede ser menor
    al costo de compra unitario*/
    CONSTRAINT fk_producto_en_subcategoria FOREIGN KEY (id_subcategoria) REFERENCES subcategorias(id_subcategoria)
    ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_producto_con_proveedor FOREIGN KEY (id_proveedor) REFERENCES proveedores(id_proveedor) ON UPDATE CASCADE ON DELETE RESTRICT

);


--como producto<-->almacen es una relacion N:M, se debe hacer la tabla intermedia

CREATE TABLE inventario_en_almacen(
    id_inventario SERIAL primary KEY,
    id_producto INT NOT NULL,
    id_almacen INT NOT NULL,

    --ahora debemos cumplir con 4 propiedades ACID
    --en este cao es para que una venta nunca permita que el inventario quede en valores negativos
    stock_actual INT NOT NULL DEFAULT 0 CHECK(stock_actual>=0),
    
    --una variable por si acaso para controlar el stock_minimo que debería haber
    stock_minimo INT NOT NULL DEFAULT 4 CHECK(stock_minimo >=0),
    --el enunciado menciona que la meta de inventario debe ser stock_optimo - stock_actual
    stock_optimo INT NOT NULL DEFAULT 20 CHECK (stock_optimo>=stock_minimo),
    ultimo_cambio_en_stock TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    --para seguir como cambian datos y mantener trazabilidad
    
    CONSTRAINT fk_inventario_producto FOREIGN KEY (id_producto)
    REFERENCES productos(id_producto) ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_inventario_almacen FOREIGN KEY(id_almacen) REFERENCES almacenes(id_almacen)
    ON UPDATE CASCADE ON DELETE RESTRICT,

    --ahora vamos a hacer una restriccion que diga que no pueden haber 2 filas duplicadas del mismo producto en el mismo almacen
    CONSTRAINT criterio_unicidad_producto_y_almacen UNIQUE (id_producto,id_almacen)


);


CREATE TABLE ventas(
    id_venta SERIAL PRIMARY KEY,  
    --se refiera numero de factura
    id_almacen INT NOT NULL,
    -- para fk y saber en que sucursal se da la venta
    fecha_venta TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    --se refiere a cuando se dio la venta
    usuario_registro VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    --auditoría de quien registró venta
    total_venta NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (total_venta>=0),
    CONSTRAINT fk_venta_almacen FOREIGN KEY (id_almacen) REFERENCES almacenes(id_almacen) ON UPDATE cascade on DELETE RESTRICT

);

CREATE TABLE detalle_ventas(
    id_detalle SERIAL PRIMARY KEY,
    id_venta INT NOT NULL,
    id_producto INT NOT NULL,
    cantidad INT NOT NULL CHECK (cantidad >0),
    --no se pueden ventas de 0 o negativas
    precio_unitario NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (precio_unitario>=0),
    --ahora vamos a tener una columna calculada automáticamente para no tener inconsistencias

    subtotal NUMERIC(14,2) GENERATED ALWAYS AS (cantidad*precio_unitario) STORED,

    CONSTRAINT fk_detalle_de_venta FOREIGN KEY (id_venta)
    REFERENCES ventas(id_venta) ON UPDATE CASCADE ON DELETE CASCADE,

    CONSTRAINT fk_detalle_producto FOREIGN KEY(id_producto) REFERENCES productos(id_producto) ON UPDATE CASCADE ON DELETE RESTRICT 

);

/*Ahora hacemos transferencias entre almacenes*/
CREATE TABLE transferencias(
    id_transferencia SERIAL PRIMARY KEY,
    id_almacen_origen INT NOT NULL,
    --sucursal que envia mercancia
    id_almacen_destino INT NOT NULL,
    --sucursal que recibe mercancia
    id_producto INT NOT NULL,
    cantidad INT NOT NULL CHECK (cantidad > 0),
    --cantidad movida de mercancía
    fecha_transferencia TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario_responsable VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    --control de ciclo de vida de la logística
    -- Ej: traslado de Cartago->San José
    estado VARCHAR(30) NOT NULL DEFAULT 'COMPLETADA'
        CHECK(estado IN('PENDIENTE','EN_TRANSITO','COMPLETADA','CANCELADA')),
    CONSTRAINT fk_transferencia_origen FOREIGN KEY (id_almacen_origen) REFERENCES almacenes(id_almacen),

    CONSTRAINT fk_transferencia_destino FOREIGN KEY (id_almacen_destino) REFERENCES almacenes(id_almacen),
    
    CONSTRAINT fk_transferencia_producto FOREIGN KEY (id_producto) REFERENCES productos(id_producto),
    --regla lógica: no se puede transferir mercancía de un almacén hacia sí mismo
    CONSTRAINT revision_almacenes_distintos CHECK (id_almacen_origen <> id_almacen_destino)
);

CREATE TABLE movimientos_en_inventario(
    id_movimiento SERIAL PRIMARY KEY,
    id_producto INT NOT NULL,
    --ese va a ser el producto afectado
    id_almacen INT NOT NULL,
    --almacen donde ocurrió el movimiento
    tipo_movimiento VARCHAR(30) NOT NULL CHECK(tipo_movimiento IN ('ENTRADA','SALIDA','TRANSFERENCIA_ENTRADA','TRANSFERENCIA_SALIDA')),
    cantidad INT NOT NULL CHECK(cantidad > 0),
    fecha_movimiento TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_referencia INT,
    usuario_responsable VARCHAR(110) NOT NULL DEFAULT CURRENT_USER,
    observaciones VARCHAR(255),

    CONSTRAINT fk_movimientos_producto FOREIGN KEY (id_producto) REFERENCES productos(id_producto),

    CONSTRAINT fk_movimiento_almacen FOREIGN KEY (id_almacen) REFERENCES almacenes(id_almacen)
    --esto se refiere a la persona que hizo el report

);


CREATE TABLE auditoria_reportes (
    id_auditoria SERIAL PRIMARY KEY,
    nombre_reporte VARCHAR(110) NOT NULL,
    --nombre del SP invocado
    parametros_usados TEXT,
    -- parametros de categoria y fecha consultados
    fecha_generacion TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario_ejecutor VARCHAR(110) NOT NULL DEFAULT CURRENT_USER
    --esto se refiere a la persona que hizo el reporte
);

/*AHORA VAMOS A HACER INDICES*/
CREATE INDEX idx_inventario_de_almacen ON inventario_en_almacen(id_almacen);
-- asi acelera la busqueda y aplica seguridad a nivel de fila

CREATE INDEX idx_mov_fecha_prod ON movimientos_en_inventario(fecha_movimiento,id_producto);
--Asi se acelera el reporte 2

CREATE INDEX idx_movimiento_almacen ON movimientos_en_inventario(id_almacen);
--acelera auditoría por sede


SET search_path TO PETIT_MONDE,public;

INSERT INTO categoria(nombre_categoria, descripcion) VALUES
('Electronica','Equipos de cómputo, monitores y periféricos tecnológicos'),
('Muebles', 'Mobiliario ergonómico y equipamiento de oficina'),             
('Accesorios', 'Cables, adaptadores y complementos de escritorio');

INSERT INTO subcategorias(id_categoria,nombre_subcategoria) VALUES
(1,'Monitores'),
(1,'Periféricos'),
(2,'Oficina'),
(3,'Periféricos'),
(3, 'Cables');

INSERT INTO proveedores (nombre_proveedor,contacto_nombre_para_proveedor,telefono_proveedor,pais_proveedor) VALUES
('Tech Supplies Co.', 'Carlos Ruiz', '+506 8888-1111', 'Costa Rica'),  
('Muebles & Confort', 'Ana Gómez',   '+506 8888-2222', 'Costa Rica'),  
('Importadora Global','Luis Mora',   '+506 8888-3333', 'Costa Rica');

INSERT INTO almacenes(nombre_almacen,ubicacion,almacen_esta_activo) VALUES
('Almacén Central', 'Cartago, Costa Rica', TRUE),   
('Bodega Norte',    'San José, Costa Rica', TRUE);  


INSERT INTO productos(sku,nombre_producto,id_subcategoria,id_proveedor,costo_unitario,precio_venta) VALUES
('ELE-101', 'Monitor Gamer 27" 144Hz',      1, 1, 200.00, 280.00), 
('ELE-102', 'Teclado Mecánico RGB',         2, 1,  45.00,  65.00), 
('OFF-201', 'Silla Ergonómica Ejecutiva',   3, 2, 130.00, 195.00), 
('OFF-202', 'Escritorio Ajustable de Pie',  3, 2, 240.00, 350.00), -- ID 4 (Para probar estado Agotado)
('ACC-301', 'Mousepad XL Antideslizante',   4, 3,   8.00,  15.00), 
('ACC-302', 'Cable HDMI 2.1 2m',            5, 3,   4.00,   8.00), 
('ELE-105', 'Cable DisplayPort 1.4',        5, 1,  12.00,  25.00); 


INSERT INTO inventario_en_almacen(id_producto,id_almacen,stock_actual,stock_minimo,stock_optimo) VALUES
(1, 1, 20,  5, 30),  
(2, 1,  8, 10, 25),  
(3, 1, 15,  3, 20),  
(4, 1,  0,  2, 10),  -- OFF-202: Agotado (0 unidades -> prueba manejo de ceros/nulos)
(7, 1, 35, 10, 40),  

(1, 2,  4,  5, 15), 
(5, 2, 50, 15, 60),  
(6, 2,  8, 12, 40),  
(7, 2, 18,  5, 25); 


INSERT INTO movimientos_en_inventario(id_producto,id_almacen,tipo_movimiento,cantidad,fecha_movimiento,observaciones) VALUES
(1, 1, 'ENTRADA', 30, '2026-01-05 09:00:00', 'Abastecimiento inicial Q1'),
(1, 1, 'SALIDA',  25, '2026-01-20 14:30:00', 'Despacho corporativo'),      
(1, 1, 'SALIDA',  20, '2026-02-18 11:15:00', 'Venta mostrador Cartago'),  
(2, 1, 'ENTRADA', 40, '2026-01-08 10:00:00', 'Abastecimiento inicial Q1'),
(2, 1, 'SALIDA',  18, '2026-02-10 16:00:00', 'Venta retail'),              
(2, 1, 'SALIDA',  10, '2026-03-12 13:45:00', 'Venta retail'),              
(7, 1, 'ENTRADA', 40, '2026-01-10 08:30:00', 'Abastecimiento cables'),
(7, 1, 'SALIDA',   3, '2026-03-05 15:20:00', 'Venta menor'),                
--aqui se usan ejemplos para almacen de San Jo´se para demostrar que hay independencia entre sedes
(5, 2, 'ENTRADA', 80, '2026-01-12 09:30:00', 'Ingreso Bodega Norte'),
(5, 2, 'SALIDA',  30, '2026-02-22 17:10:00', 'Despacho San José'),
(6, 2, 'ENTRADA', 50, '2026-01-15 10:45:00', 'Ingreso Bodega Norte'),
(6, 2, 'SALIDA',  42, '2026-03-18 12:05:00', 'Venta mayorista San José');



SET search_path TO PETIT_MONDE,public;

--Esta primera parte es para limpieza
--para borrar roles si ya existen para ejecutar varias veces si se necesita

DO $$
BEGIN

    --para comprobar que existe el rol de "db_admin" en catalogo interno de sistema
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname= 'db_admin') THEN
        REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA PETIT_MONDE FROM db_admin;
        REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA PETIT_MONDE FROM db_admin;
        REVOKE ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE FROM db_admin;
        REVOKE ALL PRIVILEGES ON SCHEMA PETIT_MONDE FROM db_admin;
    --esos revoke son para quitar todos los permisos angtes de borrar un rol

    --ahora borramos el rol
        DROP ROLE db_admin;
    END IF;

--ahora aplicamos eso pero al rol de 'inventory_manager'

    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='inventory_manager') THEN
        REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA PETIT_MONDE FROM inventory_manager;
        REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA PETIT_MONDE FROM inventory_manager;
        REVOKE ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE FROM inventory_manager;
        REVOKE ALL PRIVILEGES ON SCHEMA PETIT_MONDE FROM inventory_manager;

        DROP ROLE inventory_manager;
    END IF;

    --y de nuevo en rol de auditor
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname ='auditor') THEN
        REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA PETIT_MONDE FROM auditor;
        REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA PETIT_MONDE FROM auditor;
        REVOKE ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE FROM auditor;
        REVOKE ALL PRIVILEGES ON SCHEMA PETIT_MONDE FROM auditor;
        DROP ROLE auditor;
    END IF;

END $$;

/*ESTE BLOQUE AHORA COMO TAL SI ES DE LA CREACIÓN DE ROLES,osea el RBAC
*/

--primero creamos roles

CREATE ROLE db_admin;  
--este es el que tiene todos los permisos posibles, es admin de la BD
CREATE ROLE inventory_manager;
--gerente operativo de sucursal

CREATE ROLE auditor;
--este solo mira datos, no los puede modificar


--ahora al usuario actual le damos permiso para poder cambiar entre estos 3 roles para verificar su funcionamiento
GRANT db_admin, inventory_manager, auditor TO CURRENT_USER;


/* ESTA SIGUIENTE PARTE ES PARA APLICAR EL PRINCIPIO DE MÍNIMO PRIVILEGIO
basicamente aqui en este momento quitamos todos los permisos de momento en tablas y funciones sobre esquema*/

REVOKE ALL ON SCHEMA PETIT_MONDE FROM public;
REVOKE ALL ON ALL TABLES IN SCHEMA PETIT_MONDE FROM public;

REVOKE ALL ON ALL SEQUENCES IN SCHEMA PETIT_MONDE FROM public;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE FROM public;



/*AHORA ESTE BLOQUE DE ASIGNACIÓN DE PERMISOS GRANULARES*/

GRANT ALL PRIVILEGES ON SCHEMA PETIT_MONDE TO db_admin;                  
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA PETIT_MONDE TO db_admin;     
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA PETIT_MONDE TO db_admin;  
GRANT ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE TO db_admin;  
--todo ese bloque es para el rol de db_admin

--el siguiente bloque es para permisos del rol de inventory_manager
GRANT USAGE ON SCHEMA PETIT_MONDE TO inventory_manager;  --permiso para uso

--EN TABLAS RELACIONADAS A CATALOGO E INFO DE PRODUCTOS SOLO PUEDE LEER
GRANT SELECT ON categoria, subcategorias, proveedores, almacenes, productos TO inventory_manager;

GRANT SELECT, INSERT, UPDATE ON inventario_en_almacen, ventas, detalle_ventas, transferencias, movimientos_en_inventario TO inventory_manager;
--damos persmiso para todo excepto borrar


--al inventory manager le damos permiso de leer e insertar para los reportes, sino no salen bien
GRANT SELECT, INSERT ON auditoria_reportes TO inventory_manager;

-- Permiso sobre secuencias, sirve para generar id automáticamente
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA PETIT_MONDE TO inventory_manager;

-- Permiso para ejecutar las funciones/procedimientos almacenados (ventas, transferencias y reportes):
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA PETIT_MONDE TO inventory_manager;

ALTER DEFAULT PRIVILEGES IN SCHEMA PETIT_MONDE GRANT EXECUTE ON FUNCTIONS TO inventory_manager, db_admin;


-- y ahora este bloque es para los permisos del último rol (auditor)
GRANT USAGE ON SCHEMA PETIT_MONDE TO auditor; -- Puede entrar al esquema.
GRANT SELECT ON ALL TABLES IN SCHEMA PETIT_MONDE TO auditor;




/*ESTA ULTIMA PARTE ES PARA APLICAR LA SEGURIDAD A NIVEL DE FILA
esto sirve para que cada se filtren las filas especificas de alguna tabla puede ser cambiada o visata por cada rol, por lo mismo es seguridad.
*/

ALTER TABLE inventario_en_almacen ENABLE ROW LEVEL SECURITY;
--RLS en esta tabla


ALTER TABLE inventario_en_almacen FORCE ROW LEVEL SECURITY;
--al forzar, hacemos que el que cree la tabla o su dueño tambien se le aplique el RLS. Para mantener estricto el proceso.


--quitar política en 'inventario_en_almacen' en caso de que ya exista
DROP POLICY IF EXISTS politica_inventario_por_almacen ON inventario_en_almacen;

--ahora si creamos esa política
CREATE POLICY politica_inventario_por_almacen ON inventario_en_almacen FOR ALL USING(
    pg_has_role(current_user,'db_admin','member') 
    OR pg_has_role(current_user,'auditor','member')
    --el using es para condicion de leer o modificar filas existentes, en caso de que usuario sea db_admin o auditor, entonces es TRUE
    OR(
        pg_has_role(current_user, 'inventory_manager', 'member')
        AND( 
            NULLIF(current_setting('app.almacen_id',true),'') IS NULL 
            OR id_almacen = NULLIF(current_setting('app.almacen_id',true),'')::INT
        )
    )
)
WITH CHECK (
    --srive para usar de condicion de insertar o guardar cambios
    pg_has_role(current_user, 'db_admin', 'member')
    OR (
        pg_has_role(current_user, 'inventory_manager','member')
        AND(
            NULLIF(current_setting('app.almacen_id', true),'') IS NULL
        OR id_almacen= NULLIF(current_setting('app.almacen_id',true),'')::INT
        )
    )
);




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



SET search_path TO PETIT_MONDE,public;



CREATE OR REPLACE FUNCTION sp_reporte_valoracion_reabastecimiento(
    p_almacen_id    INT,
    p_margen_alerta NUMERIC
) RETURNS TABLE (
    sku                 VARCHAR,
    producto            VARCHAR,
    stock_actual        INT,
    stock_minimo        INT,
    stock_optimo        INT,
    costo_unitario      NUMERIC,
    valor_inventario    NUMERIC,
    estado              TEXT,
    cantidad_a_pedir    INT,
    costo_reabastecer   NUMERIC
)
LANGUAGE plpgsql
SET search_path TO PETIT_MONDE,public
AS $$
DECLARE
    v_margen NUMERIC;
BEGIN
    -- validacion de parametros
    IF p_almacen_id IS NULL THEN
        RAISE EXCEPTION 'Reporte valoracion: el almacen no puede ser nulo';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM almacenes WHERE id_almacen = p_almacen_id) THEN
        RAISE EXCEPTION 'Reporte valoracion: el almacen % no existe', p_almacen_id;
    END IF;

    v_margen := COALESCE(p_margen_alerta, 0);
    IF v_margen < 0 THEN
        RAISE EXCEPTION 'Reporte valoracion: el margen de alerta no puede ser negativo';
    END IF;

    -- tabla temporal con el calculo
    DROP TABLE IF EXISTS tmp_valoracion;
    CREATE TEMP TABLE tmp_valoracion ON COMMIT DROP AS
    SELECT
        p.sku,
        p.nombre_producto                                   AS producto,
        COALESCE(i.stock_actual, 0)                         AS stock_actual,
        COALESCE(i.stock_minimo, 0)                         AS stock_minimo,
        COALESCE(i.stock_optimo, 0)                         AS stock_optimo,
        COALESCE(p.costo_unitario, 0)                       AS costo_unitario,
        COALESCE(i.stock_actual, 0) * COALESCE(p.costo_unitario, 0) AS valor_inventario,
        CASE
            WHEN COALESCE(i.stock_actual, 0) = 0
                THEN 'AGOTADO'
            WHEN COALESCE(i.stock_actual, 0) <= COALESCE(i.stock_minimo, 0)
                THEN 'CRITICO'
            WHEN COALESCE(i.stock_actual, 0) <= COALESCE(i.stock_minimo, 0) * (1 + v_margen / 100.0)
                THEN 'ALERTA'
            ELSE 'OK'
        END                                                 AS estado,
        GREATEST(COALESCE(i.stock_optimo, 0) - COALESCE(i.stock_actual, 0), 0) AS cantidad_a_pedir
    FROM inventario_en_almacen i
    JOIN productos p ON p.id_producto = i.id_producto
    WHERE i.id_almacen = p_almacen_id;

    INSERT INTO auditoria_reportes(nombre_reporte, parametros_usados)
    VALUES ('sp_reporte_valoracion_reabastecimiento',
            'almacen_id=' || p_almacen_id || ', margen_alerta=' || v_margen);

    RETURN QUERY
    SELECT t.sku::VARCHAR, t.producto::VARCHAR, t.stock_actual, t.stock_minimo, t.stock_optimo,
           t.costo_unitario, t.valor_inventario, t.estado::TEXT, t.cantidad_a_pedir,
           (t.cantidad_a_pedir * t.costo_unitario)
      FROM tmp_valoracion t
     ORDER BY CASE t.estado WHEN 'AGOTADO' THEN 1 WHEN 'CRITICO' THEN 2 WHEN 'ALERTA' THEN 3 ELSE 4 END,
              t.sku;
END;
$$;




CREATE OR REPLACE FUNCTION sp_reporte_rotacion_inventario(
    p_fecha_inicio  DATE,
    p_fecha_fin     DATE,
    p_categoria_id  INT
) RETURNS TABLE (
    sku                 VARCHAR,
    producto            VARCHAR,
    categoria           VARCHAR,
    unidades_salida     BIGINT,
    valor_salida        NUMERIC,
    stock_actual_total  BIGINT,
    indice_rotacion     NUMERIC,
    porcentaje_acumulado NUMERIC,
    clasificacion_abc   CHAR(1)
)
LANGUAGE plpgsql
SET search_path TO PETIT_MONDE,public
AS $$
BEGIN
    -- validacion de parametros
    IF p_fecha_inicio IS NULL OR p_fecha_fin IS NULL THEN
        RAISE EXCEPTION 'Reporte rotacion: las fechas no pueden ser nulas';
    END IF;

    
    IF p_fecha_inicio > p_fecha_fin THEN
        RAISE EXCEPTION 'La fecha de inicio no puede ser mayor a la fecha de fin';
    END IF;

    IF p_categoria_id IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_categoria_id) THEN
        RAISE EXCEPTION 'Reporte rotacion: la categoria % no existe', p_categoria_id;
    END IF;

   
    DROP TABLE IF EXISTS tmp_salidas;
    CREATE TEMP TABLE tmp_salidas ON COMMIT DROP AS
    SELECT
        p.id_producto,
        p.sku,
        p.nombre_producto,
        c.nombre_categoria,
        COALESCE(SUM(m.cantidad), 0)                          AS unidades_salida,
        COALESCE(SUM(m.cantidad), 0) * p.costo_unitario       AS valor_salida,
        COALESCE((SELECT SUM(i.stock_actual) FROM inventario_en_almacen i
                   WHERE i.id_producto = p.id_producto), 0)   AS stock_actual_total
    FROM productos p
    JOIN subcategorias s ON s.id_subcategoria = p.id_subcategoria
    JOIN categoria c     ON c.id_categoria    = s.id_categoria
    LEFT JOIN movimientos_en_inventario m
           ON m.id_producto = p.id_producto
          AND m.tipo_movimiento = 'SALIDA'
          AND m.fecha_movimiento >= p_fecha_inicio
          AND m.fecha_movimiento <  (p_fecha_fin + 1)
    WHERE c.id_categoria = COALESCE(p_categoria_id, c.id_categoria)
    GROUP BY p.id_producto, p.sku, p.nombre_producto, c.nombre_categoria, p.costo_unitario;

    
    DROP TABLE IF EXISTS tmp_abc;
    CREATE TEMP TABLE tmp_abc ON COMMIT DROP AS
    SELECT
        t.*,
        COALESCE(
            100.0 * SUM(t.valor_salida) OVER (ORDER BY t.valor_salida DESC, t.sku)
                  / NULLIF(SUM(t.valor_salida) OVER (), 0),
            100) AS pct_acumulado,
        COALESCE(
            100.0 * COALESCE(SUM(t.valor_salida) OVER (ORDER BY t.valor_salida DESC, t.sku
                                  ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0)
                  / NULLIF(SUM(t.valor_salida) OVER (), 0),
            0) AS pct_previo
    FROM tmp_salidas t;

    INSERT INTO auditoria_reportes(nombre_reporte, parametros_usados)
    VALUES ('sp_reporte_rotacion_inventario',
            'fecha_inicio=' || p_fecha_inicio || ', fecha_fin=' || p_fecha_fin
            || ', categoria_id=' || COALESCE(p_categoria_id::TEXT, 'TODAS'));

    RETURN QUERY
    SELECT a.sku::VARCHAR,
           a.nombre_producto::VARCHAR,
           a.nombre_categoria::VARCHAR,
           a.unidades_salida::BIGINT,
           a.valor_salida,
           a.stock_actual_total::BIGINT,
           ROUND(a.unidades_salida::NUMERIC / NULLIF(a.stock_actual_total, 0), 2),
           ROUND(a.pct_acumulado, 2),
           (CASE WHEN a.unidades_salida = 0 THEN 'C'
                 WHEN a.pct_previo < 80 THEN 'A'
                 WHEN a.pct_previo < 95 THEN 'B'
                 ELSE 'C' END)::CHAR(1)
      FROM tmp_abc a
     ORDER BY a.valor_salida DESC, a.sku;
END;
$$;




SET search_path TO PETIT_MONDE,public;




DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #1: db_admin consulta productos...'; END $$;
SET ROLE db_admin;
SELECT sku, nombre_producto, precio_venta FROM productos ORDER BY id_producto;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #2: checkout exitoso de 2 productos en almacen 1...'; END $$;
SET ROLE inventory_manager;
SELECT sp_checkout_venta(1, ARRAY[1,2], ARRAY[2,3]) AS id_venta;
SELECT p.sku, i.stock_actual FROM inventario_en_almacen i
  JOIN productos p USING (id_producto)
 WHERE i.id_almacen = 1 AND i.id_producto IN (1,2) ORDER BY p.sku;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #3: checkout con stock insuficiente (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM sp_checkout_venta(1, ARRAY[2,1], ARRAY[1,500]);
    RAISE NOTICE 'ERROR: la venta no debio permitirse';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;

SELECT p.sku, i.stock_actual FROM inventario_en_almacen i
  JOIN productos p USING (id_producto)
 WHERE i.id_almacen = 1 AND i.id_producto = 2;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #4: reporte valoracion almacen 1 margen 20...'; END $$;
SET ROLE inventory_manager;
SELECT * FROM sp_reporte_valoracion_reabastecimiento(1, 20);
RESET ROLE;

-- PRUEBA 5: transferencia exitosa Cartago -> San Jose
DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #5: transferencia de 5 monitores del almacen 1 al 2...'; END $$;
SET ROLE inventory_manager;
SELECT sp_transferencia_dual(1, 2, 1, 5) AS id_transferencia;
SELECT id_almacen, stock_actual FROM inventario_en_almacen WHERE id_producto = 1 ORDER BY id_almacen;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #6: transferencia sin stock suficiente (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM sp_transferencia_dual(1, 2, 4, 3);
    RAISE NOTICE 'ERROR: la transferencia no debio permitirse';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #7: transferencia al mismo almacen (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM sp_transferencia_dual(1, 1, 1, 1);
    RAISE NOTICE 'ERROR: la transferencia no debio permitirse';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #8: checkout de producto que no esta en el almacen (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM sp_checkout_venta(2, ARRAY[3], ARRAY[1]);
    RAISE NOTICE 'ERROR: la venta no debio permitirse';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #9: auditor intenta hacer un checkout (debe fallar)...'; END $$;
SET ROLE auditor;
DO $$
BEGIN
    PERFORM sp_checkout_venta(1, ARRAY[1], ARRAY[1]);
    RAISE NOTICE 'ERROR: el auditor no deberia poder vender';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #10: reporte valoracion almacen 2 con margen nulo...'; END $$;
SET ROLE inventory_manager;
SELECT * FROM sp_reporte_valoracion_reabastecimiento(2, NULL);
RESET ROLE;

-- PRUEBA 11: reporte de rotacion de todas las categorias
DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #11: rotacion de todas las categorias en 2026...'; END $$;
SET ROLE inventory_manager;
SELECT * FROM sp_reporte_rotacion_inventario('2026-01-01', '2026-12-31', NULL);
RESET ROLE;

-- PRUEBA 12: reporte de rotacion de una sola categoria
DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #12: rotacion solo de la categoria 1 (Electronica)...'; END $$;
SET ROLE inventory_manager;
SELECT * FROM sp_reporte_rotacion_inventario('2026-01-01', '2026-03-31', 1);
RESET ROLE;

-- PRUEBA 13: 
DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #13: rotacion con categoria inexistente (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM * FROM sp_reporte_rotacion_inventario('2026-01-01', '2026-12-31', 999);
    RAISE NOTICE 'ERROR: debio fallar por categoria inexistente';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;

-- PRUEBA 14: 
DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #14: rotacion con fecha inicio mayor a fecha fin (debe fallar)...'; END $$;
SET ROLE inventory_manager;
DO $$
BEGIN
    PERFORM * FROM sp_reporte_rotacion_inventario('2026-12-31', '2026-01-01', NULL);
    RAISE NOTICE 'ERROR: debio fallar por fechas invertidas';
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Fallo esperado: %', SQLERRM;
END $$;
RESET ROLE;


DO $$ BEGIN RAISE NOTICE 'Ejecutando Prueba #15: auditor consulta bitacora de transferencia y auditoria de reportes...'; END $$;
SET ROLE auditor;
SELECT id_movimiento, id_almacen, tipo_movimiento, cantidad, id_referencia
  FROM movimientos_en_inventario
 WHERE tipo_movimiento LIKE 'TRANSFERENCIA%' ORDER BY id_movimiento;
SELECT nombre_reporte, parametros_usados, usuario_ejecutor FROM auditoria_reportes ORDER BY id_auditoria;
RESET ROLE;
