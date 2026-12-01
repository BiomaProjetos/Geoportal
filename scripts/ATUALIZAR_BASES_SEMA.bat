@echo off
chcp 65001 >nul
rem Atualiza as bases da SEMA-MT (atualizar-bases-sema.ps1) e empacota para o Geoportal Bioma.
echo ==== 1/2  Baixando as bases novas da SEMA-MT ====
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0atualizar-bases-sema.ps1" -SemPausa
echo.
echo ==== 2/2  Empacotando para o Geoportal Bioma ====
set SEM_PAUSA=1
set "EMP=%~dp0empacotar-bases.ps1"
if not exist "%EMP%" set "EMP=C:\Users\Gian Lima\Desktop\BIOMA ENGENHARIA\BASES GERAL\empacotar-bases-geoportal.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%EMP%"
echo.
echo Fim. Os zips para a VPS estao em BASES GERAL\GEOPORTAL_BASES
pause
