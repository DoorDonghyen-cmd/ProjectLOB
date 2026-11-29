@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\open_supply_review.ps1" %*
if errorlevel 1 pause
