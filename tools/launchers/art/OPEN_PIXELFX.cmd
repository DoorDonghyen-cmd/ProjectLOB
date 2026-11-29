@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\open_pixelfx.ps1" %*
exit /b %errorlevel%
