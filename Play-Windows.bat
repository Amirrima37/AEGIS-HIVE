@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul 2>&1

REM ==============================================================================
REM Project: Aegis-Hive - Quick Root Launcher (Windows)
REM 1-Click execution for anyone downloading or cloning the repository.
REM ==============================================================================

cd /d "%~dp0"

REM 1. Delegate to scripts\windows\aegis-hive.bat if present
if exist "%~dp0scripts\windows\aegis-hive.bat" (
    call "%~dp0scripts\windows\aegis-hive.bat" %*
    exit /b !ERRORLEVEL!
)

REM 2. Direct binary launch if builds\windows exists
if exist "%~dp0builds\windows\aegis-hive.exe" (
    echo [INFO] Starting Project: Aegis-Hive (Release Build)...
    cd /d "%~dp0builds\windows"
    start "" "%~dp0builds\windows\aegis-hive.exe" %*
    exit /b 0
)

REM 3. If AegisHive-Setup.exe is present in root, launch setup/doctor
if exist "%~dp0AegisHive-Setup.exe" (
    echo [INFO] Opening Aegis-Hive Setup & Dependency Doctor...
    start "" "%~dp0AegisHive-Setup.exe"
    exit /b 0
)

echo [ERROR] Could not find builds\windows\aegis-hive.exe or AegisHive-Setup.exe!
pause
exit /b 1