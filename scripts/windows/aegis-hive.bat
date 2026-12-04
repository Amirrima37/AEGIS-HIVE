@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul 2>&1

REM ==============================================================================
REM Project: Aegis-Hive - Universal Windows Launcher
REM Supports:
REM   1) Exported Windows build (aegis-hive.exe + aegis-hive.pck in same folder)
REM   2) Cloned GitHub repository (auto-detects or installs Godot 4.7.2)
REM Flags: --gl / --opengl (OpenGL 3 compatibility), --test (headless tests)
REM ==============================================================================

set "SCRIPT_DIR=%~dp0"
set "BIN_EXE=%SCRIPT_DIR%aegis-hive.exe"
set "EXTRA_ARGS="
set "RUN_TESTS=0"

:parse_args
if "%~1"=="" goto done_args
if /I "%~1"=="--gl" (
    set "EXTRA_ARGS=!EXTRA_ARGS! --rendering-driver opengl3"
) else if /I "%~1"=="--opengl" (
    set "EXTRA_ARGS=!EXTRA_ARGS! --rendering-driver opengl3"
) else if /I "%~1"=="--test" (
    set "RUN_TESTS=1"
    set "EXTRA_ARGS=!EXTRA_ARGS! --headless res://tests/test_runner.tscn"
) else (
    set "EXTRA_ARGS=!EXTRA_ARGS! %~1"
)
shift
goto parse_args
:done_args

REM When running automated test suite, use Godot Engine binary (export templates reject CLI scene path overrides)
if "!RUN_TESTS!"=="1" goto run_godot_engine

REM Mode 1: Standalone exported binary present next to script
if exist "%BIN_EXE%" (
    cd /d "%SCRIPT_DIR%"
    start "" "%BIN_EXE%" !EXTRA_ARGS!
    exit /b 0
)

REM Mode 2: Cloned GitHub repository
for %%I in ("%SCRIPT_DIR%..\..") do set "REPO_ROOT=%%~fI"
if not defined REPO_ROOT (
    set "REPO_ROOT=%~dp0"
)

if exist "%REPO_ROOT%\builds\windows\aegis-hive.exe" (
    cd /d "%REPO_ROOT%\builds\windows"
    start "" "%REPO_ROOT%\builds\windows\aegis-hive.exe" !EXTRA_ARGS!
    exit /b 0
)

:run_godot_engine
for %%I in ("%SCRIPT_DIR%..\..") do set "REPO_ROOT=%%~fI"
if not exist "%REPO_ROOT%\project.godot" set "REPO_ROOT=%~dp0"

if exist "%REPO_ROOT%\project.godot" (
    set "GODOT_EXE="
    for %%P in (
        "C:\Users\%USERNAME%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
        "C:\Users\%USERNAME%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
        "%LOCALAPPDATA%\AegisHive\godot\Godot_v4.7.2-stable_win64_console.exe"
        "%LOCALAPPDATA%\AegisHive\godot\Godot_v4.7.2-stable_win64.exe"
        "C:\Program Files\Godot\Godot_v4.7.2-stable_win64_console.exe"
    ) do (
        if exist "%%~P" if not defined GODOT_EXE set "GODOT_EXE=%%~P"
    )
    if not defined GODOT_EXE (
        for %%G in (godot4.exe godot.exe) do (
            where %%G >nul 2>&1 && if not defined GODOT_EXE set "GODOT_EXE=%%G"
        )
    )

    if defined GODOT_EXE (
        cd /d "%REPO_ROOT%"
        if not exist "%REPO_ROOT%\.godot\imported" (
            echo [INFO] First-time import of project assets...
            "!GODOT_EXE!" --path "%REPO_ROOT%" --headless --import
        )
        if "!RUN_TESTS!"=="1" (
            echo [TEST] Running tests via !GODOT_EXE!...
            "!GODOT_EXE!" --path "%REPO_ROOT%" !EXTRA_ARGS!
            exit /b !ERRORLEVEL!
        ) else (
            echo [INFO] Launching Project: Aegis-Hive from source via !GODOT_EXE!...
            start "" "!GODOT_EXE!" --path "%REPO_ROOT%" !EXTRA_ARGS!
            exit /b 0
        )
    )

    echo [WARN] Neither aegis-hive.exe nor Godot 4.7.2 was found on this PC.
    if exist "%REPO_ROOT%\AegisHive-Setup.exe" (
        echo [INFO] Starting AegisHive-Setup.exe installer...
        start "" "%REPO_ROOT%\AegisHive-Setup.exe"
        exit /b 0
    )
    if exist "%REPO_ROOT%\builds\windows\AegisHive-Setup.exe" (
        echo [INFO] Starting AegisHive-Setup.exe installer...
        start "" "%REPO_ROOT%\builds\windows\AegisHive-Setup.exe"
        exit /b 0
    )
    echo [INFO] Launching dependency installer...
    powershell -NoProfile -ExecutionPolicy Bypass -File "%REPO_ROOT%\scripts\windows\build_windows.ps1" -RunSetupOnly
    exit /b !ERRORLEVEL!
)

echo [ERROR] Could not locate aegis-hive.exe or project.godot!
pause
exit /b 1