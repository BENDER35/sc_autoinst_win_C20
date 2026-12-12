@echo off
rem Lanzador Windows para 1. Ver el catálogo completo (delega en el .ps1 de esta carpeta)
setlocal
powershell -ExecutionPolicy Bypass -File "%~dp0sc-autoinst-win-c20.ps1" %*
exit /b %ERRORLEVEL%
