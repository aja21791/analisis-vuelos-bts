# Manual técnico de instalación y operación — BTS

Datos de 2016. La imagen `4janel/bts-postgres:2016` incorpora PostgreSQL 18.7 y los datos de inicialización. Docker Compose mantiene los datos en un volumen persistente; las fuentes de Looker Studio se distribuyen mediante Drive.

## 1. Instalación

Requisitos: Git, Docker Desktop (contenedores Linux/WSL2 en Windows), Docker Compose y acceso al repositorio. Imagen preparada para `linux/amd64`. No se necesita Python ni descargar el respaldo para instalar.

Desde PowerShell:

```powershell
git clone https://github.com/aja21791/analisis-vuelos-bts.git
Set-Location analisis-vuelos-bts
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
}
notepad .env
```

Si el repositorio ya está descargado, trabajar desde su raíz. Configurar `POSTGRES_PASSWORD` con la contraseña que proporcionará Manuel por separado. Mantener `POSTGRES_DB=vuelos_bts` y `POSTGRES_USER=bts_admin`, ajustar recursos al equipo y no publicar `.env`. En un volumen existente conservar las credenciales reales; cambiar `.env` no cambia la contraseña de PostgreSQL.

```powershell
docker compose config --quiet
docker compose up -d --wait --wait-timeout 1800
docker compose ps
```

En el primer inicio se restauran automáticamente los datos incorporados en la imagen. Los siguientes inicios reutilizan el volumen. Si Docker Hub requiere autenticación, usar `docker login` con una cuenta autorizada. No ejecutar scripts de carga sobre esta base poblada.

## 2. Conexión

| Parámetro | Valor |
|---|---|
| Host | 127.0.0.1 |
| Puerto | 5432 |
| Base | vuelos_bts |
| Usuario | bts_admin |
| Contraseña | ***l |

## 3. Operación y respaldo

```powershell
docker compose stop
docker compose start
docker compose logs --tail 100 postgres
& .\scripts\respaldo_postgresql.ps1
```

No ejecutar `docker compose down -v`. No abrir el puerto a Internet. Si la primera inicialización falla, consultar los logs; no eliminar volúmenes con datos propios. El respaldo y SHA256 se guardan en `datos/procesados/respaldo/`. Usar `-Salida` para evitar sobrescribir copias. El respaldo independiente de Drive sirve para recuperación, no es necesario para instalar. `scripts/probar_restauracion.ps1` crea una base aislada de prueba y solo se utiliza para comprobar recuperación. No restaurar sobre la base principal ni conservar bases de prueba innecesarias tras finalizar la comprobación.

## 4. Fuentes BI

Para regenerar archivos desde PostgreSQL, instalar Python y ejecutar:

```powershell
python -m pip install -r requirements-carga.txt
python -u bi/fuentes/exportar_agregados_bi.py --version v1
```

Elegir otra versión si la carpeta existe. Los resultados se guardan en `datos/procesados/entrega_bi/csv_v1/`. Si se modifican datos, refrescar y validar las vistas materializadas antes de exportar.

## 5. Mantenimiento de la imagen

El Dockerfile, el inicializador y `scripts/construir_imagen_bts.ps1` se conservan para reproducir la imagen. Para publicar una versión nueva, generar un respaldo íntegro de la base principal, revisar su SHA256 y utilizar el constructor desde la raíz. No incluir credenciales, `.env` ni archivos de datos ajenos al respaldo. El constructor requiere `datos/procesados/respaldo/vuelos_bts_2016.dump` y su hash; no sobrescribir una versión publicada sin acordarlo con el equipo.

```powershell
& .\scripts\construir_imagen_bts.ps1
# Solo para la etiqueta aprobada y tras validar la imagen:
docker push 4janel/bts-postgres:2016
```

## 6. Reproducción del ETL 

Este apartado conserva los comandos de reproducción del modelo original. **No se usa en la instalación normal desde Docker Hub.** Requiere una instancia de desarrollo aislada y vacía con la imagen oficial `postgres:18.7-trixie`, no la imagen precargada. Preparar esa instancia por separado, sin reutilizar contenedor, puerto ni volumen de producción; ajustar su configuración local y la conexión Python a la instancia de desarrollo. Los comandos siguientes presuponen que esa instancia se administra desde su propia copia de trabajo con el servicio `postgres` y la base `vuelos_bts`. Copiar el Parquet a `datos/procesados/bts_2016_final.parquet` e instalar `requirements-carga.txt`.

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

Crear la capa analítica en esa instancia de desarrollo únicamente tras finalizar la carga:

```powershell
Invoke-BtsSql 'sql/vistas/01_crear_vw_vuelos_looker.sql'
Invoke-BtsSql 'sql/validaciones/03_validar_vista.sql'
Invoke-BtsSql 'sql/vistas/02_crear_vistas_materializadas_bi.sql'
Invoke-BtsSql 'sql/validaciones/04_validar_vistas_bi.sql'
```

La función `Invoke-BtsSql` anterior también puede utilizarse en la instalación habitual para ejecutar consultas de diagnóstico de solo lectura como `sql/mantenimiento/01_monitorear.sql`. No ejecutar DDL de creación ni carga inicial sobre la instalación habitual. Consultar el [plan de mantenimiento](plan_mantenimiento_monitoreo.md) y las [evidencias](../evidencias/resumen_validacion_de2_2016.md) por separado.
