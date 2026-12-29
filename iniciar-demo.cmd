@echo off
rem Demostracion local: sin cuenta de Microsoft y solo visible en este equipo. Las alarmas simuladas no se envian.
cd /d "%~dp0"
where node >nul 2>nul || (echo Falta Node.js 22 o superior: https://nodejs.org & pause & exit /b 1)
if not exist "backend\node_modules" call npm --prefix backend install || (pause & exit /b 1)
if not exist "build\web\index.html" (
  where flutter >nul 2>nul || (echo Falta la aplicacion compilada y Flutter no esta instalado: https://docs.flutter.dev/install & pause & exit /b 1)
  call flutter build web --release --no-web-resources-cdn || (pause & exit /b 1)
)
start "" http://localhost:8080
node backend\servidor.mjs --demo
pause
