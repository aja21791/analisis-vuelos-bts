-- Proyecto: BTS On-Time Performance (2009-2019)
-- Base: modelo_estrella_vuelos (1).sql, v1.0 (borrador)
-- Autor del diseño original: Álvaro Socop (BI Analyst 1)
-- Adaptación física: Data Engineer 2, actividad 14.2
-- Primera carga prevista: 2016. No ejecutar DROP ni cargar datos aquí.

CREATE TABLE public.fact_vuelo (
  vuelo_sk            BIGSERIAL PRIMARY KEY,
  fecha_key           INTEGER  NOT NULL REFERENCES public.dim_fecha,
  aerolinea_key       INTEGER  NOT NULL REFERENCES public.dim_aerolinea,
  origen_key          INTEGER  NOT NULL REFERENCES public.dim_aeropuerto,
  destino_key         INTEGER  NOT NULL REFERENCES public.dim_aeropuerto,
  salida_franja_key   SMALLINT NOT NULL REFERENCES public.dim_franja_horaria,
  llegada_franja_key  SMALLINT NOT NULL REFERENCES public.dim_franja_horaria,
  cancelacion_key     SMALLINT NOT NULL REFERENCES public.dim_cancelacion,
  clima_origen_key    INTEGER REFERENCES public.dim_clima,
  clima_destino_key   INTEGER REFERENCES public.dim_clima,

  -- Dimensiones degeneradas
  fl_num              INTEGER  NOT NULL,
  tail_num            TEXT,

  -- Horarios (hora local del aeropuerto; 2400 se conserva como 24:00:00)
  crs_dep_time        TIME NOT NULL,
  dep_time            TIME,
  crs_arr_time        TIME NOT NULL,
  arr_time            TIME,

  -- Timestamps del Parquet: sin conversión de zona horaria
  crs_dep_utc         TIMESTAMP WITHOUT TIME ZONE,
  crs_arr_utc         TIMESTAMP WITHOUT TIME ZONE,
  dep_utc             TIMESTAMP WITHOUT TIME ZONE,
  arr_utc             TIMESTAMP WITHOUT TIME ZONE,
  salida_prog_ts      TIMESTAMP WITHOUT TIME ZONE,
  llegada_prog_ts     TIMESTAMP WITHOUT TIME ZONE,

  -- Salida
  dep_delay           SMALLINT,
  dep_delay_new       SMALLINT,
  dep_del15           BOOLEAN,
  taxi_out            SMALLINT,

  -- Llegada
  arr_delay           SMALLINT,
  arr_delay_new       SMALLINT,
  arr_del15           BOOLEAN,
  taxi_in             SMALLINT,

  -- Estado del vuelo
  cancelled           BOOLEAN NOT NULL,
  diverted            BOOLEAN NOT NULL,

  -- Duración y distancia
  crs_elapsed_time    SMALLINT,
  actual_elapsed_time SMALLINT,
  air_time            SMALLINT,
  distance            SMALLINT NOT NULL,
  distance_group      SMALLINT NOT NULL,

  -- Causas de retraso (minutos; solo vienen cuando arr_del15 = true)
  carrier_delay       SMALLINT,
  weather_delay       SMALLINT,
  nas_delay           SMALLINT,
  security_delay      SMALLINT,
  late_aircraft_delay SMALLINT,

  CONSTRAINT uq_vuelo UNIQUE (fecha_key, aerolinea_key, fl_num, origen_key, destino_key, crs_dep_time),
  CONSTRAINT ck_vuelo_distancia CHECK (distance > 0),
  CONSTRAINT ck_vuelo_grupo_distancia CHECK (distance_group BETWEEN 1 AND 11),
  CONSTRAINT ck_vuelo_dep_delay_new CHECK (dep_delay_new >= 0),
  CONSTRAINT ck_vuelo_arr_delay_new CHECK (arr_delay_new >= 0),
  CONSTRAINT ck_vuelo_causas CHECK (
    carrier_delay >= 0 AND weather_delay >= 0 AND nas_delay >= 0
    AND security_delay >= 0 AND late_aircraft_delay >= 0
  )
);

COMMENT ON TABLE public.fact_vuelo IS 'Un vuelo programado por registro; medidas firmadas y nulos originales.';

