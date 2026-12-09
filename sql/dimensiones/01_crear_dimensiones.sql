-- Proyecto: BTS On-Time Performance (2009-2019)
-- Base: modelo_estrella_vuelos (1).sql, v1.0 (borrador)
-- Autor del diseño original: Álvaro Socop (BI Analyst 1)
-- Adaptación física: Data Engineer 2, actividad 14.2
-- Primera carga prevista: 2016. No ejecutar DROP ni cargar datos aquí.

CREATE TABLE public.dim_fecha (
  fecha_key        INTEGER PRIMARY KEY,          -- AAAAMMDD
  fecha            DATE NOT NULL UNIQUE,
  anio             SMALLINT NOT NULL,
  trimestre        SMALLINT NOT NULL,
  mes              SMALLINT NOT NULL,
  nombre_mes       VARCHAR(12) NOT NULL,
  dia_mes          SMALLINT NOT NULL,
  dia_semana       SMALLINT NOT NULL,            -- 1 = lunes ... 7 = domingo (igual que BTS)
  nombre_dia       VARCHAR(12) NOT NULL,
  es_fin_de_semana BOOLEAN NOT NULL
);

CREATE TABLE public.dim_aerolinea (
  aerolinea_key SERIAL PRIMARY KEY,
  codigo        VARCHAR(3) NOT NULL UNIQUE,      -- UNIQUE_CARRIER
  airline_id    INTEGER NOT NULL,                         -- AIRLINE_ID (DOT)
  nombre        TEXT                     -- lookup L_UNIQUE_CARRIERS
);

CREATE TABLE public.dim_aeropuerto (
  aeropuerto_key SERIAL PRIMARY KEY,
  airport_id     INTEGER NOT NULL UNIQUE,        -- ORIGIN_AIRPORT_ID / DEST_AIRPORT_ID
  codigo_iata    VARCHAR(3) NOT NULL,            -- ORIGIN / DEST
  nombre         TEXT,                   -- lookup L_AIRPORT_ID
  ciudad         TEXT,                   -- ORIGIN_CITY_NAME / DEST_CITY_NAME
  city_market_id INTEGER,                        -- ORIGIN_CITY_MARKET_ID / DEST_CITY_MARKET_ID
  estado_abr     CHAR(2),                        -- ORIGIN_STATE_ABR / DEST_STATE_ABR
  estado_nombre  TEXT,                    -- ORIGIN_STATE_NM / DEST_STATE_NM
  latitud        DOUBLE PRECISION,                   -- lookup externo (mapa del dashboard)
  longitud       DOUBLE PRECISION,                   -- lookup externo
  zona_horaria   TEXT                     -- lookup externo, ej. 'America/Chicago'
);

CREATE TABLE public.dim_franja_horaria (
  franja_key  SMALLINT PRIMARY KEY,
  bloque      VARCHAR(9) NOT NULL UNIQUE,        -- DEP_TIME_BLK / ARR_TIME_BLK, ej. '0600-0659'
  hora_inicio SMALLINT NOT NULL,
  periodo_dia VARCHAR(12) NOT NULL               -- Madrugada, Mañana, Tarde, Noche
);

CREATE TABLE public.dim_cancelacion (
  cancelacion_key SMALLINT PRIMARY KEY,
  codigo          VARCHAR(3) NOT NULL UNIQUE,    -- CANCELLATION_CODE; 'N/A' = no cancelado
  descripcion     VARCHAR(50) NOT NULL
);

-- La observación meteorológica es intradiaria, no diaria.
CREATE TABLE public.dim_clima (
  clima_key       SERIAL PRIMARY KEY,
  aeropuerto_key  INTEGER NOT NULL REFERENCES public.dim_aeropuerto (aeropuerto_key),
  observacion_utc TIMESTAMP WITHOUT TIME ZONE NOT NULL,
  tmpf            DOUBLE PRECISION,
  dwpf            DOUBLE PRECISION,
  relh            DOUBLE PRECISION,
  drct            DOUBLE PRECISION,
  sknt            DOUBLE PRECISION,
  gust            DOUBLE PRECISION,
  vsby            DOUBLE PRECISION,
  p01i            DOUBLE PRECISION,
  skyc1           TEXT,
  wxcodes         TEXT,
  CONSTRAINT uq_clima_observacion UNIQUE (aeropuerto_key, observacion_utc)
);

COMMENT ON TABLE public.dim_clima IS 'Observaciones meteorológicas intradiarias de los aeropuertos.';
COMMENT ON COLUMN public.dim_clima.observacion_utc IS 'Timestamp de origen conservado sin conversión de zona horaria.';

