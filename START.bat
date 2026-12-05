@echo off
cd /d "%~dp0"

set "DB_URL=jdbc:postgresql://localhost:5433/pdfencryptionfolder"
set "DB_USER=securelab"
set "DB_PASSWORD=securelab_demo"

docker compose -f compose.yaml up -d --wait

if errorlevel 1 (
    echo Database startup failed.
    pause
    exit /b 1
)

start "" "%~dp0SecureLab.exe"