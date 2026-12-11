$ErrorActionPreference = 'Stop'
$repoPath = Split-Path -Parent $PSScriptRoot
$apiUrl = 'http://127.0.0.1:8788/api/health'
$webUrl = 'http://127.0.0.1:8092/'
$ollamaUrl = 'http://127.0.0.1:11434/api/tags'
$nodePath = (Get-Command node -ErrorAction Stop).Source
$ollamaPath = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'

function Test-Url($Url) {
  try {
    $null = Invoke-RestMethod -Uri $Url -TimeoutSec 2
    return $true
  } catch {
    return $false
  }
}

if (-not (Test-Url $ollamaUrl) -and (Test-Path $ollamaPath)) {
  Start-Process -FilePath $ollamaPath -ArgumentList 'serve' -WindowStyle Hidden
}

if (-not (Test-Url $webUrl)) {
  Start-Process -FilePath $nodePath -ArgumentList @('tool/serve_web.mjs') `
    -WorkingDirectory $repoPath -WindowStyle Hidden
}

if (-not (Test-Url $apiUrl)) {
  Start-Process -FilePath $nodePath -ArgumentList @('--env-file=.env', 'tool/gamevault_api.mjs') `
    -WorkingDirectory $repoPath -Environment @{ GAMEVAULT_API_PORT = '8788' } -WindowStyle Hidden
}

$deadline = (Get-Date).AddSeconds(25)
while ((Get-Date) -lt $deadline -and -not (Test-Url $apiUrl)) {
  Start-Sleep -Milliseconds 700
}

if (-not (Test-Url $apiUrl)) {
  throw 'GameVault no pudo iniciar la API en el puerto 8788. Revisa Ollama y la configuración .env.'
}

Write-Host 'GameVault iniciado:'
Write-Host '  Web: http://localhost:8092'
Write-Host '  API: http://localhost:8788/api/health'
