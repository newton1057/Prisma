$ErrorActionPreference = 'Stop'
$Support = Join-Path $env:LOCALAPPDATA 'Prisma'
$RuntimePath = Join-Path $Support 'runtime.json'
if (-not (Test-Path $RuntimePath)) {
    throw 'Prisma no está abierto; no hay un mensaje reciente que repetir.'
}
$Runtime = Get-Content $RuntimePath -Raw | ConvertFrom-Json
if (-not $Runtime.port -or -not $Runtime.token) {
    throw 'No se pudo leer la conexión local de Prisma.'
}
$Headers = @{ 'X-Prisma-Token' = $Runtime.token }
try {
    Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$($Runtime.port)/repeat" -Headers $Headers -ContentType 'application/json' -Body '{}' | Out-Null
} catch {
    throw 'No se pudo contactar a Prisma. ¿Está abierto?'
}
