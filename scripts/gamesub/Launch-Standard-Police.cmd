@echo off
setlocal
if not exist "%~dp0Lumivo.exe" exit /b 1
set "GAMESUB_POLICE_FAST_SCAN=0"
start "" /d "%~dp0" "%~dp0Lumivo.exe"
endlocal
