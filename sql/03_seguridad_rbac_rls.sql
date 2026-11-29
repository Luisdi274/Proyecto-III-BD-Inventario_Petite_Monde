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
