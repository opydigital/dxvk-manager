@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
start "" /max powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Import-Module '%SCRIPT_DIR%DXVKManager.psd1' -Force; Show-CompatMenu"
endlocal
