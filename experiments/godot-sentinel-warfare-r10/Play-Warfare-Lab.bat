@echo off
title SENTINEL R10-A - Warfare Lab
rem Set GODOT_BIN to your Godot 4.7.2 if it is somewhere else.
if not defined GODOT_BIN set "GODOT_BIN=%USERPROFILE%\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%
    pause
    exit /b 1
)
rem The first start imports the pictures and sounds; without it the scene does not open.
"%GODOT_BIN%" --headless --path "%~dp0." --import >nul 2>&1
rem Godot itself sometimes crashes in its first import (seen once in four); the second goes on where it stopped.
if errorlevel 1 "%GODOT_BIN%" --headless --path "%~dp0." --import >nul 2>&1
start "" "%GODOT_BIN%" --path "%~dp0."
