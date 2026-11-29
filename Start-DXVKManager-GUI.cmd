@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
start "" powershell.exe -STA -WindowStyle Hidden -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Import-Module '%SCRIPT_DIR%DXVKManager.psd1' -Force; Show-CompatGui"
endlocal
