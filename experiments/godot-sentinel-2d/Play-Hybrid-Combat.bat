@echo off
title SENTINEL — Hybrid Combat Experiment (Mode A vs Mode B)
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%
    pause
    exit /b 1
)
start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn"
