# Construye desde un respaldo verificado y prueba en un volumen aislado.
param([switch]$SoloValidar)
$ErrorActionPreference = 'Stop'
$imagen = '4janel/bts-postgres:2016'
$uid = [guid]::NewGuid().ToString('N').Substring(0,12)
$contexto = Join-Path ([System.IO.Path]::GetTempPath()) "bts-imagen-$uid"
$contenedor = "bts-imagen-prueba-$uid"
$volumen = "bts-imagen-prueba-$uid"
$creadoVolumen = $false
$creadoContenedor = $false
$claveAnterior = $env:POSTGRES_PASSWORD
Push-Location (Split-Path -Parent $PSScriptRoot)
function Verificar-Codigo([string]$paso) {
    if ($LASTEXITCODE -ne 0) { throw "Fallo: $paso (codigo $LASTEXITCODE)" }
}
try {
    if ($SoloValidar) {
        docker image inspect $imagen --format '{{.Id}}'
        Verificar-Codigo 'imagen local existente'
    } else {
        $archivo = 'datos/procesados/respaldo/vuelos_bts_2016.dump'
        $esperado = (Get-Content -LiteralPath "$archivo.sha256" -Raw).Trim()
        if ((Get-FileHash -LiteralPath $archivo -Algorithm SHA256).Hash -ne $esperado) { throw 'SHA256 incorrecto.' }
        New-Item -ItemType Directory -Path $contexto | Out-Null
        Copy-Item -LiteralPath $archivo -Destination $contexto
        Copy-Item -LiteralPath 'configuracion/postgresql/imagen/Dockerfile' -Destination $contexto
        # Garantizar LF y UTF-8 sin BOM incluso con Git en Windows.
        $sh = (Get-Content -LiteralPath 'configuracion/postgresql/imagen/10-restaurar-bts.sh' -Raw) -replace "`r`n", "`n"
        [IO.File]::WriteAllText((Join-Path $contexto '10-restaurar-bts.sh'), $sh, [Text.UTF8Encoding]::new($false))
        docker build --platform linux/amd64 -t $imagen $contexto
        Verificar-Codigo 'construccion'
    }
    docker volume create $volumen | Out-Null
    Verificar-Codigo 'volumen de prueba'
    $creadoVolumen = $true
    $env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    $hba = (Resolve-Path -LiteralPath 'configuracion/postgresql/pg_hba.conf').Path
    docker run -d --pull never --name $contenedor --platform linux/amd64 --memory 3g --shm-size 256m `
        -e POSTGRES_PASSWORD -e POSTGRES_USER=bts_admin -e POSTGRES_DB=vuelos_bts `
        -e 'POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 --auth-local=scram-sha-256' `
        --mount "type=volume,source=$volumen,target=/var/lib/postgresql" `
        --mount "type=bind,source=$hba,target=/etc/postgresql/bts/pg_hba.conf,readonly" `
        $imagen -c hba_file=/etc/postgresql/bts/pg_hba.conf
    Verificar-Codigo 'contenedor de prueba'
    $creadoContenedor = $true
    Write-Host 'Esperando inicializacion de la base de prueba (sin puerto publicado)...'
    $limite = (Get-Date).AddMinutes(30)
    do {
        $estado = docker inspect -f '{{.State.Status}}' $contenedor
        Verificar-Codigo 'estado de prueba'
        if ($estado -ne 'running') { throw "Contenedor de prueba: $estado" }
        # pg_isready por TCP solo responde cuando termina el servidor temporal.
        docker exec $contenedor pg_isready -h 127.0.0.1 -U bts_admin -d vuelos_bts -q
        $listo = ($LASTEXITCODE -eq 0)
        if (-not $listo) { Start-Sleep -Seconds 5 }
    } while (-not $listo -and (Get-Date) -lt $limite)
    if (-not $listo) { throw 'Inicializacion no confirmada dentro del plazo de prueba.' }
    # SQL por stdin: evita problemas de comillas y de representacion booleana.
    $consulta = @'
SELECT datname AS base_datos FROM pg_database ORDER BY datname;
CREATE TEMP TABLE comprobacion_bts AS
SELECT 'fact_vuelo' AS objeto, count(*) AS real, 5518856::bigint AS esperado FROM public.fact_vuelo
UNION ALL SELECT 'dim_fecha', count(*), 4017 FROM public.dim_fecha
UNION ALL SELECT 'dim_aerolinea', count(*), 12 FROM public.dim_aerolinea
UNION ALL SELECT 'dim_aeropuerto', count(*), 313 FROM public.dim_aeropuerto
UNION ALL SELECT 'dim_franja_horaria', count(*), 19 FROM public.dim_franja_horaria
UNION ALL SELECT 'dim_cancelacion', count(*), 5 FROM public.dim_cancelacion
UNION ALL SELECT 'dim_clima', count(*), 1191492 FROM public.dim_clima
UNION ALL SELECT 'vw_vuelos_looker', count(*), 5518856 FROM public.vw_vuelos_looker
UNION ALL SELECT 'mv_bi_indicadores', count(*), 178196 FROM public.mv_bi_indicadores
UNION ALL SELECT 'mv_bi_retrasos', count(*), 354938 FROM public.mv_bi_retrasos
UNION ALL SELECT 'mv_bi_patrones', count(*), 2182273 FROM public.mv_bi_patrones
UNION ALL SELECT 'bases adicionales', count(*), 0 FROM pg_database
    WHERE NOT datistemplate AND datname NOT IN ('postgres','vuelos_bts');
SELECT objeto, real, esperado, CASE WHEN real=esperado THEN 'OK' ELSE 'ERROR' END AS estado
FROM comprobacion_bts ORDER BY objeto;
DO $validacion$
BEGIN
    IF EXISTS (SELECT 1 FROM comprobacion_bts WHERE real IS DISTINCT FROM esperado) THEN
        RAISE EXCEPTION 'Conteos o bases no coinciden. Revisar la tabla anterior.';
    END IF;
END;
$validacion$;
'@
    $anterior = $OutputEncoding
    try {
        $OutputEncoding = [Text.UTF8Encoding]::new($false)
        $consulta | docker exec -i $contenedor sh -c 'PGCLIENTENCODING=UTF8 PGPASSWORD=$POSTGRES_PASSWORD exec psql -X -w -h 127.0.0.1 -U $POSTGRES_USER -d $POSTGRES_DB -v ON_ERROR_STOP=1 -f -'
        Verificar-Codigo 'conteos y bases'
    } finally { $OutputEncoding = $anterior }
    docker image inspect $imagen --format '{{.Os}}/{{.Architecture}} {{.Size}} bytes'
    Verificar-Codigo 'inspeccion de imagen'
    Write-Host "IMAGEN BTS CONSTRUIDA Y VALIDADA: $imagen"
} catch {
    if ($creadoContenedor) { docker logs --tail 100 $contenedor }
    throw
} finally {
    if ($creadoContenedor) { docker rm -f $contenedor | Out-Null }
    if ($creadoVolumen) { docker volume rm $volumen | Out-Null }
    if (Test-Path -LiteralPath $contexto) { Remove-Item -LiteralPath $contexto -Recurse -Force }
    $env:POSTGRES_PASSWORD = $claveAnterior
    Pop-Location
}
