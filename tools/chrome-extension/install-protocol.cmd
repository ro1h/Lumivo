@echo off
chcp 65001 >nul
setlocal
set "EXE=%~1"
if not defined EXE set "EXE=%~dp0..\..\lumivo_qml_ui.exe"
if not exist "%EXE%" (
  echo Usage: install-protocol.cmd "full path to lumivo_qml_ui.exe"
  exit /b 1
)
for %%I in ("%EXE%") do set "EXE=%%~fI"
reg add "HKCU\Software\Classes\lumivo" /ve /d "URL:Lumivo Protocol" /f >nul
reg add "HKCU\Software\Classes\lumivo" /v "URL Protocol" /d "" /f >nul
reg add "HKCU\Software\Classes\lumivo\shell\open\command" /ve /d "\"%EXE%\" \"%%1\"" /f >nul
if errorlevel 1 (
  echo [Error] Failed to register the lumivo:// protocol
  pause
  exit /b 1
)
echo Registered the lumivo:// protocol: %EXE%
pause
