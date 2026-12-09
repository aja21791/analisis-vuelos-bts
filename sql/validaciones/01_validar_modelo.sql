-- Proyecto BTS - 14.2: validación de la estructura inicial.
-- Solo consultas y comprobaciones; no altera objetos ni datos.

SELECT current_database() AS base_datos, current_user AS usuario;

WITH esperadas(tabla, columnas) AS (
    VALUES
        ('dim_fecha', 10),
        ('dim_aerolinea', 4),
        ('dim_aeropuerto', 11),
        ('dim_franja_horaria', 4),
        ('dim_cancelacion', 3),
        ('dim_clima', 13),
        ('fact_vuelo', 42)
)
SELECT e.tabla, e.columnas AS esperadas, COUNT(c.column_name) AS obtenidas,
       COUNT(c.column_name) = e.columnas AS correcto
FROM esperadas e
LEFT JOIN information_schema.columns c
  ON c.table_schema = 'public' AND c.table_name = e.tabla
GROUP BY e.tabla, e.columnas
ORDER BY e.tabla;

SELECT conrelid::regclass AS tabla, conname AS restriccion,
       pg_get_constraintdef(oid) AS definicion, convalidated AS validada
FROM pg_constraint
WHERE conrelid IN (
    'public.dim_fecha'::regclass, 'public.dim_aerolinea'::regclass,
    'public.dim_aeropuerto'::regclass, 'public.dim_franja_horaria'::regclass,
    'public.dim_cancelacion'::regclass, 'public.dim_clima'::regclass,
    'public.fact_vuelo'::regclass
) AND contype IN ('p', 'f', 'u')
ORDER BY conrelid::regclass::text, conname;

SELECT 'dim_fecha' AS tabla, COUNT(*) AS registros FROM public.dim_fecha
UNION ALL
SELECT 'dim_aerolinea' AS tabla, COUNT(*) AS registros FROM public.dim_aerolinea
UNION ALL
SELECT 'dim_aeropuerto' AS tabla, COUNT(*) AS registros FROM public.dim_aeropuerto
UNION ALL
SELECT 'dim_franja_horaria' AS tabla, COUNT(*) AS registros FROM public.dim_franja_horaria
UNION ALL
SELECT 'dim_cancelacion' AS tabla, COUNT(*) AS registros FROM public.dim_cancelacion
UNION ALL
SELECT 'dim_clima' AS tabla, COUNT(*) AS registros FROM public.dim_clima
UNION ALL
SELECT 'fact_vuelo' AS tabla, COUNT(*) AS registros FROM public.fact_vuelo;

-- Fallar explícitamente si la estructura inicial no coincide con el diseño.
DO $$
DECLARE
    v_tablas REGCLASS[] := ARRAY[
        'public.dim_fecha'::regclass, 'public.dim_aerolinea'::regclass, 'public.dim_aeropuerto'::regclass, 'public.dim_franja_horaria'::regclass, 'public.dim_cancelacion'::regclass, 'public.dim_clima'::regclass, 'public.fact_vuelo'::regclass
    ];
    v_pk INTEGER;
    v_fk INTEGER;
    v_fk_fact INTEGER;
BEGIN
    IF EXISTS (
        SELECT 1 FROM (VALUES
        ('dim_fecha', 10),
        ('dim_aerolinea', 4),
        ('dim_aeropuerto', 11),
        ('dim_franja_horaria', 4),
        ('dim_cancelacion', 3),
        ('dim_clima', 13),
        ('fact_vuelo', 42)
        ) e(tabla, columnas)
        WHERE e.columnas <> (
            SELECT COUNT(*) FROM information_schema.columns c
            WHERE c.table_schema = 'public' AND c.table_name = e.tabla
        )
    ) THEN
        RAISE EXCEPTION 'Cantidad de columnas distinta de la esperada';
    END IF;

    SELECT COUNT(*) FILTER (WHERE contype = 'p'),
           COUNT(*) FILTER (WHERE contype = 'f'),
           COUNT(*) FILTER (WHERE contype = 'f' AND conrelid = 'public.fact_vuelo'::regclass)
    INTO v_pk, v_fk, v_fk_fact
    FROM pg_constraint WHERE conrelid = ANY(v_tablas);

    IF v_pk <> 7 OR v_fk <> 10 OR v_fk_fact <> 9 OR EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = ANY(v_tablas) AND NOT convalidated
    ) THEN
        RAISE EXCEPTION 'Restricciones incorrectas: PK=%, FK=%, FK hechos=%', v_pk, v_fk, v_fk_fact;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.fact_vuelo'::regclass
          AND conname = 'uq_vuelo' AND contype = 'u'
          AND pg_get_constraintdef(oid) =
            'UNIQUE (fecha_key, aerolinea_key, fl_num, origen_key, destino_key, crs_dep_time)'
    ) THEN
        RAISE EXCEPTION 'No se encontró la llave natural esperada';
    END IF;

    RAISE NOTICE 'Modelo validado: 7 tablas, 7 PK, 10 FK (9 en fact_vuelo).';
END $$;
