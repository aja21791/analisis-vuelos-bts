-- BTS 2016 | Data Engineer 2 | Actividad 14.5
-- Validacion independiente posterior a la carga. No modifica datos.
-- Referencias: diagnostico del Parquet bts_2016_final.parquet y DDL implementado.
-- Ejecutar con psql -v ON_ERROR_STOP=1 -f - (sin --single-transaction).
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT current_database() AS base_datos, current_user AS usuario;

DO $validacion$
DECLARE
    r record;
    n bigint;
    pk integer;
    fk integer;
    uq integer;
    no_validadas integer;
    indices_invalidos integer;
    m record;
    diferencias bigint;
    meses_correctos integer := 0;
    total_meses integer := 0;
    faltantes bigint;
    clima_incorrecto bigint;
BEGIN
    -- 1. Conteos exactos de todas las tablas.
    FOR r IN SELECT * FROM (VALUES
        ('dim_fecha',4017), ('dim_aerolinea',12), ('dim_aeropuerto',313),
        ('dim_franja_horaria',19), ('dim_cancelacion',5),
        ('dim_clima',1191492), ('fact_vuelo',5518856)
    ) AS t(tabla, esperado)
    LOOP
        EXECUTE format('SELECT count(*) FROM public.%I',r.tabla) INTO n;
        RAISE NOTICE 'Conteo %: %/%',r.tabla,n,r.esperado;
        IF n IS DISTINCT FROM r.esperado::bigint THEN
            RAISE EXCEPTION 'Conteo incorrecto en %',r.tabla;
        END IF;
    END LOOP;

    -- 2. Restricciones validadas e indices de PK/UNIQUE operativos.
    SELECT count(*) FILTER (WHERE c.contype='p'),
           count(*) FILTER (WHERE c.contype='f'),
           count(*) FILTER (WHERE c.contype='u'),
           count(*) FILTER (WHERE NOT c.convalidated OR NOT c.conenforced),
           count(*) FILTER (WHERE c.contype IN ('p','u') AND
               (i.indexrelid IS NULL OR NOT i.indisvalid OR NOT i.indisready OR NOT i.indisunique))
      INTO pk,fk,uq,no_validadas,indices_invalidos
    FROM pg_catalog.pg_constraint c
    JOIN pg_catalog.pg_class t ON t.oid=c.conrelid
    JOIN pg_catalog.pg_namespace s ON s.oid=t.relnamespace
    LEFT JOIN pg_catalog.pg_index i ON i.indexrelid=c.conindid
    WHERE s.nspname='public' AND t.relname IN
        ('dim_fecha','dim_aerolinea','dim_aeropuerto','dim_franja_horaria',
         'dim_cancelacion','dim_clima','fact_vuelo');
    RAISE NOTICE 'Restricciones: PK=%, FK=%, UNIQUE=%, no validadas/no aplicadas=%, indices de clave invalidos=%',
        pk,fk,uq,no_validadas,indices_invalidos;
    IF pk<>7 OR fk<>10 OR uq<>7 OR no_validadas<>0 OR indices_invalidos<>0 THEN
        RAISE EXCEPTION 'Restricciones o indices de clave incorrectos';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_constraint
        WHERE conrelid='public.fact_vuelo'::regclass AND contype='u'
          AND conname='uq_vuelo' AND convalidated AND conenforced) THEN
        RAISE EXCEPTION 'Falta la restriccion uq_vuelo';
    END IF;

    -- 3. Calendario: cobertura, clave y atributos temporales.
    SELECT count(*) INTO diferencias
    FROM public.dim_fecha d
    WHERE d.fecha NOT BETWEEN DATE '2009-01-01' AND DATE '2019-12-31'
       OR d.fecha_key IS DISTINCT FROM to_char(d.fecha,'YYYYMMDD')::integer
       OR d.anio IS DISTINCT FROM extract(year FROM d.fecha)::smallint
       OR d.trimestre IS DISTINCT FROM extract(quarter FROM d.fecha)::smallint
       OR d.mes IS DISTINCT FROM extract(month FROM d.fecha)::smallint
       OR d.dia_mes IS DISTINCT FROM extract(day FROM d.fecha)::smallint
       OR d.dia_semana IS DISTINCT FROM extract(isodow FROM d.fecha)::smallint
       OR d.es_fin_de_semana IS DISTINCT FROM (extract(isodow FROM d.fecha) IN (6,7));
    RAISE NOTICE 'Filas de calendario incompatibles: %',diferencias;
    IF diferencias<>0 THEN RAISE EXCEPTION 'Calendario incorrecto'; END IF;

    -- 4. Indicadores y controles de preservacion de tipos y nulos.
    SELECT count(*) AS vuelos,
        count(*) FILTER (WHERE NOT cancelled AND NOT diverted) AS operados,
        count(*) FILTER (WHERE cancelled) AS cancelados,
        count(*) FILTER (WHERE diverted) AS desviados,
        count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND NOT arr_del15) AS puntuales,
        count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND arr_del15) AS retrasados,
        count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND arr_del15 IS NULL) AS sin_indicador,
        count(clima_origen_key) AS clima_origen,
        count(clima_destino_key) AS clima_destino,
        count(*) FILTER (WHERE clima_origen_key IS NOT NULL AND clima_destino_key IS NOT NULL) AS clima_ambos,
        round(avg(arr_delay) FILTER (WHERE NOT cancelled AND NOT diverted),4) AS promedio,
        count(*) FILTER (WHERE dep_delay IS NULL) AS nulos_dep,
        count(*) FILTER (WHERE arr_delay IS NULL) AS nulos_arr,
        count(*) FILTER (WHERE crs_elapsed_time IS NULL) AS nulos_crs_elapsed,
        count(*) FILTER (WHERE actual_elapsed_time IS NULL) AS nulos_actual_elapsed,
        count(*) FILTER (WHERE air_time IS NULL) AS nulos_air_time,
        count(*) FILTER (WHERE carrier_delay IS NULL) AS nulos_carrier,
        count(*) FILTER (WHERE weather_delay IS NULL) AS nulos_weather,
        count(*) FILTER (WHERE nas_delay IS NULL) AS nulos_nas,
        count(*) FILTER (WHERE security_delay IS NULL) AS nulos_security,
        count(*) FILTER (WHERE late_aircraft_delay IS NULL) AS nulos_late,
        count(*) FILTER (WHERE crs_dep_time=TIME '24:00:00') AS crs_dep_2400,
        count(*) FILTER (WHERE dep_time=TIME '24:00:00') AS dep_2400,
        count(*) FILTER (WHERE crs_arr_time=TIME '24:00:00') AS crs_arr_2400,
        count(*) FILTER (WHERE arr_time=TIME '24:00:00') AS arr_2400,
        min(dep_delay) AS min_dep, max(dep_delay) AS max_dep,
        min(arr_delay) AS min_arr, max(arr_delay) AS max_arr,
        count(*) FILTER (WHERE cancelled AND diverted) AS estados_incompatibles
    INTO m FROM public.fact_vuelo;

    RAISE NOTICE 'Indicadores: vuelos=%, operados=%, cancelados=%, desviados=%, puntuales=%, retrasados=%, sin indicador=%',
        m.vuelos,m.operados,m.cancelados,m.desviados,m.puntuales,m.retrasados,m.sin_indicador;
    RAISE NOTICE 'Clima: origen=%, destino=%, ambos=%; retraso medio=%',m.clima_origen,m.clima_destino,m.clima_ambos,m.promedio;
    RAISE NOTICE 'Nulos: dep_delay=%, arr_delay=%, crs_elapsed=%, actual_elapsed=%, air_time=%',
        m.nulos_dep,m.nulos_arr,m.nulos_crs_elapsed,m.nulos_actual_elapsed,m.nulos_air_time;
    RAISE NOTICE 'Nulos de causas (carrier, weather, nas, security, late): %, %, %, %, %',
        m.nulos_carrier,m.nulos_weather,m.nulos_nas,m.nulos_security,m.nulos_late;
    RAISE NOTICE '24:00:00 (crs_dep, dep, crs_arr, arr): %, %, %, %',m.crs_dep_2400,m.dep_2400,m.crs_arr_2400,m.arr_2400;
    RAISE NOTICE 'Rangos de retraso: salida [% , %], llegada [% , %]',m.min_dep,m.max_dep,m.min_arr,m.max_arr;

    IF ROW(m.vuelos,m.operados,m.cancelados,m.desviados,m.puntuales,m.retrasados,m.sin_indicador,
           m.clima_origen,m.clima_destino,m.clima_ambos,m.promedio)
       IS DISTINCT FROM ROW(5518856::bigint,5440148::bigint,65219::bigint,13489::bigint,4490003::bigint,
           950145::bigint,0::bigint,5313807::bigint,5312136::bigint,5191815::bigint,3.5777::numeric)
       OR m.estados_incompatibles<>0 THEN
        RAISE EXCEPTION 'Indicadores operativos o climaticos incorrectos';
    END IF;
    IF ROW(m.nulos_dep,m.nulos_arr,m.nulos_crs_elapsed,m.nulos_actual_elapsed,m.nulos_air_time,
           m.nulos_carrier,m.nulos_weather,m.nulos_nas,m.nulos_security,m.nulos_late)
       IS DISTINCT FROM ROW(62840::bigint,78708::bigint,6::bigint,78708::bigint,78708::bigint,
           4568711::bigint,4568711::bigint,4568711::bigint,4568711::bigint,4568711::bigint)
       OR ROW(m.crs_dep_2400,m.dep_2400,m.crs_arr_2400,m.arr_2400)
          IS DISTINCT FROM ROW(0::bigint,519::bigint,15::bigint,2379::bigint)
       OR ROW(m.min_dep,m.max_dep,m.min_arr,m.max_arr)
          IS DISTINCT FROM ROW(-204::smallint,2149::smallint,-152::smallint,2142::smallint) THEN
        RAISE EXCEPTION 'Diferencias en nulos, horarios de medianoche o rangos de retraso';
    END IF;

    -- 5. Conciliacion mensual (FULL JOIN tambien detecta periodos adicionales).
    FOR r IN
        WITH esperado(anio,mes,vuelos) AS (VALUES
            (2016,1,445827),(2016,2,423889),(2016,3,479122),(2016,4,362828),
            (2016,5,479358),(2016,6,487637),(2016,7,502457),(2016,8,498347),
            (2016,9,454878),(2016,10,472626),(2016,11,450938),(2016,12,460949)),
        real AS (SELECT d.anio,d.mes,count(*) AS vuelos FROM public.fact_vuelo f
            JOIN public.dim_fecha d ON d.fecha_key=f.fecha_key GROUP BY d.anio,d.mes)
        SELECT coalesce(e.anio,a.anio) AS anio,coalesce(e.mes,a.mes) AS mes,
               e.vuelos AS esperado,a.vuelos AS obtenido
        FROM esperado e FULL JOIN real a ON a.anio=e.anio AND a.mes=e.mes ORDER BY 1,2
    LOOP
        total_meses := total_meses+1;
        RAISE NOTICE 'Mes %-%: %/%',r.anio,r.mes,r.obtenido,r.esperado;
        IF r.obtenido IS NOT DISTINCT FROM r.esperado::bigint THEN
            meses_correctos := meses_correctos+1;
        END IF;
    END LOOP;
    IF total_meses<>12 OR meses_correctos<>12 THEN RAISE EXCEPTION 'Conciliacion mensual incorrecta'; END IF;
    SELECT count(DISTINCT fecha_key) INTO n FROM public.fact_vuelo;
    RAISE NOTICE 'Dias de vuelo representados: %',n;
    IF n<>366 THEN RAISE EXCEPTION 'Cobertura diaria incorrecta'; END IF;

    -- 6. Auditoria referencial explicita y correspondencia del aeropuerto del clima.
    SELECT count(*) FILTER (WHERE d.fecha_key IS NULL OR a.aerolinea_key IS NULL
            OR o.aeropuerto_key IS NULL OR de.aeropuerto_key IS NULL
            OR fs.franja_key IS NULL OR fl.franja_key IS NULL OR c.cancelacion_key IS NULL
            OR (f.clima_origen_key IS NOT NULL AND co.clima_key IS NULL)
            OR (f.clima_destino_key IS NOT NULL AND cd.clima_key IS NULL)),
        count(*) FILTER (WHERE
            (f.clima_origen_key IS NOT NULL AND co.aeropuerto_key IS DISTINCT FROM f.origen_key)
            OR (f.clima_destino_key IS NOT NULL AND cd.aeropuerto_key IS DISTINCT FROM f.destino_key)),
        count(*) FILTER (WHERE f.cancelled IS DISTINCT FROM (c.codigo IN ('A','B','C','D'))
            OR c.codigo NOT IN ('A','B','C','D','N/A'))
    INTO faltantes,clima_incorrecto,diferencias
    FROM public.fact_vuelo f
    LEFT JOIN public.dim_fecha d ON d.fecha_key=f.fecha_key
    LEFT JOIN public.dim_aerolinea a ON a.aerolinea_key=f.aerolinea_key
    LEFT JOIN public.dim_aeropuerto o ON o.aeropuerto_key=f.origen_key
    LEFT JOIN public.dim_aeropuerto de ON de.aeropuerto_key=f.destino_key
    LEFT JOIN public.dim_franja_horaria fs ON fs.franja_key=f.salida_franja_key
    LEFT JOIN public.dim_franja_horaria fl ON fl.franja_key=f.llegada_franja_key
    LEFT JOIN public.dim_cancelacion c ON c.cancelacion_key=f.cancelacion_key
    LEFT JOIN public.dim_clima co ON co.clima_key=f.clima_origen_key
    LEFT JOIN public.dim_clima cd ON cd.clima_key=f.clima_destino_key;
    RAISE NOTICE 'Vuelos con referencias faltantes: %; clima de aeropuerto incorrecto: %; cancelacion incoherente: %',faltantes,clima_incorrecto,diferencias;
    IF faltantes<>0 OR clima_incorrecto<>0 OR diferencias<>0 THEN
        RAISE EXCEPTION 'Integridad referencial o semantica incorrecta';
    END IF;
    SELECT count(*) INTO n FROM public.dim_clima c LEFT JOIN public.dim_aeropuerto a
        ON a.aeropuerto_key=c.aeropuerto_key WHERE a.aeropuerto_key IS NULL;
    RAISE NOTICE 'Observaciones climaticas huerfanas: %',n;
    IF n<>0 THEN RAISE EXCEPTION 'Clima sin aeropuerto'; END IF;
    RAISE NOTICE 'VALIDACION DE INTEGRIDAD SATISFACTORIA - BTS 2016';
END;
$validacion$;
COMMIT;
