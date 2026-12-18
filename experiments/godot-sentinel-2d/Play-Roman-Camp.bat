@echo off
title SENTINEL - Roman Marching Camp Assault
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"
set "GODOT_BIN=%USERPROFILE%\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot portable executable not found: %GODOT_BIN%
    pause
    exit /b 1
)
start "" "%GODOT_BIN%" --path "%PROJECT%" --rendering-method gl_compatibility "res://scenes/hybrid_combat.tscn" -- --scenario=roman-camp
