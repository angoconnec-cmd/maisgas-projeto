@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
title MaisGas - Android
set "SDK=%ANDROID_HOME%"
if not defined SDK set "SDK=%ANDROID_SDK_ROOT%"
if not defined SDK set "SDK=%LOCALAPPDATA%\Android\Sdk"
if exist "%ProgramFiles%\Android\Android Studio\jbr\bin\java.exe" set "JAVA_HOME=%ProgramFiles%\Android\Android Studio\jbr"
if defined JAVA_HOME set "PATH=%JAVA_HOME%\bin;%PATH%"
where flutter >nul 2>&1 || (echo Flutter nao encontrado no PATH. & goto erro)
where java >nul 2>&1 || (echo Java do Android Studio nao encontrado. & goto erro)
if exist "android\key.properties" (echo Use uma copia limpa do projecto sem key.properties. & goto erro)
if not exist "android\app\google-services.json" (
  echo Seleccione google-services.json do Firebase.
  call :pick json
  if errorlevel 1 goto erro
  call :copyfirebase || goto erro
)
powershell -NoProfile -Command "$j=Get-Content -Raw 'android/app/google-services.json' | ConvertFrom-Json; if ($j.project_info.project_id -ne 'maisgas-440d8' -or $j.client.client_info.mobilesdk_app_id -notcontains '1:1062439851220:android:628ee4873537a2775c5741') {exit 1}" || (echo Configuracao Firebase incorrecta. & goto erro)
echo A compilar. A primeira compilacao pode demorar.
call flutter pub get || goto erro
call flutter build apk --release --no-pub --target-platform android-arm,android-arm64 || goto erro
set "BT="
for /f "delims=" %%D in ('dir /b /ad /o-n "%SDK%\build-tools"') do if not defined BT if exist "%SDK%\build-tools\%%D\apksigner.bat" set "BT=%SDK%\build-tools\%%D"
if not defined BT (echo Instale Android SDK Build-Tools no Android Studio. & goto erro)
set "APK=build\app\outputs\flutter-apk\app-release.apk"
set "OUT=build\MaisGas-assinado.apk"
if not exist "%APK%" goto erro
echo Seleccione MaisGas-Assinatura-Android.p12. A senha sera pedida pelo apksigner.
call :pick p12
if errorlevel 1 goto erro
call "%BT%\apksigner.bat" sign --ks "%chosen%" --ks-type PKCS12 --ks-key-alias maisgas-android --out "%OUT%" "%APK%"
if errorlevel 1 goto erro
call :verify "%OUT%" novo
if errorlevel 1 goto erro
set "NOVO=%cert%"
echo Seleccione o APK oficial anterior v21 para confirmar a assinatura.
call :pick apk
if errorlevel 1 goto erro
call :verify "%chosen%" antigo
if errorlevel 1 goto erro
if /i not "%NOVO%"=="%cert%" (echo Certificados diferentes. & goto erro)
"%BT%\aapt.exe" dump badging "%OUT%" | findstr /b /c:"package: name='ao.maisgas.mais_gas.app' versionCode='22'" >nul || goto erro
"%BT%\aapt.exe" dump badging "%chosen%" | findstr /b /c:"package: name='ao.maisgas.mais_gas.app' versionCode='21'" >nul || goto erro
copy /y "%OUT%" "mais-gas-android-v22.apk" >nul || goto erro
echo SUCESSO - assinatura igual a v21. Ficheiro mais-gas-android-v22.apk
certutil -hashfile "mais-gas-android-v22.apk" SHA256
pause
exit /b 0

:copyfirebase
copy /y "%chosen%" "android\app\google-services.json" >nul
exit /b %errorlevel%

:pick
set "chosen="
for /f "usebackq delims=" %%F in (`powershell -NoProfile -STA -Command "Add-Type -AssemblyName System.Windows.Forms; $d=New-Object System.Windows.Forms.OpenFileDialog; $d.Filter='Ficheiro %1|*.%1'; if ($d.ShowDialog() -eq 'OK') {$d.FileName}"`) do set "chosen=%%F"
if not defined chosen exit /b 1
exit /b 0

:verify
set "cert="
call "%BT%\apksigner.bat" verify --print-certs "%~1" >"build\%2-cert.txt"
if errorlevel 1 exit /b 1
for /f "tokens=6" %%H in ('findstr /b /c:"Signer #1 certificate SHA-256 digest:" "build\%2-cert.txt"') do set "cert=%%H"
if not defined cert exit /b 1
exit /b 0

:erro
echo Processo interrompido. Nao publique nem instale o resultado.
pause
exit /b 1
