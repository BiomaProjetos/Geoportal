@echo off
chcp 65001 >nul
echo Empacotando as bases do Geoportal Bioma...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0empacotar-bases.ps1"
echo.
pause
