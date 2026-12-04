@echo off
setlocal
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Cepheus - Main Core.ps1"
if errorlevel 1 (
  echo.
  echo Cepheus - Video Scene Review closed with an error.
  pause
)
endlocal
