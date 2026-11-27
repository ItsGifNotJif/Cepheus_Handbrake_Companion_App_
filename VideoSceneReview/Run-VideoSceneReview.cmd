@echo off
setlocal
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0VideoSceneReview.ps1"
if errorlevel 1 (
  echo.
  echo Video Scene Review closed with an error.
  pause
)
endlocal
