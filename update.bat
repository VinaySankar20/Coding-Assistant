@echo off
REM Copy the latest config, rules and settings - no installs, no downloads
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" -UpdateOnly
echo.
pause
