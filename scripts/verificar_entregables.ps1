# Read-only verification of the local delivery. No database writes or cloud calls.
param([string]$Respaldo = 'datos/procesados/respaldo/vuelos_bts_2016.dump',
      [string]$CarpetaBI = 'datos/procesados/entrega_bi/csv_v1')
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if (-not (Test-Path -LiteralPath $Respaldo -PathType Leaf)) { throw 'Dump not found.' }
    if (-not (Test-Path -LiteralPath "$Respaldo.sha256" -PathType Leaf)) { throw 'Dump SHA256 not found.' }
    $esperado = (Get-Content -LiteralPath "$Respaldo.sha256" -Raw).Trim()
    $hash = (Get-FileHash -LiteralPath $Respaldo -Algorithm SHA256).Hash
    if ($esperado -notmatch '^[0-9a-fA-F]{64}$' -or $hash -ne $esperado) { throw 'Dump SHA256 mismatch.' }
    $info = Get-Item -LiteralPath $Respaldo
    if ($info.Length -le 0) { throw 'Empty dump.' }
    Write-Host "Dump: $($info.Name); bytes=$($info.Length); SHA256=$hash"
    $m = Get-Content -LiteralPath (Join-Path $CarpetaBI 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($m.periodo -ne '2016' -or $m.estado -ne 'validado_localmente' -or $m.fuentes.Count -ne 3 -or [string]$m.kpis.k10 -ne '5518856') { throw 'Manifest not compatible with validated delivery.' }
    $referencia = @{
        'indicadores_2016.csv' = @{filas=178196; bytes=43027068}
        'retrasos_2016.csv' = @{filas=354938; bytes=15811027}
        'patrones_2016.csv' = @{filas=2182273; bytes=91666059}
    }
    $vistos = @{}
    foreach ($f in $m.fuentes) {
        $nombre = [string]$f.archivo
        if (-not $referencia.ContainsKey($nombre) -or $vistos.ContainsKey($nombre)) { throw "Unexpected CSV: $nombre" }
        $vistos[$nombre] = $true
        $ruta = Join-Path $CarpetaBI $nombre
        $info = Get-Item -LiteralPath $ruta
        $hash = (Get-FileHash -LiteralPath $ruta -Algorithm SHA256).Hash
        $r = $referencia[$nombre]
        if ($f.filas -ne $r.filas -or $f.bytes -ne $r.bytes -or $info.Length -ne $r.bytes -or $info.Length -gt 95000000 -or $f.limite_correcto -ne $true -or $hash -ne $f.sha256) { throw "CSV verification failed: $nombre" }
        Write-Host "$nombre : filas=$($f.filas); bytes=$($info.Length); SHA256=$hash"
    }
    Write-Host 'ENTREGABLES LOCALES VERIFICADOS'
} finally { Pop-Location }
