# Manual técnico de instalación y operación — BTS

**Proyecto:** análisis de vuelos BTS, alcance previsto 2009–2019. **Entrega validada:** enero–diciembre de 2016. **Responsabilidad:** Data Engineer 2. Diseño dimensional original: Álvaro Socop (BI Analyst 1); Parquet procesado: Data Engineer 1.

## 1. Arquitectura y estado

Windows + Docker Desktop/WSL2 → PostgreSQL en Docker Compose → modelo en estrella → vista analítica → vistas materializadas → CSV agregados → Looker Studio (publicación pendiente). El archivo fuente y los respaldos se distribuyen por almacenamiento compartido; GitHub conserva código y configuración, no datos ni credenciales.

| Elemento | Configuración observada/validada |
|---|---|
| Repositorio | https://github.com/aja21791/analisis-vuelos-bts |
| Docker Desktop / Engine / Compose | 4.87.0 / 29.7.2 / 5.4.0 |
| Motor / imagen | PostgreSQL 18.7 / postgres:18.7-trixie |
| Proyecto / servicio / contenedor | analisis-vuelos-bts / postgres / bts-postgres |
| Base de datos / usuario inicial | vuelos_bts / bts_admin (administrador local) |
| Puerto | 127.0.0.1:5432, no público |
| Volumen | analisis-vuelos-bts_postgres_datos → /var/lib/postgresql |
| Autenticación | SCRAM-SHA-256; 6/6 pruebas locales, conexión Python Windows validada |
| Recursos locales | 8 CPU, límite 12 GiB, shm 1 GiB; Docker observó 15.34 GiB disponibles para el motor Linux en total |
| PostgreSQL | shared_buffers 3GB, effective_cache_size 8GB, work_mem 32MB, maintenance_work_mem 512MB, max_wal_size 8GB, max_connections 30 |
| Organización lógica | esquema public; 6 dimensiones y 1 hecho; no se crearon roles ni esquemas adicionales |
| Datos | bts_2016_final.parquet, 5,518,856 filas, 92 columnas, 45 grupos, 393.98 MiB |
| Carga | Python, DuckDB, PyArrow, Psycopg 3, python-dotenv; versiones del entorno se deben registrar con pip show |

Los comandos de despliegue, creación, carga e integridad se ejecutaron satisfactoriamente en el entorno original. La vista detallada de 106 columnas fue conciliada con el Parquet: cero diferencias en las cinco derivadas y cero claves faltantes. Las tres agregaciones y exportaciones CSV fueron validadas localmente; la base de prueba restaurada superó la comparación de las tres materializaciones contra su detalle después de corregir la codificación UTF-8. El diagnóstico operativo final fue satisfactorio. Pendientes: comprobación del archivo de respaldo y hashes para distribución, publicación GitHub y aceptación de las fuentes y del enlace por BI2.

## 2. Requisitos e instalación

Git, Docker Desktop con backend Linux/WSL2 (Windows), Docker Compose, Python/Miniconda, acceso al repositorio y al dataset. En otro equipo, usar los límites conservadores de `.env.example` y ajustarlos según memoria visible de Docker. Reservar almacenamiento adicional para WAL, datos temporales de validación y respaldo; la base medida fue 2,254 MB según pg_size_pretty (aprox. 2.20 GiB), sin incluir el WAL; antes de las materializaciones fue 1,980 MB. Para una prueba de restauración se necesita espacio adicional para una segunda base. No se ha medido el mínimo de hardware soportado.

```powershell
git clone https://github.com/aja21791/analisis-vuelos-bts.git
Set-Location analisis-vuelos-bts
conda activate data-science
python -m pip install -r requirements-carga.txt
python --version
python -m pip show duckdb pyarrow psycopg python-dotenv
```

En otra instalación utilizar un entorno equivalente. Si aún no existe `.env`, copiar plantilla y generar una contraseña independiente. No sobrescribir una configuración existente.

