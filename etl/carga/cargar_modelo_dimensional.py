"""Carga inicial BTS 2016. Por defecto solo valida; --cargar escribe en PostgreSQL.
Diseño base: BI Analyst 1 (Álvaro Socop); implementación: Data Engineer 2.
"""
import argparse
from pathlib import Path
from time import perf_counter
import duckdb
import pyarrow as pa
import pyarrow.csv as pcsv
import psycopg
from psycopg import sql
from dotenv import dotenv_values

RAIZ = Path(__file__).resolve().parents[2]
ESPERADOS = {'dim_fecha': 4017, 'dim_aerolinea': 12, 'dim_aeropuerto': 313,
             'dim_franja_horaria': 19, 'dim_cancelacion': 5,
             'dim_clima': 1191492, 'fact_vuelo': 5518856}
REFERENCIA = (5518856, 5440148, 65219, 13489, 4490003, 950145, 0, 5313807, 5312136, 5191815)
CLIMA = 'tmpf dwpf relh drct sknt gust vsby p01i skyc1 wxcodes'.split()
MEDIDAS = ('dep_delay dep_delay_new taxi_out arr_delay arr_delay_new taxi_in '
           'crs_elapsed_time actual_elapsed_time air_time distance distance_group '
           'carrier_delay weather_delay nas_delay security_delay late_aircraft_delay').split()
HORAS = 'crs_dep_time dep_time crs_arr_time arr_time'.split()
TIMESTAMPS = 'crs_dep_utc crs_arr_utc dep_utc arr_utc salida_prog_ts llegada_prog_ts'.split()
BINARIOS = 'cancelled diverted dep_del15 arr_del15'.split()
CATALOGO = RAIZ / 'sql/carga/01_cargar_dimensiones_fijas.sql'


def exigir(condicion, mensaje):
    if not condicion:
        raise RuntimeError(mensaje)


def scalar(db, query):
    return db.execute(query).fetchone()[0]


def cero(db, titulo, query):
    n = scalar(db, query)
    print(f'{titulo}: {n:,}', flush=True)
    exigir(n == 0, f'{titulo}: {n:,}. Revisar origen antes de cargar.')


def fecha_y_dominios(db):
    n = scalar(db, 'SELECT count(*) FROM vuelos')
    exigir(n == ESPERADOS['fact_vuelo'], f'Archivo distinto de la entrega validada: {n:,} vuelos.')
    condiciones = [
        "TRY_CAST(fl_date AS DATE) IS NULL",
        "TRY_CAST(fl_date AS DATE) NOT BETWEEN DATE '2016-01-01' AND DATE '2016-12-31'",
        "fecha_key IS DISTINCT FROM TRY_CAST(strftime(TRY_CAST(fl_date AS DATE), '%Y%m%d') AS INTEGER)",
        "year IS DISTINCT FROM year(TRY_CAST(fl_date AS DATE))",
        "quarter IS DISTINCT FROM quarter(TRY_CAST(fl_date AS DATE))",
        "month IS DISTINCT FROM month(TRY_CAST(fl_date AS DATE))",
        "day_of_month IS DISTINCT FROM day(TRY_CAST(fl_date AS DATE))",
        "day_of_week IS DISTINCT FROM isodow(TRY_CAST(fl_date AS DATE))",
        "unique_carrier IS NULL OR length(unique_carrier) NOT BETWEEN 1 AND 3 OR trim(unique_carrier) = ''",
        "origin IS NULL OR length(origin) <> 3 OR dest IS NULL OR length(dest) <> 3",
        "origin_state_abr IS NOT NULL AND length(origin_state_abr) > 2",
        "dest_state_abr IS NOT NULL AND length(dest_state_abr) > 2",
        "crs_dep_time IS NULL OR crs_arr_time IS NULL OR dep_time_blk IS NULL OR arr_time_blk IS NULL",
        "cancelled IS NULL OR diverted IS NULL OR distance IS NULL OR distance_group IS NULL",
        "distance <= 0 OR distance_group NOT BETWEEN 1 AND 11",
        "cancelled = 1 AND (cancellation_code IS NULL OR cancellation_code NOT IN ('A','B','C','D'))",
        "cancelled = 0 AND cancellation_code IS NOT NULL",
    ]
    for c in ['airline_id','fl_num','origin_airport_id','dest_airport_id','origin_city_market_id','dest_city_market_id']:
        condiciones.append(f'{c} IS NULL OR NOT isfinite({c}) OR {c} <> trunc({c}) OR {c} NOT BETWEEN 1 AND 2147483647')
    for c in MEDIDAS:
        condiciones.append(f'{c} IS NOT NULL AND (NOT isfinite({c}) OR {c} <> trunc({c}) OR {c} NOT BETWEEN -32768 AND 32767)')
        if c.endswith('_new') or c in ['carrier_delay','weather_delay','nas_delay','security_delay','late_aircraft_delay']:
            condiciones.append(f'{c} < 0')
    for c in HORAS:
        condiciones.append(f'{c} IS NOT NULL AND (NOT isfinite({c}) OR {c} <> trunc({c}) OR {c} NOT BETWEEN 0 AND 2400 OR {c}%100 >= 60)')
    for c in BINARIOS:
        condiciones.append(f'{c} IS NOT NULL AND {c} NOT IN (0,1)')
    cero(db, 'Filas incompatibles con dominios/fecha', 'SELECT count(*) FROM vuelos WHERE ' + ' OR '.join(f'({x})' for x in condiciones))
    cero(db, 'Claves de vuelo duplicadas', '''SELECT count(*) FROM (
        SELECT fecha_key, unique_carrier, fl_num, origin_airport_id, dest_airport_id, crs_dep_time
        FROM vuelos GROUP BY ALL HAVING count(*) > 1)''')


