-- Validación de la vista analítica, entrega 2016 (solo lectura).
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
DO $$
DECLARE r record;
BEGIN
  SELECT count(*) AS vuelos, count(DISTINCT vuelo_sk) AS unicos,
         count(*) FILTER (WHERE operado) AS operados,
         count(*) FILTER (WHERE cancelled) AS cancelados,
         count(*) FILTER (WHERE diverted) AS desviados,
         count(*) FILTER (WHERE operado AND arr_del15 IS FALSE) AS puntuales,
         count(*) FILTER (WHERE operado AND arr_del15 IS TRUE) AS retrasados,
         count(*) FILTER (WHERE operado AND arr_del15 IS NULL) AS sin_indicador,
         count(origen_clima_utc) AS clima_origen,
         count(destino_clima_utc) AS clima_destino,
         count(*) FILTER (WHERE origen_clima_utc IS NOT NULL AND destino_clima_utc IS NOT NULL) AS clima_ambos,
         round(avg(arr_delay) FILTER (WHERE operado),4) AS promedio,
         count(*) FILTER (WHERE estado_vuelo IS DISTINCT FROM
           CASE WHEN cancelled THEN 'Cancelado' WHEN diverted THEN 'Desviado'
                WHEN arr_del15 IS TRUE THEN 'Retrasado' WHEN arr_del15 IS FALSE THEN 'A tiempo'
                ELSE 'Sin indicador' END) AS estado_incoherente,
         count(*) FILTER (WHERE franja_salida IS NULL OR franja_llegada IS NULL) AS sin_franja
  INTO r FROM public.vw_vuelos_looker;
  RAISE NOTICE 'Vista: %', row_to_json(r);
  IF (r.vuelos,r.unicos,r.operados,r.cancelados,r.desviados,r.puntuales,r.retrasados,r.sin_indicador,
      r.clima_origen,r.clima_destino,r.clima_ambos,r.promedio,r.estado_incoherente,r.sin_franja)
     IS DISTINCT FROM (5518856::bigint,5518856::bigint,5440148::bigint,65219::bigint,13489::bigint,
       4490003::bigint,950145::bigint,0::bigint,5313807::bigint,5312136::bigint,5191815::bigint,3.5777::numeric,0::bigint,0::bigint) THEN
     RAISE EXCEPTION 'La vista no coincide con la referencia 2016.';
  END IF;
  RAISE NOTICE 'VISTA VALIDADA: 5,518,856 vuelos únicos.';
END $$;

-- KPIs del diseño de BI1: porcentajes de 0 a 100, nulos no imputados.
-- K1 operados; K2 no cancelados. K6 y K7 ARR_DEL15=true.
WITH k AS (
 SELECT count(*) AS vuelos,
        count(*) FILTER (WHERE operado) AS operados,
        count(*) FILTER (WHERE NOT cancelled) AS no_cancelados,
        count(*) FILTER (WHERE operado AND arr_del15 IS FALSE) AS puntuales_llegada,
        count(*) FILTER (WHERE NOT cancelled AND dep_del15 IS FALSE) AS puntuales_salida,
        count(*) FILTER (WHERE cancelled) AS cancelados,
        count(*) FILTER (WHERE diverted) AS desviados,
        avg(arr_delay) FILTER (WHERE operado) AS retraso_llegada,
        avg(arr_delay) FILTER (WHERE arr_del15 IS TRUE) AS retraso_retrasados,
        avg(desviacion_duracion_min) FILTER (WHERE operado) AS desviacion,
        avg(taxi_out) FILTER (WHERE NOT cancelled) AS taxi,
        sum(coalesce(carrier_delay,0)) FILTER (WHERE arr_del15 IS TRUE) AS aerolinea,
        sum(coalesce(weather_delay,0)) FILTER (WHERE arr_del15 IS TRUE) AS clima,
        sum(coalesce(nas_delay,0)) FILTER (WHERE arr_del15 IS TRUE) AS nas,
        sum(coalesce(security_delay,0)) FILTER (WHERE arr_del15 IS TRUE) AS seguridad,
        sum(coalesce(late_aircraft_delay,0)) FILTER (WHERE arr_del15 IS TRUE) AS avion
 FROM public.vw_vuelos_looker
), t AS (SELECT *, aerolinea+clima+nas+seguridad+avion AS total_causas FROM k)
SELECT round(100.0*puntuales_llegada/nullif(operados,0),4) AS k1_pct,
       round(100.0*puntuales_salida/nullif(no_cancelados,0),4) AS k2_pct,
       round(100.0*cancelados/nullif(vuelos,0),4) AS k3_pct,
       round(100.0*desviados/nullif(vuelos,0),4) AS k4_pct,
       round(retraso_llegada,4) AS k5_min,
       round(retraso_retrasados,4) AS k6_min,
       round(100.0*aerolinea/nullif(total_causas,0),4) AS k7_aerolinea_pct,
       round(100.0*clima/nullif(total_causas,0),4) AS k7_clima_pct,
       round(100.0*nas/nullif(total_causas,0),4) AS k7_nas_pct,
       round(100.0*seguridad/nullif(total_causas,0),4) AS k7_seguridad_pct,
       round(100.0*avion/nullif(total_causas,0),4) AS k7_avion_pct,
       round(desviacion,4) AS k8_min, round(taxi,4) AS k9_min, vuelos AS k10
FROM t;
SELECT estado_vuelo, count(*) AS vuelos FROM public.vw_vuelos_looker GROUP BY 1 ORDER BY 1;
SELECT causa_principal, count(*) AS vuelos FROM public.vw_vuelos_looker
WHERE arr_del15 IS TRUE GROUP BY 1 ORDER BY 2 DESC;
SELECT anio, mes, count(*) AS vuelos FROM public.vw_vuelos_looker GROUP BY 1,2 ORDER BY 1,2;
COMMIT;
