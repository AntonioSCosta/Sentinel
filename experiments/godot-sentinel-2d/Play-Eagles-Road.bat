@echo off
title SENTINEL: Eagles' Road - Local Godot 2D Launcher
cd /d "%~dp0"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "builds\SENTINEL-Eagles-Road-2D-V0.1.exe" (
    start "" "builds\SENTINEL-Eagles-Road-2D-V0.1.exe"
    exit /b 0
)
if exist "%GODOT_BIN%" (
    start "" "%GODOT_BIN%" --path "%~dp0"
    exit /b 0
)
where godot >nul 2>nul
if %errorlevel%==0 (
    start "" godot --path "%~dp0"
    exit /b 0
)
echo Godot 4.7.2 not found. Please open project.godot in Godot 4.7+.
pause
