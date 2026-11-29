@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\open_results_preview.ps1" %*
