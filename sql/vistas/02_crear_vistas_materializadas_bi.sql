-- DE2. Basado en R1-R8 y K1-K10 de BI Analyst 1.
-- Creacion inicial, atomica. No borra ni altera las tablas ni la vista de detalle.
BEGIN;
SET LOCAL work_mem = '64MB';

CREATE MATERIALIZED VIEW public.mv_bi_indicadores AS
SELECT anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo,
  make_date(anio::integer, mes::integer, 1) AS periodo,
  aerolinea, ruta,
  round(origen_lat::numeric,6) AS origen_lat, round(origen_lon::numeric,6) AS origen_lon,
  round(destino_lat::numeric,6) AS destino_lat, round(destino_lon::numeric,6) AS destino_lon,
  round(origen_lat::numeric,6)::text || ',' || round(origen_lon::numeric,6)::text AS origen_geo,
  round(destino_lat::numeric,6)::text || ',' || round(destino_lon::numeric,6)::text AS destino_geo,
  COUNT(*) AS vuelos,
  COUNT(*) FILTER (WHERE operado) AS operados,
  COUNT(*) FILTER (WHERE NOT cancelled) AS no_cancelados,
  COUNT(*) FILTER (WHERE operado AND arr_del15 IS FALSE) AS puntuales_llegada,
  COUNT(*) FILTER (WHERE NOT cancelled AND dep_del15 IS FALSE) AS puntuales_salida,
  COUNT(*) FILTER (WHERE cancelled) AS cancelados,
  COUNT(*) FILTER (WHERE diverted) AS desviados,
  COUNT(*) FILTER (WHERE arr_del15 IS TRUE) AS retrasados,
  COALESCE(SUM(arr_delay) FILTER (WHERE operado),0) AS suma_retraso_llegada,
  COUNT(arr_delay) FILTER (WHERE operado) AS n_retraso_llegada,
  COALESCE(SUM(dep_delay) FILTER (WHERE NOT cancelled),0) AS suma_retraso_salida,
  COUNT(dep_delay) FILTER (WHERE NOT cancelled) AS n_retraso_salida,
  COALESCE(SUM(arr_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS suma_retraso_retrasados,
  COUNT(arr_delay) FILTER (WHERE arr_del15 IS TRUE) AS n_retraso_retrasados,
  COALESCE(SUM(carrier_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS min_aerolinea,
  COALESCE(SUM(weather_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS min_clima,
  COALESCE(SUM(nas_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS min_nas,
  COALESCE(SUM(security_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS min_seguridad,
  COALESCE(SUM(late_aircraft_delay) FILTER (WHERE arr_del15 IS TRUE),0) AS min_aeronave_tardia,
  COALESCE(SUM(desviacion_duracion_min) FILTER (WHERE operado),0) AS suma_desviacion,
  COUNT(desviacion_duracion_min) FILTER (WHERE operado) AS n_desviacion,
  COALESCE(SUM(taxi_out) FILTER (WHERE NOT cancelled),0) AS suma_taxi_out,
  COUNT(taxi_out) FILTER (WHERE NOT cancelled) AS n_taxi_out,
  COALESCE(SUM(crs_elapsed_time) FILTER (WHERE operado AND desviacion_duracion_min IS NOT NULL),0) AS suma_duracion_programada,
  COALESCE(SUM(actual_elapsed_time) FILTER (WHERE operado AND desviacion_duracion_min IS NOT NULL),0) AS suma_duracion_real,
  COUNT(desviacion_duracion_min) FILTER (WHERE operado) AS n_duracion,
  COUNT(rango_retraso) AS n_rango_retraso
FROM public.vw_vuelos_looker
GROUP BY anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo, aerolinea, origen_lat, origen_lon, destino_lat, destino_lon, ruta;
ANALYZE public.mv_bi_indicadores;

CREATE MATERIALIZED VIEW public.mv_bi_retrasos AS
SELECT anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo, rango_retraso,
  CASE rango_retraso WHEN '0' THEN 0 WHEN '1–14' THEN 1 WHEN '15–29' THEN 2 WHEN '30–59' THEN 3 WHEN '60–119' THEN 4 WHEN '120+' THEN 5 END AS orden_rango,
  COUNT(*) AS vuelos_rango
FROM public.vw_vuelos_looker WHERE rango_retraso IS NOT NULL
GROUP BY anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo, rango_retraso;
ANALYZE public.mv_bi_retrasos;

CREATE MATERIALIZED VIEW public.mv_bi_patrones AS
SELECT anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo, dia_semana, salida_franja_key AS franja_id,
  COUNT(*) AS operados,
  COUNT(*) FILTER (WHERE arr_del15 IS FALSE) AS puntuales_llegada
FROM public.vw_vuelos_looker WHERE operado
GROUP BY anio, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado, estado_vuelo, dia_semana, salida_franja_key;
ANALYZE public.mv_bi_patrones;

COMMIT;
