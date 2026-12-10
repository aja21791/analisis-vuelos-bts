-- BTS On-Time Performance. Diseño base: Álvaro Socop (BI Analyst 1), v1.0.
-- Adaptación DE2: conserva los nombres originales, añade clima y timestamps.
-- Sin indicador: no se considera puntual. Causas sin minutos positivos: NULL.
-- Desempate de causas: orden original de BI1. No modifica tablas ni registros.
-- Revision 2: etiquetas de ruta, rango y causa alineadas con Parquet DE1 (2016).
BEGIN;
CREATE OR REPLACE VIEW public.vw_vuelos_looker AS
SELECT
  f.vuelo_sk,
  df.fecha, df.anio, df.trimestre, df.mes, df.nombre_mes, df.dia_semana, df.nombre_dia, df.es_fin_de_semana,
  a.codigo  AS aerolinea_codigo,
  a.nombre  AS aerolinea,
  o.codigo_iata AS origen, o.ciudad AS origen_ciudad, o.estado_abr AS origen_estado,
  o.latitud AS origen_lat, o.longitud AS origen_lon,
  d.codigo_iata AS destino, d.ciudad AS destino_ciudad, d.estado_abr AS destino_estado,
  d.latitud AS destino_lat, d.longitud AS destino_lon,
  o.codigo_iata || '–' || d.codigo_iata AS ruta,
  fs.bloque AS franja_salida, fs.periodo_dia AS periodo_salida,
  fl.bloque AS franja_llegada,
  c.codigo  AS cancelacion_codigo, c.descripcion AS cancelacion_causa,
  f.fl_num, f.tail_num,
  f.crs_dep_time, f.dep_time, f.crs_arr_time, f.arr_time,
  f.dep_delay, f.dep_delay_new, f.dep_del15, f.taxi_out,
  f.arr_delay, f.arr_delay_new, f.arr_del15, f.taxi_in,
  f.cancelled, f.diverted,
  f.crs_elapsed_time, f.actual_elapsed_time, f.air_time, f.distance, f.distance_group,
  f.carrier_delay, f.weather_delay, f.nas_delay, f.security_delay, f.late_aircraft_delay,
  -- Derivadas
  CASE WHEN f.cancelled THEN 'Cancelado'
       WHEN f.diverted  THEN 'Desviado'
       WHEN f.arr_del15 IS TRUE THEN 'Retrasado'
       WHEN f.arr_del15 IS FALSE THEN 'A tiempo'
       ELSE 'Sin indicador' END                                   AS estado_vuelo,
  (NOT f.cancelled AND NOT f.diverted)                       AS operado,
  f.actual_elapsed_time::integer - f.crs_elapsed_time::integer                 AS desviacion_duracion_min,
  CASE WHEN f.arr_delay_new IS NULL THEN NULL
       WHEN f.arr_delay_new = 0     THEN '0'
       WHEN f.arr_delay_new < 15    THEN '1–14'
       WHEN f.arr_delay_new < 30    THEN '15–29'
       WHEN f.arr_delay_new < 60    THEN '30–59'
       WHEN f.arr_delay_new < 120   THEN '60–119'
       ELSE '120+' END                                       AS rango_retraso,
  CASE WHEN f.arr_del15 IS DISTINCT FROM TRUE THEN NULL
       WHEN GREATEST(COALESCE(f.carrier_delay,0), COALESCE(f.weather_delay,0), COALESCE(f.nas_delay,0), COALESCE(f.security_delay,0), COALESCE(f.late_aircraft_delay,0)) = 0 THEN NULL
       WHEN f.carrier_delay = GREATEST(COALESCE(f.carrier_delay,0), COALESCE(f.weather_delay,0), COALESCE(f.nas_delay,0), COALESCE(f.security_delay,0), COALESCE(f.late_aircraft_delay,0)) THEN 'Aerolínea'
       WHEN f.weather_delay = GREATEST(COALESCE(f.carrier_delay,0), COALESCE(f.weather_delay,0), COALESCE(f.nas_delay,0), COALESCE(f.security_delay,0), COALESCE(f.late_aircraft_delay,0)) THEN 'Clima'
       WHEN f.nas_delay = GREATEST(COALESCE(f.carrier_delay,0), COALESCE(f.weather_delay,0), COALESCE(f.nas_delay,0), COALESCE(f.security_delay,0), COALESCE(f.late_aircraft_delay,0)) THEN 'NAS'
       WHEN f.security_delay = GREATEST(COALESCE(f.carrier_delay,0), COALESCE(f.weather_delay,0), COALESCE(f.nas_delay,0), COALESCE(f.security_delay,0), COALESCE(f.late_aircraft_delay,0)) THEN 'Seguridad'
       ELSE 'Aeronave tardía' END AS causa_principal,
  -- Campos complementarios del Parquet (no cambian el grano).
  f.fecha_key,
  df.dia_mes,
  f.aerolinea_key,
  a.airline_id,
  f.origen_key,
  f.destino_key,
  o.airport_id AS origen_airport_id,
  d.airport_id AS destino_airport_id,
  o.nombre AS origen_nombre,
  d.nombre AS destino_nombre,
  o.estado_nombre AS origen_estado_nombre,
  d.estado_nombre AS destino_estado_nombre,
  o.zona_horaria AS origen_zona_horaria,
  d.zona_horaria AS destino_zona_horaria,
  f.salida_franja_key,
  f.llegada_franja_key,
  fl.periodo_dia AS periodo_llegada,
  f.cancelacion_key,
  f.crs_dep_utc,
  f.crs_arr_utc,
  f.dep_utc,
  f.arr_utc,
  f.salida_prog_ts,
  f.llegada_prog_ts,
  f.clima_origen_key,
  f.clima_destino_key,
  co.observacion_utc AS origen_clima_utc,
  cd.observacion_utc AS destino_clima_utc,
  co.tmpf AS origen_tmpf,
  co.dwpf AS origen_dwpf,
  co.relh AS origen_relh,
  co.drct AS origen_drct,
  co.sknt AS origen_sknt,
  co.gust AS origen_gust,
  co.vsby AS origen_vsby,
  co.p01i AS origen_p01i,
  co.skyc1 AS origen_skyc1,
  co.wxcodes AS origen_wxcodes,
  cd.tmpf AS destino_tmpf,
  cd.dwpf AS destino_dwpf,
  cd.relh AS destino_relh,
  cd.drct AS destino_drct,
  cd.sknt AS destino_sknt,
  cd.gust AS destino_gust,
  cd.vsby AS destino_vsby,
  cd.p01i AS destino_p01i,
  cd.skyc1 AS destino_skyc1,
  cd.wxcodes AS destino_wxcodes
FROM public.fact_vuelo f
JOIN public.dim_fecha          df ON df.fecha_key       = f.fecha_key
JOIN public.dim_aerolinea      a  ON a.aerolinea_key    = f.aerolinea_key
JOIN public.dim_aeropuerto     o  ON o.aeropuerto_key   = f.origen_key
JOIN public.dim_aeropuerto     d  ON d.aeropuerto_key   = f.destino_key
JOIN public.dim_cancelacion    c  ON c.cancelacion_key  = f.cancelacion_key
LEFT JOIN public.dim_franja_horaria fs ON fs.franja_key = f.salida_franja_key
LEFT JOIN public.dim_franja_horaria fl ON fl.franja_key = f.llegada_franja_key
LEFT JOIN public.dim_clima co ON co.clima_key = f.clima_origen_key
LEFT JOIN public.dim_clima cd ON cd.clima_key = f.clima_destino_key;

COMMENT ON VIEW public.vw_vuelos_looker IS 'Un vuelo programado por fila. Carga inicial: 2016; abril incompleto según diagnóstico de origen.';
COMMIT;
