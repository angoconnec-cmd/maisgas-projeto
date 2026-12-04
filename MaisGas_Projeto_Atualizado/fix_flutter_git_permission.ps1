$ErrorActionPreference = 'Stop'

$flutterPath = 'C:\Users\JAMPONES\develop\flutter'

if (-not (Test-Path -LiteralPath $flutterPath -PathType Container)) {
    Write-Error "Pasta do Flutter nao encontrada: $flutterPath"
    exit 1
}

Write-Host "A autorizar apenas esta pasta para o Git: $flutterPath"
git config --global --add safe.directory $flutterPath

Write-Host "Verificando a configuracao..."
git config --global --get-all safe.directory | Select-String -SimpleMatch $flutterPath

Write-Host "Concluido. Agora tente novamente: flutter pub get"
