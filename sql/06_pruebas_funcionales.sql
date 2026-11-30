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