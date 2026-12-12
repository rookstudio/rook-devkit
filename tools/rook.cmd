@echo off
rem Rook Devkit for cmd.exe. Delegates to the PowerShell wrapper and Git Bash.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0rook.ps1" %*
exit /b %ERRORLEVEL%