def preparar_dimensiones(db):
    db.execute('''CREATE TEMP TABLE aerolineas AS
        SELECT row_number() OVER (ORDER BY codigo)::INTEGER aerolinea_key, *
        FROM (SELECT DISTINCT unique_carrier AS codigo, airline_id::INTEGER AS airline_id,
              carrier_name AS nombre FROM vuelos)''')
    cero(db, 'Codigos de aerolinea con variantes', 'SELECT count(*) FROM (SELECT codigo FROM aerolineas GROUP BY codigo HAVING count(*) > 1)')
    def aeropuerto(p):
        return f'''SELECT {p}_airport_id::INTEGER airport_id, {p} codigo_iata,
            {p}_airport_name nombre, {p}_city_name ciudad, {p}_city_market_id::INTEGER city_market_id,
            {p}_state_abr estado_abr, {p}_state_nm estado_nombre, {p}_lat latitud,
            {p}_lon longitud, {p}_tz zona_horaria FROM vuelos'''
    db.execute(f'''CREATE TEMP TABLE aeropuertos AS SELECT row_number() OVER (ORDER BY airport_id)::INTEGER aeropuerto_key, *
        FROM ({aeropuerto('origin')} UNION {aeropuerto('dest')})''')
    cero(db, 'Aeropuertos con variantes', 'SELECT count(*) FROM (SELECT airport_id FROM aeropuertos GROUP BY airport_id HAVING count(*) > 1)')
    cero(db, 'Aeropuertos con coordenadas invalidas', '''SELECT count(*) FROM aeropuertos
        WHERE latitud IS NULL OR longitud IS NULL OR NOT isfinite(latitud) OR NOT isfinite(longitud)
        OR latitud NOT BETWEEN -90 AND 90 OR longitud NOT BETWEEN -180 AND 180''')
    db.execute("""CREATE TEMP TABLE franjas AS
        SELECT 0::SMALLINT franja_key, '0001-0559' bloque
        UNION ALL SELECT (h-5)::SMALLINT, printf('%02d00-%02d59', h,h) FROM range(6,24) t(h)""")
    db.execute("""CREATE TEMP TABLE cancelaciones AS SELECT * FROM
        (VALUES (0,'N/A'),(1,'A'),(2,'B'),(3,'C'),(4,'D')) t(cancelacion_key,codigo)""")
    for p in ['origin','dest']:
        cero(db, f'Mediciones {p} sin timestamp', f'SELECT count(*) FROM vuelos WHERE {p}_clima_utc IS NULL AND (' + ' OR '.join(f'{p}_{c} IS NOT NULL' for c in CLIMA) + ')')
    def clima(p):
        return f'''SELECT {p}_airport_id::INTEGER airport_id, {p}_clima_utc observacion_utc,
            {', '.join(f'{p}_{c} AS {c}' for c in CLIMA)}
            FROM vuelos WHERE {p}_clima_utc IS NOT NULL'''
    db.execute(f'''CREATE TEMP TABLE observaciones AS {clima('origin')} UNION {clima('dest')}''')
    conflictos = scalar(db, '''SELECT count(*) FROM (SELECT airport_id, observacion_utc FROM observaciones
        GROUP BY airport_id, observacion_utc HAVING count(*) > 1)''')
    print(f'Claves climaticas con atributos diferentes: {conflictos:,}', flush=True)
    if conflictos:
        print(db.execute('''SELECT airport_id, observacion_utc, count(*) variantes FROM observaciones
            GROUP BY airport_id, observacion_utc HAVING count(*) > 1 ORDER BY variantes DESC LIMIT 10''').fetchall())
        raise RuntimeError('Observaciones climaticas contradictorias: no se elegira una variante arbitrariamente.')
    db.execute(f'''CREATE TEMP TABLE clima AS SELECT
        row_number() OVER (ORDER BY a.aeropuerto_key, o.observacion_utc)::INTEGER clima_key,
        a.aeropuerto_key, o.observacion_utc, {', '.join('o.'+c for c in CLIMA)}
        FROM observaciones o JOIN aeropuertos a USING(airport_id)''')
    db.execute('DROP TABLE observaciones')
    for tabla, local in [('dim_aerolinea','aerolineas'),('dim_aeropuerto','aeropuertos'),('dim_clima','clima'),('dim_franja_horaria','franjas'),('dim_cancelacion','cancelaciones')]:
        n = scalar(db, f'SELECT count(*) FROM {local}')
        print(f'{tabla}: {n:,}', flush=True)
        exigir(n == ESPERADOS[tabla], f'{tabla}: cantidad inesperada ({n:,}).')


