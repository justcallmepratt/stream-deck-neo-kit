@echo off
rem Turns gaming mode off and puts back what Gaming on changed.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Gaming-Mode.ps1" -Action Stop
