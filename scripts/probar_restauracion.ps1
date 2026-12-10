# Restaura en una BD nueva, nunca en la BD principal. No elimina bases.
param([string]$Archivo = 'datos/procesados/respaldo/vuelos_bts_2016.dump',
      [string]$BasePrueba = 'vuelos_bts_prueba_restauracion')
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
if ($BasePrueba -notmatch '^vuelos_bts_prueba_[a-z0-9_]+$' -or $BasePrueba.Length -gt 63) { throw 'Nombre de prueba invalido.' }
if (-not (Test-Path -LiteralPath $Archivo -PathType Leaf)) { throw 'Respaldo no encontrado.' }
if (-not (Test-Path -LiteralPath "$Archivo.sha256" -PathType Leaf)) { throw 'Falta SHA256.' }
$esperado = (Get-Content -LiteralPath "$Archivo.sha256" -Raw).Trim()
if ((Get-FileHash -LiteralPath $Archivo -Algorithm SHA256).Hash -ne $esperado) { throw 'SHA256 no coincide.' }
$remoto = '/tmp/bts-restore-' + [guid]::NewGuid().ToString('N') + '.dump'
function Verificar-Codigo { param([string]$Paso) if ($LASTEXITCODE -ne 0) { throw "Fallo: $Paso (codigo $LASTEXITCODE)" } }
$codificacionAnterior = $OutputEncoding
try {
    # createdb aborta si la base ya existe. No se utiliza --clean ni --create.
    docker compose exec -T postgres sh -c 'test "$1" != "$POSTGRES_DB" || exit 3; PGPASSWORD=$POSTGRES_PASSWORD exec createdb -w -h 127.0.0.1 -U $POSTGRES_USER -T template0 $1' sh $BasePrueba
    Verificar-Codigo 'creacion de base aislada'
    docker compose cp $Archivo "postgres:$remoto"
    Verificar-Codigo 'copia del respaldo al contenedor'
    docker compose exec -T postgres sh -c 'PGPASSWORD=$POSTGRES_PASSWORD exec pg_restore -w -h 127.0.0.1 -U $POSTGRES_USER --no-owner --no-privileges --exit-on-error --single-transaction -d $1 $2' sh $BasePrueba $remoto
    Verificar-Codigo 'restauracion'
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    foreach ($f in @('sql/validaciones/02_validar_integridad.sql','sql/validaciones/03_validar_vista.sql','sql/validaciones/04_validar_vistas_bi.sql')) {
        Get-Content -LiteralPath $f -Raw -Encoding UTF8 | docker compose exec -T postgres sh -c 'PGCLIENTENCODING=UTF8 PGPASSWORD=$POSTGRES_PASSWORD exec psql -X -w -h 127.0.0.1 -U $POSTGRES_USER -d $1 -v ON_ERROR_STOP=1 -f -' sh $BasePrueba
        Verificar-Codigo $f
    }
    Write-Host "RESTAURACION VALIDADA EN $BasePrueba. La base original no fue modificada."
} finally {
    $OutputEncoding = $codificacionAnterior
    docker compose exec -T postgres rm -f $remoto
}
