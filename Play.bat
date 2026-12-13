@echo off
rem Double-click to play Donald Duck: Goin' Quackers.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Play.ps1"
if errorlevel 1 pause
