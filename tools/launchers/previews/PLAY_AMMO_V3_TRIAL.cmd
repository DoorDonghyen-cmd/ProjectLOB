@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\play_ammo_v3_trial.ps1"
if errorlevel 1 pause
