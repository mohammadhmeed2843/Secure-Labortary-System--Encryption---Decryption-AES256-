@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Usage: START_APP.bat [/build ^| /run ^| /setup ^| /help]
rem No argument: prepare database, compile, and launch.

if /i "%~1"=="/help" goto help
if not "%~1"=="" if /i not "%~1"=="/build" if /i not "%~1"=="/run" if /i not "%~1"=="/setup" goto usage_error
pushd "%~dp0" || exit /b 1
set "PROJECT_DIR=%~dp0"
set "OUT=%PROJECT_DIR%out"
set "JAVAFX_LIB=%PROJECT_DIR%lib\javafx-sdk-24\lib"
set "APP_CP=%PROJECT_DIR%lib\*;%OUT%;%PROJECT_DIR%src"

if /i "%~1"=="/setup" goto setup_only
call :find_java
if errorlevel 1 goto failed
if /i "%~1"=="/build" goto build_only
if /i "%~1"=="/run" goto run_only
call :setup_database
if errorlevel 1 goto failed
call :build
if errorlevel 1 goto failed
goto run_only

:setup_only
call :setup_database
if errorlevel 1 goto failed
goto success

:build_only
call :build
if errorlevel 1 goto failed
goto success

:run_only
if not exist "%OUT%\javafxapplication7\App.class" (
    echo [ERROR] Build first with START_APP.bat /build.
    goto failed
)
echo Starting application...
"%APP_JAVA_HOME%\bin\java.exe" --module-path "%JAVAFX_LIB%" --add-modules javafx.controls,javafx.fxml,javafx.swing --enable-native-access=javafx.graphics -cp "%APP_CP%" javafxapplication7.App
if errorlevel 1 goto failed
goto success

:find_java
set "APP_JAVA_HOME="
for /d %%D in ("%PROJECT_DIR%.runtime\jdk-24*") do if exist "%%~fD\bin\javac.exe" set "APP_JAVA_HOME=%%~fD"
if not defined APP_JAVA_HOME if defined JAVA_HOME if exist "%JAVA_HOME%\bin\javac.exe" set "APP_JAVA_HOME=%JAVA_HOME%"
if not defined APP_JAVA_HOME for /d %%D in ("C:\Program Files\Eclipse Adoptium\jdk-24*" "C:\Program Files\Java\jdk-24*") do if exist "%%~fD\bin\javac.exe" set "APP_JAVA_HOME=%%~fD"
if not defined APP_JAVA_HOME (
    echo [ERROR] JDK 24 is required. Set JAVA_HOME or install it under .runtime.
    exit /b 1
)
if not exist "%JAVAFX_LIB%\javafx.controls.jar" (
    echo [ERROR] JavaFX SDK missing: %JAVAFX_LIB%
    exit /b 1
)
exit /b 0

:build
echo === Build ===
if not exist "%OUT%" mkdir "%OUT%"
if not exist "%OUT%" exit /b 1
set "SOURCES_FILE=%OUT%\sources.txt"
powershell -NoProfile -Command "$sources = @(Get-ChildItem -LiteralPath 'src' -Filter '*.java' -Recurse | ForEach-Object { [char]34 + $_.FullName.Replace('\', '/') + [char]34 }); [IO.File]::WriteAllLines($env:SOURCES_FILE, $sources, (New-Object Text.UTF8Encoding $false))"
if errorlevel 1 exit /b 1
"%APP_JAVA_HOME%\bin\javac.exe" -encoding UTF-8 --module-path "%JAVAFX_LIB%" --add-modules javafx.controls,javafx.fxml,javafx.swing -cp "%PROJECT_DIR%lib\*" -d "%OUT%" @"%SOURCES_FILE%"
if errorlevel 1 exit /b 1
rem src is on the runtime classpath, so resources need no duplicate copies.
echo Build complete.
exit /b 0

:setup_database
where psql >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Add PostgreSQL's bin folder to PATH.
    exit /b 1
)
rem Defaults match the application's existing local database configuration.
if not defined PGPASSWORD set "PGPASSWORD=0000"
echo Preparing database...
psql -X -v ON_ERROR_STOP=1 -h localhost -U postgres -d postgres -f "%PROJECT_DIR%setup_database.sql"
exit /b %errorlevel%

:success
popd
exit /b 0

:failed
echo [ERROR] Operation failed.
popd
if "%~1"=="" pause
exit /b 1

:usage_error
echo [ERROR] Unknown option: %~1
call :help
exit /b 1

:help
echo Usage: START_APP.bat [/build ^| /run ^| /setup ^| /help]
echo No argument: prepare database, compile, and launch.
echo /build: compile only. /run: launch existing output. /setup: database only.
exit /b 0
