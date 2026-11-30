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