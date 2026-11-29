SET search_path TO PETIT_MONDE,public;

--Esta primera parte es para limpieza
--para borrar roles si ya existen para ejecutar varias veces si se necesita

DO $$
BEGIN

    --para comprobar que existe el rol de "db_admin" en catalogo interno de sistema
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname= 'db_admin') THEN
        REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA PETIT MONDE FROM db_admin;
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

END $$