def hora(c):
    # Texto HH:MM:SS para no normalizar 24:00 a 00:00 en Python/Arrow.
    return f"CASE WHEN v.{c} IS NULL THEN NULL ELSE printf('%02d:%02d:00', floor(v.{c}/100)::INTEGER, (v.{c}::INTEGER % 100)) END AS {c}"


def preparar_hechos(db):
    # LEFT JOIN para detectar asociaciones faltantes en vez de perder vuelos.
    campos = ['v.fecha_key', 'a.aerolinea_key', 'o.aeropuerto_key AS origen_key',
        'd.aeropuerto_key AS destino_key', 'fs.franja_key AS salida_franja_key',
        'fl.franja_key AS llegada_franja_key', 'ca.cancelacion_key',
        'co.clima_key AS clima_origen_key', 'cd.clima_key AS clima_destino_key',
        'v.fl_num::INTEGER AS fl_num', 'v.tail_num']
    campos += [hora(c) for c in HORAS]
    campos += [f'v.{c}' for c in TIMESTAMPS]
    campos += [f'v.{c}::SMALLINT AS {c}' for c in MEDIDAS]
    campos += [f'v.{c}::BOOLEAN AS {c}' for c in BINARIOS]
    campos += ['v.origin_clima_utc AS clima_origen_fuente', 'v.dest_clima_utc AS clima_destino_fuente']
    db.execute(f'''CREATE TEMP VIEW hechos AS SELECT {', '.join(campos)} FROM vuelos v
        LEFT JOIN aerolineas a ON a.codigo=v.unique_carrier
        LEFT JOIN aeropuertos o ON o.airport_id=v.origin_airport_id
        LEFT JOIN aeropuertos d ON d.airport_id=v.dest_airport_id
        LEFT JOIN franjas fs ON fs.bloque=v.dep_time_blk
        LEFT JOIN franjas fl ON fl.bloque=v.arr_time_blk
        LEFT JOIN cancelaciones ca ON ca.codigo=coalesce(v.cancellation_code,'N/A')
        LEFT JOIN clima co ON co.aeropuerto_key=o.aeropuerto_key AND co.observacion_utc=v.origin_clima_utc
        LEFT JOIN clima cd ON cd.aeropuerto_key=d.aeropuerto_key AND cd.observacion_utc=v.dest_clima_utc''')
    n, faltantes = db.execute('''SELECT count(*), count(*) FILTER (WHERE
        aerolinea_key IS NULL OR origen_key IS NULL OR destino_key IS NULL OR
        salida_franja_key IS NULL OR llegada_franja_key IS NULL OR cancelacion_key IS NULL OR
        (clima_origen_fuente IS NOT NULL AND clima_origen_key IS NULL) OR
        (clima_destino_fuente IS NOT NULL AND clima_destino_key IS NULL)) FROM hechos''').fetchone()
    print(f'Vuelos tras asociaciones: {n:,}; asociaciones faltantes: {faltantes:,}', flush=True)
    exigir(n == ESPERADOS['fact_vuelo'] and faltantes == 0, 'Asociaciones dimensionales incorrectas.')
    validar_indicadores(db.execute(consulta_indicadores('hechos')).fetchone())