```powershell
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $bytes = New-Object byte[] 32
        $rng.GetBytes($bytes)
        $clave = [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
        $txt = [System.IO.File]::ReadAllText((Join-Path (Get-Location).Path '.env'))
        $txt = $txt -replace '(?m)^POSTGRES_PASSWORD=.*$', ('POSTGRES_PASSWORD=' + $clave)
        [System.IO.File]::WriteAllText((Join-Path (Get-Location).Path '.env'), $txt, [System.Text.UTF8Encoding]::new($false))
    } finally { $rng.Dispose(); Remove-Variable clave,bytes,txt -ErrorAction SilentlyContinue }
}
git check-ignore --quiet --no-index -- .env
if ($LASTEXITCODE -ne 0) { throw 'Revisar .gitignore antes de continuar' }
docker compose config --quiet
docker compose up -d --wait --wait-timeout 120
docker compose ps
```

No imprimir `docker compose config` completo: puede revelar la contraseña. La inicialización de un volumen nuevo tras la configuración de autenticación todavía requiere confirmación en otro equipo. Cambiar `.env` después de inicializar el volumen no cambia automáticamente la contraseña del usuario PostgreSQL.

## 3. Estructura del repositorio

```text
analisis-vuelos-bts/
├── configuracion/postgresql/pg_hba.conf
├── docker-compose.yml
├── .env.example
├── .env (local, ignorado)
├── requirements-carga.txt
├── datos/procesados/ (ignorado)
│   ├── bts_2016_final.parquet
│   ├── entrega_bi/
│   └── respaldo/
├── etl/carga/cargar_modelo_dimensional.py
├── sql/{dimensiones,hechos,carga,indices,validaciones,vistas,mantenimiento}/
├── bi/fuentes/
├── scripts/ (respaldo y restauración de prueba)
└── documentacion/manuales/
```

## 4. Implementación desde un volumen vacío

Esta sección es para reproducir una instalación nueva; no ejecutar en la instancia que ya contiene los datos. Copiar el Parquet limpio a `datos/procesados/`. En PowerShell, en raíz del repositorio:

```powershell
function Invoke-BtsSql {
    param([Parameter(Mandatory=$true)][string]$Ruta)
    $anterior = $OutputEncoding
    try {
        $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
        Get-Content -LiteralPath $Ruta -Raw -Encoding UTF8 | docker compose exec -T postgres sh -c 'PGCLIENTENCODING=UTF8 PGPASSWORD=$POSTGRES_PASSWORD exec psql -X -w -h postgres -U $POSTGRES_USER -d $POSTGRES_DB -v ON_ERROR_STOP=1 -f -'
        if ($LASTEXITCODE -ne 0) { throw "Fallo SQL: $Ruta" }
    } finally { $OutputEncoding = $anterior }
}
```

Verificar que no existan las tablas antes de crearlas (`SELECT table_name FROM information_schema.tables WHERE table_schema='public';`). Para el DDL original adaptado se conserva la transacción única:

