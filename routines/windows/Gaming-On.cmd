@echo off
rem Turns gaming mode on by hand (for games not started from Playnite).
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Gaming-Mode.ps1" -Action Start
