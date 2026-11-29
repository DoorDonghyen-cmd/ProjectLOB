@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\play_outfit_preview.ps1"
if errorlevel 1 pause
