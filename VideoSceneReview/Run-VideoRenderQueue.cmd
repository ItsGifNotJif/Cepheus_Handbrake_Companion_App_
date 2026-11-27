@echo off
rem Opens the Render queue window directly (for the file server). Same script as the review app.
setlocal
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0VideoSceneReview.ps1" -RenderOnly
if errorlevel 1 (
  echo.
  echo Video Render Queue closed with an error.
  pause
)
endlocal
