@echo off
rem Ascension reading check. Default: first win scene. Other: OPEN_ASCENSION_CHECK.cmd -Scene ladder7
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\open_ascension_check.ps1" %*
if errorlevel 1 pause
