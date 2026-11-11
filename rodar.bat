@echo off
REM Roda o Dosy no Chrome.
REM Na primeira vez pede a chave GRATIS do Groq e salva em env.json (que nao vai para o GitHub).
cd /d "%~dp0"

if not exist env.json goto pedir
findstr /c:"gsk_" env.json >nul 2>&1
if %errorlevel%==0 goto rodar

:pedir
echo.
echo Crie sua chave gratis em https://console.groq.com/keys
set "KEY="
set /p KEY=Cole sua chave do Groq (comeca com gsk_) e aperte Enter:
if "%KEY%"=="" (
  echo Nenhuma chave digitada. O app vai abrir em modo offline.
  > env.json echo { "GROQ_API_KEY": "", "ANTHROPIC_API_KEY": "" }
) else (
  > env.json echo { "GROQ_API_KEY": "%KEY%", "ANTHROPIC_API_KEY": "" }
  echo Chave salva em env.json.
)

:rodar
call flutter pub get
call flutter run -d chrome --dart-define-from-file=env.json --dart-define=DEMO_DATA=true
