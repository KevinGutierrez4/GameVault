param(
  [string]$Model = 'qwen3.5:4b',
  [string]$CustomModel = 'gamevault-gamer'
)
$ErrorActionPreference = 'Stop'
$ollama = Get-Command ollama -ErrorAction SilentlyContinue
if (-not $ollama) {
  $ollamaExe = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'
  if (Test-Path $ollamaExe) { $ollama = @{ Source = $ollamaExe } }
}
if (-not $ollama) { throw 'Instala Ollama desde https://ollama.com/download/windows y vuelve a ejecutar este script.' }
$ollamaExe = $ollama.Source
& $ollamaExe pull $Model
if ($LASTEXITCODE -ne 0) { throw "No se pudo descargar el modelo base $Model." }
$modelfile = Join-Path $PSScriptRoot 'Modelfile.gamevault'
& $ollamaExe create $CustomModel -f $modelfile
if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el asistente $CustomModel." }
Write-Host "Listo. GameVault IA usa el modelo local $CustomModel."
