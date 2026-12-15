@echo off
chcp 65001 >nul
setlocal
title ZeldaOc - Instalador automatico de Longshot + Zelda
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1"
echo.
pause
