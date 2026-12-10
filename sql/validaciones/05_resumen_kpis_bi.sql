SELECT
  ROUND(100*SUM(puntuales_llegada)::numeric/NULLIF(SUM(operados),0),4) AS k1,
  ROUND(100*SUM(puntuales_salida)::numeric/NULLIF(SUM(no_cancelados),0),4) AS k2,
  ROUND(100*SUM(cancelados)::numeric/NULLIF(SUM(vuelos),0),4) AS k3,
  ROUND(100*SUM(desviados)::numeric/NULLIF(SUM(vuelos),0),4) AS k4,
  ROUND(1*SUM(suma_retraso_llegada)::numeric/NULLIF(SUM(n_retraso_llegada),0),4) AS k5,
  ROUND(1*SUM(suma_retraso_retrasados)::numeric/NULLIF(SUM(n_retraso_retrasados),0),4) AS k6,
  ROUND(1*SUM(suma_desviacion)::numeric/NULLIF(SUM(n_desviacion),0),4) AS k8,
  ROUND(1*SUM(suma_taxi_out)::numeric/NULLIF(SUM(n_taxi_out),0),4) AS k9,
  ROUND(100*SUM(min_aerolinea)::numeric/NULLIF(SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia),0),4) AS k7_aerolinea,
  ROUND(100*SUM(min_clima)::numeric/NULLIF(SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia),0),4) AS k7_clima,
  ROUND(100*SUM(min_nas)::numeric/NULLIF(SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia),0),4) AS k7_nas,
  ROUND(100*SUM(min_seguridad)::numeric/NULLIF(SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia),0),4) AS k7_seguridad,
  ROUND(100*SUM(min_aeronave_tardia)::numeric/NULLIF(SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia),0),4) AS k7_aeronave_tardia,
  SUM(vuelos) AS k10
FROM public.mv_bi_indicadores;
