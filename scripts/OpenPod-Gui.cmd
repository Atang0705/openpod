@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
if exist "%SCRIPT_DIR%scripts\OpenPod-Gui.ps1" (
  set "ROOT_DIR=%SCRIPT_DIR%."
  set "GUI_SCRIPT=%SCRIPT_DIR%scripts\OpenPod-Gui.ps1"
) else (
  set "ROOT_DIR=%SCRIPT_DIR%.."
  set "GUI_SCRIPT=%SCRIPT_DIR%OpenPod-Gui.ps1"
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%GUI_SCRIPT%" -ProjectRoot "%ROOT_DIR%" -ConfigPath "%ROOT_DIR%\config\settings.properties"
