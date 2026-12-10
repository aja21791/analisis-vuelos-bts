# Respaldo lógico de la base original. No redirigir binarios con PowerShell.
param([string]$Salida = 'datos/procesados/respaldo/vuelos_bts_2016.dump')
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
if (Test-Path -LiteralPath $Salida) { throw "Ya existe $Salida. Elija otra ruta." }
if (Test-Path -LiteralPath "$Salida.part") { throw "Ya existe $Salida.part." }
$dir = Split-Path -Parent $Salida
if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$remoto = '/tmp/bts-' + [guid]::NewGuid().ToString('N') + '.dump'
function Verificar-Codigo { param([string]$Paso) if ($LASTEXITCODE -ne 0) { throw "Fallo: $Paso (codigo $LASTEXITCODE)" } }
try {
    docker compose exec -T postgres sh -c 'PGPASSWORD=$POSTGRES_PASSWORD exec pg_dump -w -h 127.0.0.1 -U $POSTGRES_USER -d $POSTGRES_DB -Fc --no-owner --no-privileges -f $1' sh $remoto
    Verificar-Codigo 'pg_dump'
    docker compose exec -T postgres pg_restore --list $remoto
    Verificar-Codigo 'lectura del indice del respaldo'
    docker compose cp "postgres:$remoto" "$Salida.part"
    Verificar-Codigo 'copia del respaldo'
    if ((Get-Item -LiteralPath "$Salida.part").Length -le 0) { throw 'Respaldo vacio' }
    Move-Item -LiteralPath "$Salida.part" -Destination $Salida
    $hash = Get-FileHash -LiteralPath $Salida -Algorithm SHA256
    $hash.Hash.ToLowerInvariant() | Set-Content -LiteralPath "$Salida.sha256" -Encoding ascii
    Get-Item -LiteralPath $Salida | Select-Object Name,Length
    $hash
    Write-Host 'RESPALDO GENERADO; restauracion de prueba pendiente.'
} finally {
    docker compose exec -T postgres rm -f $remoto
}
