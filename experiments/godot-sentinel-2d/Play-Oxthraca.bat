@echo off
title SENTINEL: Eagles' Road - Ruins of Oxthraca (playable)
cd /d "%~dp0"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    where godot >nul 2>nul
    if %errorlevel%==0 (
        start "" godot --path "%~dp0" --resolution 1280x720 "res://scenes/oxthraca_exploration.tscn"
        exit /b 0
    )
    echo Godot 4.7.2 not found. Open project.godot in Godot 4.7 or later.
    pause
    exit /b 1
)
start "" "%GODOT_BIN%" --path "%~dp0" --resolution 1280x720 "res://scenes/oxthraca_exploration.tscn"
