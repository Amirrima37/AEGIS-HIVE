@echo off
cd /d "%~dp0"
if exist "aegis-hive.exe" (
    start "" "aegis-hive.exe" --rendering-driver opengl3
) else (
    call "%~dp0aegis-hive.bat" --gl
)
