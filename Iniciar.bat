@echo off
rem La ventana limpia es Iniciar.vbs. Este archivo queda para la linea de comandos.
cd /d "%~dp0"
if not "%~1"=="" goto consola
wscript.exe //nologo "%~dp0Iniciar.vbs"
exit /b 0

:consola
title Migracion de perfiles
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0MigracionPerfiles.ps1" %*
if errorlevel 1 (
  echo.
  echo El programa termino con un aviso.
  pause
)
