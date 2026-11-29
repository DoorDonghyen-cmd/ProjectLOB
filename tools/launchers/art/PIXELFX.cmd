@echo off
node "%~dp0..\..\pixelfx.mjs" %*
exit /b %errorlevel%
