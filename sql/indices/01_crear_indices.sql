-- BTS | Indices secundarios del diseno original BI Analyst 1 (Alvaro Socop).
-- Data Engineer 2 | Actividad 14.5 | Ejecutar despues de la carga.
-- No ejecutar con --single-transaction: el archivo controla sus transacciones.
BEGIN;
CREATE INDEX IF NOT EXISTS ix_fact_fecha ON public.fact_vuelo (fecha_key);
CREATE INDEX IF NOT EXISTS ix_fact_aerolinea ON public.fact_vuelo (aerolinea_key);
CREATE INDEX IF NOT EXISTS ix_fact_origen ON public.fact_vuelo (origen_key);
CREATE INDEX IF NOT EXISTS ix_fact_destino ON public.fact_vuelo (destino_key);

-- IF NOT EXISTS no garantiza que el indice previo sea equivalente.
DO $validacion$
DECLARE
    n integer;
BEGIN
    SELECT count(*) INTO n
    FROM (VALUES ('ix_fact_fecha','fecha_key'),('ix_fact_aerolinea','aerolinea_key'),
         ('ix_fact_origen','origen_key'),('ix_fact_destino','destino_key')) e(nombre,columna)
    JOIN pg_catalog.pg_class t ON t.oid='public.fact_vuelo'::regclass
    JOIN pg_catalog.pg_attribute a ON a.attrelid=t.oid AND a.attname=e.columna AND NOT a.attisdropped
    JOIN pg_catalog.pg_index i ON i.indrelid=t.oid AND i.indkey[0]=a.attnum
    JOIN pg_catalog.pg_class idx ON idx.oid=i.indexrelid AND idx.relname=e.nombre
    JOIN pg_catalog.pg_am am ON am.oid=idx.relam AND am.amname='btree'
    WHERE i.indisvalid AND i.indisready AND i.indislive
        AND NOT i.indisunique AND i.indnkeyatts=1 AND i.indnatts=1
        AND i.indpred IS NULL AND i.indexprs IS NULL;
    RAISE NOTICE 'Indices secundarios correctos: %/4',n;
    IF n<>4 THEN RAISE EXCEPTION 'Indices secundarios incompatibles'; END IF;
END;
$validacion$;
COMMIT;

-- Actualizacion de estadisticas para el optimizador.
ANALYZE public.dim_fecha;
ANALYZE public.dim_aerolinea;
ANALYZE public.dim_aeropuerto;
ANALYZE public.dim_franja_horaria;
ANALYZE public.dim_cancelacion;
ANALYZE public.dim_clima;
ANALYZE public.fact_vuelo;

SELECT indexname AS indice,indexdef AS definicion
FROM pg_catalog.pg_indexes
WHERE schemaname='public' AND tablename='fact_vuelo'
  AND indexname IN ('ix_fact_fecha','ix_fact_aerolinea','ix_fact_origen','ix_fact_destino')
ORDER BY indexname;

SELECT c.relname AS tabla,
       pg_size_pretty(pg_table_size(c.oid)) AS datos_y_toast,
       pg_size_pretty(pg_indexes_size(c.oid)) AS indices,
       pg_size_pretty(pg_total_relation_size(c.oid)) AS total,
       pg_total_relation_size(c.oid) AS bytes_totales
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace s ON s.oid=c.relnamespace
WHERE s.nspname='public' AND c.relkind='r' AND c.relname IN
 ('dim_fecha','dim_aerolinea','dim_aeropuerto','dim_franja_horaria','dim_cancelacion','dim_clima','fact_vuelo')
ORDER BY c.relname;

SELECT pg_size_pretty(pg_database_size(current_database())) AS tamano_base_datos;

SELECT relname AS tabla,last_analyze AS ultimo_analyze
FROM pg_catalog.pg_stat_user_tables
WHERE schemaname='public' AND relname IN
 ('dim_fecha','dim_aerolinea','dim_aeropuerto','dim_franja_horaria','dim_cancelacion','dim_clima','fact_vuelo')
ORDER BY relname;
