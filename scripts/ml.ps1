param(
  [Parameter(Mandatory = $true)][string]$Image,
  [string]$Profile = 'web',
  [int]$MaxRotations = 5,
  [int]$MaxRetries = 4
)
# modlens read wrapper with automatic Gemini key rotation.
#   429 / RESOURCE_EXHAUSTED / RATE_LIMIT  -> rotate to the next key in the pool, retry
#   Gemini API error 50x                   -> backoff-retry on the same key
$ErrorActionPreference = 'Stop'
$modlensHome = "$env:USERPROFILE\.modlens"
$rotate = Join-Path $modlensHome 'rotate.ps1'
$cli = "$env:USERPROFILE\.dsh\profiles\$Profile\node_modules\@liustack\modlens\dist\main.js"
if (-not (Test-Path $cli)) { $cli = 'modlens' }

$rotations = 0
$retries = 0
$attempt = 0
while ($true) {
  $attempt++
  $out = & node $cli -i $Image 2>&1
  $code = $LASTEXITCODE
  if ($code -eq 0) {
    $out | ForEach-Object { Write-Output $_ }
    exit 0
  }
  $errText = ($out | Out-String)
  if ($errText -match '429|RESOURCE_EXHAUSTED|RATE_LIMIT' -and $rotations -lt $MaxRotations) {
    $rotations++
    Write-Host "[ml] quota hit -> rotating key ($rotations/$MaxRotations)" -ForegroundColor Yellow
    & $rotate rotate | Out-Null
    Start-Sleep -Seconds 2
    continue
  }
  if ($errText -match 'Gemini API error 50[0-9]' -and $retries -lt $MaxRetries) {
    $retries++
    $backoff = 3 * $retries
    Write-Host "[ml] server error -> retrying same key in ${backoff}s" -ForegroundColor Yellow
    Start-Sleep -Seconds $backoff
    continue
  }
  $out | ForEach-Object { Write-Output $_ }
  exit $code
}
