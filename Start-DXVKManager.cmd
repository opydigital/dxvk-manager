@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
where wt.exe >nul 2>&1
if %ERRORLEVEL%==0 (
    start "" wt.exe -M --title "DXVKManager" powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Import-Module '%SCRIPT_DIR%DXVKManager.psd1' -Force -PassThru | ForEach-Object { Show-CompatMenu }"
) else (
    start "" /max powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Import-Module '%SCRIPT_DIR%DXVKManager.psd1' -Force -PassThru | ForEach-Object { Show-CompatMenu }"
)
endlocal