def consulta_indicadores(tabla):
    return f'''SELECT count(*),
      count(*) FILTER (WHERE NOT cancelled AND NOT diverted),
      count(*) FILTER (WHERE cancelled), count(*) FILTER (WHERE diverted),
      count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND NOT arr_del15),
      count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND arr_del15),
      count(*) FILTER (WHERE NOT cancelled AND NOT diverted AND arr_del15 IS NULL),
      count(clima_origen_key), count(clima_destino_key),
      count(*) FILTER (WHERE clima_origen_key IS NOT NULL AND clima_destino_key IS NOT NULL),
      round(avg(arr_delay) FILTER (WHERE NOT cancelled AND NOT diverted),4)
      FROM {tabla}'''


def validar_indicadores(fila):
    print('Indicadores: vuelos, operados, cancelados, desviados, puntuales, retrasados, sin indicador, clima origen, clima destino, ambos, promedio:', tuple(fila), flush=True)
    exigir(tuple(fila[:10]) == REFERENCIA and fila[10] is not None and abs(float(fila[10])-3.5777)<0.00001,
            'Los indicadores no coinciden con el diagnostico validado.')


def copiar(db, cur, tabla, consulta, esperados, lote):
    inicio = perf_counter()
    relacion = db.sql(consulta)
    lector = (relacion.to_arrow_reader(batch_size=lote)
              if hasattr(relacion, "to_arrow_reader")
              else relacion.fetch_record_batch(lote))
    columnas = [nombre.lower() for nombre in lector.schema.names]
    comando = sql.SQL('COPY {} ({}) FROM STDIN WITH (FORMAT CSV, NULL \'\')').format(
        sql.Identifier('public', tabla), sql.SQL(', ').join(map(sql.Identifier,columnas)))
    opciones = pcsv.WriteOptions(include_header=False, quoting_style='all_valid')
    total = 0
    try:
        for batch in lector:
            buffer = pa.BufferOutputStream()
            pcsv.write_csv(batch, buffer, write_options=opciones)
            # Una sentencia COPY por lote limita los eventos FK pendientes.
            # La transaccion externa conserva la atomicidad de la carga.
            with cur.copy(comando) as copia:
                copia.write(buffer.getvalue().to_pybytes())
            total += batch.num_rows
            if total % (lote*10) == 0 or total == esperados:
                print(f'  {tabla}: {total:,}/{esperados:,}', flush=True)
    finally:
        lector.close()
    exigir(total == esperados, f'{tabla}: filas enviadas inesperadas: {total:,}')
    print(f'{tabla}: COPY finalizado ({perf_counter()-inicio:.1f} s)', flush=True)


def verificar_serializacion():
    muestra = pa.table({'vacio': [''], 'nulo': pa.array([None], type=pa.string()),
                        'hora': ['24:00:00']})
    buffer = pa.BufferOutputStream()
    pcsv.write_csv(muestra, buffer, write_options=pcsv.WriteOptions(
        include_header=False, quoting_style='all_valid'))
    salida = buffer.getvalue().to_pybytes()
    exigir(salida.rstrip(b'\r\n') == b'"",,"24:00:00"',
            'El formato CSV no preserva la diferencia entre cadena vacia y NULL.')
    print('Serializacion: NULL, cadena vacia y 24:00:00 verificados.', flush=True)


def conectar():
    cfg = dotenv_values(RAIZ/'.env', interpolate=False)
    for k in ['POSTGRES_DB','POSTGRES_USER','POSTGRES_PASSWORD']:
        exigir(bool(cfg.get(k)), f'Variable requerida en .env: {k}')
    return psycopg.connect(host='127.0.0.1', port=int(cfg.get('POSTGRES_PORT') or 5432),
        dbname=cfg['POSTGRES_DB'], user=cfg['POSTGRES_USER'], password=cfg['POSTGRES_PASSWORD'],
        connect_timeout=10, application_name='bts_carga_2016')


