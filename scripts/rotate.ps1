param(
  [Parameter(Position = 0)][string]$Action = 'status',
  [Parameter(Position = 1)][string]$Value = ''
)
# Key-pool manager for modlens multi-key rotation.
#   add <key>   add a key to the pool (no-op if present)
#   list        show pool, '>>' marks the active key (masked)
#   rotate      switch the active key to the next one in the pool (persists)
#   status      pool size + active key (masked)
$ErrorActionPreference = 'Stop'
$modlensHome = "$env:USERPROFILE\.modlens"
$poolPath = Join-Path $modlensHome 'api-keys.json'
$configPath = Join-Path $modlensHome 'config.json'

function Read-NoBom($p) {
  $raw = [System.IO.File]::ReadAllText($p)
  if ($raw.Length -gt 0 -and $raw[0] -eq [char]0xFEFF) { $raw = $raw.Substring(1) }
  return $raw
}
function Write-NoBom($p, $content) {
  [System.IO.File]::WriteAllText($p, $content, (New-Object System.Text.UTF8Encoding($false)))
}
function Get-Pool {
  if (-not (Test-Path $poolPath)) { return @() }
  return @((Read-NoBom $poolPath | ConvertFrom-Json))
}
function Save-Pool($keys) {
  Write-NoBom $poolPath ($keys | ConvertTo-Json)
}
function Get-Config { return (Read-NoBom $configPath | ConvertFrom-Json) }
function Save-Config($cfg) { Write-NoBom $configPath ($cfg | ConvertTo-Json -Depth 10) }
function Mask($key) {
  if (-not $key -or $key.Length -le 10) { return $key }
  return $key.Substring(0, 10) + '...'
}

switch ($Action) {
  'add' {
    if (-not $Value) { Write-Error 'usage: rotate.ps1 add <key>'; exit 1 }
    $pool = Get-Pool
    if ($pool -contains $Value) { Write-Host 'already in pool'; exit 0 }
    $pool += $Value
    Save-Pool $pool
    Write-Host "added [$($pool.Count - 1)] $(Mask $Value)"
  }
  'list' {
    $pool = Get-Pool
    if ($pool.Count -eq 0) { Write-Host 'pool empty'; exit 0 }
    $cfg = Get-Config
    $active = $cfg.providers.'gemini-api'.apiKey
    for ($i = 0; $i -lt $pool.Count; $i++) {
      $marker = if ($pool[$i] -eq $active) { '>>' } else { '  ' }
      Write-Host "$marker [$i] $(Mask $pool[$i])"
    }
  }
  'rotate' {
    $pool = Get-Pool
    if ($pool.Count -eq 0) { Write-Error 'pool empty'; exit 1 }
    $cfg = Get-Config
    $current = $cfg.providers.'gemini-api'.apiKey
    $idx = [Array]::IndexOf($pool, $current)
    $nextIdx = ($idx + 1) % $pool.Count
    $next = $pool[$nextIdx]
    $cfg.providers.'gemini-api'.apiKey = $next
    Save-Config $cfg
    Write-Host "rotated: $(Mask $current) -> $(Mask $next) ([$nextIdx])"
  }
  'status' {
    $pool = Get-Pool
    $cfg = Get-Config
    Write-Host "pool: $($pool.Count) keys"
    Write-Host "active: $(Mask $cfg.providers.'gemini-api'.apiKey)"
  }
  default {
    Write-Host 'usage: rotate.ps1 <add|list|rotate|status> [key]'
  }
}