```powershell
$archivos = @('sql/dimensiones/01_crear_dimensiones.sql','sql/hechos/01_crear_fact_vuelo.sql','sql/validaciones/01_validar_modelo.sql')
$anterior = $OutputEncoding
try {
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $sql = ($archivos | ForEach-Object { Get-Content -LiteralPath $_ -Raw -Encoding UTF8 }) -join "`n"
    $sql | docker compose exec -T postgres sh -c 'PGCLIENTENCODING=UTF8 PGPASSWORD=$POSTGRES_PASSWORD exec psql -X -w -h postgres -U $POSTGRES_USER -d $POSTGRES_DB -v ON_ERROR_STOP=1 --single-transaction -f -'
    if ($LASTEXITCODE -ne 0) { throw 'Creacion fallida' }
} finally { $OutputEncoding = $anterior }
python -u etl/carga/cargar_modelo_dimensional.py --validar --lote 100000 --memoria 4GB --hilos 8
if ($LASTEXITCODE -ne 0) { throw 'Validacion fallida' }
python -u etl/carga/cargar_modelo_dimensional.py --cargar --lote 100000 --memoria 4GB --hilos 8
if ($LASTEXITCODE -ne 0) { throw 'Carga fallida' }
Invoke-BtsSql 'sql/validaciones/02_validar_integridad.sql'
Invoke-BtsSql 'sql/indices/01_crear_indices.sql'
```

El cargador ejecuta las dimensiones fijas automáticamente; no ejecutar el SQL de catálogos por separado. Adaptar memoria e hilos al equipo. La carga es inicial, específica de 2016, no incremental. Si se repite con tablas pobladas, debe detenerse. `01_validar_modelo.sql` corresponde a la estructura inicial vacía; para la base poblada usar `02_validar_integridad.sql`.

## 5. Evidencias confirmadas

| Tabla | Registros |
|---|---:|
| dim_fecha | 4,017 |
| dim_aerolinea | 12 |
| dim_aeropuerto | 313 |
| dim_franja_horaria | 19 |
| dim_cancelacion | 5 |
| dim_clima | 1,191,492 |
| fact_vuelo | 5,518,856 |
| Total | 6,714,714 |

87 columnas, 7 PK, 10 FK, 7 restricciones UNIQUE; ninguna referencia faltante, observación climática huérfana o asociación climática incorrecta. Cuatro índices B-tree secundarios; ANALYZE ejecutado en 7 tablas. Total de carga 184.1 s, COPY de hechos 174.3 s (aprox. 31,663 filas/s), clima 6.7 s. Base de datos 1,980 MB según pg_size_pretty (aprox. 1.93 GiB). Se verificaron los doce conteos mensuales, 366 días, 2,913 ocurrencias de 24:00:00, rangos firmados de retrasos y nulos estructurales.

## 6. Vista y fuente BI

La vista detallada conserva las 106 columnas y la lógica validada. En una instalación nueva crearla con `01_crear_vw_vuelos_looker.sql` (revisión 2, etiquetas DE1) y ejecutar `03_validar_vista.sql`. En la instancia actual no es necesario recrearla.

```powershell
Invoke-BtsSql 'sql/vistas/02_crear_vistas_materializadas_bi.sql'
python -u bi/fuentes/exportar_agregados_bi.py --version v1
```

Las tres vistas materializadas conservan filtros comunes y métricas aditivas. El exportador valida cada grupo contra el detalle y los indicadores conocidos de 2016; produce tres CSV y un manifiesto en `datos/procesados/entrega_bi/csv_v1/` solo si todos pasan. No requiere instalar dependencias nuevas ni credenciales cloud. El límite preventivo es 95 MB por CSV. Si una fuente excede el límite, el proceso falla sin publicar archivos finales. Consultar `bi/fuentes/README.md` para fórmulas, filtros e instrucciones de Looker Studio. BI2 construye y prueba el dashboard público; DE2 entrega fuentes validadas. No abrir el puerto PostgreSQL local. Abril incompleto; período disponible 2016. BigQuery fue descartado por la preocupación de costos; revisar y limpiar únicamente los recursos cloud abandonados, no la base local.

## 7. Respaldo y restauración

```powershell
& .\scripts\respaldo_postgresql.ps1
& .\scripts\probar_restauracion.ps1
```

Genera un archivo `datos/procesados/respaldo/vuelos_bts_2016.dump` con `pg_dump -Fc`, listado de objetos y SHA256. El archivo incluye datos, índices y definiciones de vistas (incluidas las materializadas si se generan antes del respaldo); no contiene roles globales ni la contraseña de conexión. `docker compose cp` conserva bytes binarios. La restauración de prueba crea una base distinta `vuelos_bts_prueba_restauracion`, sin eliminar ni cambiar la original. No repetir si la BD de prueba existe: elegir otro nombre con prefijo `vuelos_bts_prueba_`. No ejecutar si no hay espacio suficiente. El restaurador actualizado incorpora 02_validar_integridad.sql, 03_validar_vista.sql y 04_validar_vistas_bi.sql con UTF-8 explícito. En la prueba realizada, la validación complementaria de las tres materializaciones obtuvo cero diferencias y código 0. No repetir el respaldo o restauración existente únicamente por actualizar este script. Para pruebas futuras usar un nombre aislado que no exista y verificar el hash. La versión actualizada del restaurador completo aún no se ha reejecutado; la corrección UTF-8 y la validación adicional sí se comprobaron de forma independiente. En otro equipo, iniciar PostgreSQL, copiar respaldo + hash a la ruta indicada y ejecutar el restaurador para disponer de la base de prueba restaurada; conectar clientes al nombre restaurado con sus propias credenciales locales. No se requiere repetir la carga. Distribuir por Drive del equipo, no GitHub. No restaurar con --clean sobre la instancia original.

## 8. Operación y solución de problemas

`docker compose ps` muestra estado; `docker compose stop` detiene y conserva los datos; `docker compose start` inicia contenedores existentes; `docker compose up -d --wait` reconcilia configuración. `docker compose down` retira contenedor/red pero conserva el volumen nombrado; no usar `down -v`. `docker stats bts-postgres` consulta recursos; `docker compose logs --tail 100 postgres` consulta eventos. No publicar logs que contengan datos o credenciales.

| Incidencia | Acción |
|---|---|
| UndefinedColumn TAIL_NUM | Usar el cargador corregido que normaliza nombres a minúsculas. El error inicial se resolvió y la carga posterior confirmó 5,518,856 filas. |
| Carga fallida antes de COMMIT | Consultar conteos; no eliminar tablas; corregir causa. PostgreSQL revierte la transacción, pero las secuencias pueden presentar saltos. |
| Tablas ya pobladas | No repetir --cargar ni --validar inicial; usar la validación SQL independiente. |
| Contraseña rechazada | Revisar configuración local y credenciales reales del volumen; no imprimir secretos ni destruir volumen. |
| Puerto ocupado / contenedor unhealthy | Consultar ps, logs y Test-NetConnection; revisar conflicto del puerto y configuración sin eliminar datos. |
| CSV excede límite o diferencias de agregación | No publicar; revisar la salida, granularidad y filtros antes de generar otra versión. |
| Problema de conexión BI | Confirmar permisos de informe/fuente CSV, tipos, IDs comunes de filtros y enlace en incógnito; no exponer PostgreSQL. |

## 9. Cierre y control de versiones

Publicar scripts/documentación en GitHub mediante PR. Conservar manifiestos, capturas y resultados en Drive `04_Engineering/Data_Engineer_2/`. Registrar commit real, versión/hash del cargador ejecutado y dependencias. La validación de las actividades 14.1–14.5 es concluyente para las comprobaciones realizadas y el período disponible, no una verificación de cada atributo ni del histórico 2009–2019. Actividad 14.6: detalle validado. Actividad 14.7: fuentes validadas localmente; entrega y aceptación BI pendientes de confirmación. Actividades 14.8–14.9: recuperación de materializaciones y monitoreo validados; manual actualizado. Consultar documentacion/evidencias/resumen_validacion_de2_2016.md. No atribuir al equipo un PR, un enlace público, una entrega o una eliminación de recursos cloud sin evidencia.

## 10. Resultados finales observados (9 de diciembre de 2026, Guatemala)

| Fuente | Filas | Bytes CSV | Bytes PostgreSQL |
|---|---:|---:|---:|
| Indicadores | 178,196 | 43,027,068 | 72,409,088 |
| Retrasos | 354,938 | 15,811,027 | 29,401,088 |
| Patrones | 2,182,273 | 91,666,059 | 184,631,296 |
| Total de archivos/materializaciones | 2,715,407 | 150,504,154 | 286,441,472 |

El total de filas agregadas no es un conteo de vuelos. Cada CSV cumple el límite preventivo de 95,000,000 bytes. Las tres agregaciones tienen cero diferencias por grupo. Los resultados de K1–K10 figuran en el resumen de evidencias y en el manifiesto local generado por el exportador.

PostgreSQL reportó 2,254 MB frente a 1,980 MB antes de las materializaciones (incremento aproximado 13.84%). El contenedor estaba healthy, CPU 0.37%, memoria 3.527 GiB/12 GiB (29.39%), 18 índices válidos, autovacuum activado y sin parámetros pendientes de reinicio entre los consultados. El sistema de archivos del contenedor reportó 944G disponibles; no equivale necesariamente al espacio libre físico de Windows. La medición es puntual, no una prueba de carga concurrente.

Incidencia de restauración: se observaron 478,602 diferencias en retrasos al enviar SQL sin configurar OutputEncoding. Al establecer OutputEncoding y PGCLIENTENCODING en UTF-8 se obtuvieron cero diferencias en indicadores, retrasos y patrones. No fue necesario alterar datos, reconstruir vistas ni repetir la restauración.