def verificar_vacio(cur, bloquear=False):
    cur.execute('SELECT current_database(), current_user')
    print('Conexion PostgreSQL:', cur.fetchone(), flush=True)
    if bloquear:
        cur.execute(sql.SQL('LOCK TABLE {} IN ACCESS EXCLUSIVE MODE').format(
            sql.SQL(', ').join(sql.Identifier('public',t) for t in ESPERADOS)))
    for t in ESPERADOS:
        cur.execute(sql.SQL('SELECT EXISTS (SELECT 1 FROM {})').format(sql.Identifier('public',t)))
        exigir(not cur.fetchone()[0], f'{t} no esta vacia. Carga inicial cancelada; no se borraran datos.')


def cargar(db, cur, lote):
    verificar_vacio(cur, bloquear=True)
    cur.execute(CATALOGO.read_text(encoding='utf-8'))
    for tabla, consulta in [('dim_aerolinea','SELECT * FROM aerolineas'),
        ('dim_aeropuerto','SELECT * FROM aeropuertos'), ('dim_clima','SELECT * FROM clima'),
        ('fact_vuelo','SELECT * EXCLUDE (clima_origen_fuente, clima_destino_fuente) FROM hechos')]:
        copiar(db,cur,tabla,consulta,ESPERADOS[tabla],lote)
    # Los identificadores deterministas se insertaron explicitamente; sincronizar SERIAL.
    # ALTER SEQUENCE RESTART (a diferencia de setval) es transaccional.
    for tabla, clave in [('dim_aerolinea','aerolinea_key'),('dim_aeropuerto','aeropuerto_key'),('dim_clima','clima_key')]:
        cur.execute('SELECT pg_get_serial_sequence(%s,%s)', ('public.'+tabla,clave))
        exigir(cur.fetchone()[0] is not None, f'Secuencia no encontrada: {tabla}.{clave}')
        cur.execute(sql.SQL('ALTER SEQUENCE {} RESTART WITH {}').format(
            sql.Identifier('public',f'{tabla}_{clave}_seq'),sql.Literal(ESPERADOS[tabla]+1)))
    for tabla,n in ESPERADOS.items():
        cur.execute(sql.SQL('SELECT count(*) FROM {}').format(sql.Identifier('public',tabla)))
        real=cur.fetchone()[0]
        print(f'Conciliacion PostgreSQL {tabla}: {real:,}/{n:,}', flush=True)
        exigir(real == n, f'{tabla}: conteo incorrecto.')
    cur.execute(consulta_indicadores('public.fact_vuelo'))
    validar_indicadores(cur.fetchone())
    print('Validaciones de carga correctas; confirmando transaccion.', flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--archivo',type=Path,default=RAIZ/'datos/procesados/bts_2016_final.parquet')
    modo=p.add_mutually_exclusive_group()
    modo.add_argument('--validar',action='store_true',help='Solo diagnostico y conexion; no inserta datos (predeterminado).')
    modo.add_argument('--cargar',action='store_true',help='Carga inicial de todas las tablas en una transaccion.')
    p.add_argument('--memoria',default='4GB')
    p.add_argument('--hilos',type=int,default=8)
    p.add_argument('--lote',type=int,default=100000)
    args=p.parse_args()
    exigir(args.hilos>0 and args.lote>0,'Hilos y lote deben ser positivos.')
    exigir(args.archivo.is_file(),f'No existe {args.archivo}')
    exigir(CATALOGO.is_file(),f'No existe {CATALOGO}')
    inicio=perf_counter()
    verificar_serializacion()
    print('Modo:', 'CARGA' if args.cargar else 'VALIDACION SIN ESCRITURA', flush=True)
    with duckdb.connect() as db:
        db.execute('SET memory_limit = ?', [args.memoria])
        db.execute('SET threads = ?', [args.hilos])
        db.execute('SET preserve_insertion_order = false')
        db.read_parquet(str(args.archivo.resolve())).create_view('vuelos')
        fecha_y_dominios(db)
        preparar_dimensiones(db)
        preparar_hechos(db)
        with conectar() as pg:
            with pg.cursor() as cur:
                if args.cargar:
                    cargar(db,cur,args.lote)
                else:
                    cur.execute('SET TRANSACTION READ ONLY')
                    verificar_vacio(cur)
        print('CARGA CONFIRMADA' if args.cargar else 'VALIDACION PREVIA CORRECTA - NO SE INSERTARON DATOS', flush=True)
    print(f'Tiempo total: {perf_counter()-inicio:.1f} s',flush=True)


if __name__=='__main__':
    main()
