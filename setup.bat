@echo off
REM One-click setup for the Local Firmware Coding Assistant
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
echo.
pause
