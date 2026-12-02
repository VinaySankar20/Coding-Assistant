@echo off
REM Capture a serial/UART log with timestamps. Stop with Ctrl+C.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0capture-log.ps1" %*
