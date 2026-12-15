@echo off
title SENTINEL - Hybrid Combat (O Vau + Mountain Pass)
set "PROJECT=%~dp0"
if "%PROJECT:~-1%"=="\" set "PROJECT=%PROJECT:~0,-1%"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%
    pause
    exit /b 1
)
echo.
echo   SENTINEL - Hybrid Combat (Multi-Scenario)
echo   -----------------------------------------
echo   1  Open Scenario Selector (O Vau / Mountain Pass)
echo   2  Mountain Pass Ambush (24 vs 24)
echo   3  O Vau Gorge Ambush (13 vs 20)
echo.
choice /c 123 /n /m "Choose (1-3): "
if errorlevel 3 (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn" -- --scenario=o-vau
    exit /b 0
)
if errorlevel 2 (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn" -- --scenario=mountain-pass
    exit /b 0
)
start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn"
