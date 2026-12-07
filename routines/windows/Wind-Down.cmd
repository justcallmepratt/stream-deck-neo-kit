@echo off
rem Runs Wind-Down.ps1 next to this file. Bypass applies to this one run only.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Wind-Down.ps1"
