-- Diagnóstico de solo lectura. Ejecutar con PostgreSQL operativo.
BEGIN READ ONLY;
SELECT current_database() AS base_datos, version() AS motor, pg_postmaster_start_time() AS inicio,
       pg_size_pretty(pg_database_size(current_database())) AS tamano_bd;
SELECT relname AS tabla, pg_size_pretty(pg_total_relation_size(relid)) AS total,
       pg_size_pretty(pg_indexes_size(relid)) AS indices,
       n_live_tup AS filas_estimadas, n_dead_tup AS filas_muertas_estimadas,
       last_vacuum, last_autovacuum, last_analyze, last_autoanalyze
FROM pg_stat_user_tables WHERE schemaname='public' ORDER BY pg_total_relation_size(relid) DESC;
SELECT relname AS tabla, indexrelname AS indice, idx_scan AS usos,
       pg_size_pretty(pg_relation_size(indexrelid)) AS tamano
FROM pg_stat_user_indexes WHERE schemaname='public' ORDER BY relname,indexrelname;
SELECT state AS estado, count(*) AS conexiones FROM pg_stat_activity
WHERE datname=current_database() GROUP BY state ORDER BY state;
SELECT name,setting,unit,pending_restart FROM pg_settings
WHERE name IN ('shared_buffers','effective_cache_size','work_mem','maintenance_work_mem','max_connections','max_wal_size','autovacuum')
ORDER BY name;
SELECT sum(CASE WHEN NOT i.indisvalid OR NOT i.indisready THEN 1 ELSE 0 END) AS indices_invalidos
FROM pg_index i JOIN pg_class c ON c.oid=i.indrelid JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public';
COMMIT;
