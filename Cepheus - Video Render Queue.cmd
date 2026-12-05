@echo off
rem Opens the Render queue window directly (for the file server). Same script as the review app.
setlocal
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Cepheus - Main Core.ps1" -RenderOnly
if errorlevel 1 (
  echo.
  echo Cepheus - Video Render Queue closed with an error.
  pause
)
endlocal
