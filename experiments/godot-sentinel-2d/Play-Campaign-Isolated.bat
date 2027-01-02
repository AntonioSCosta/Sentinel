@echo off
setlocal
rem Plays the campaign of the checkout this file stands in, with saves of its own, so other versions' saves are left alone.
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
for %%I in ("%~dp0..\..") do set "APPDATA=%USERPROFILE%\sentinel-saves\%%~nxI"
if not exist "%APPDATA%" mkdir "%APPDATA%"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%. Edit GODOT_BIN in this file.
    pause
    exit /b 1
)
if "%~1"=="check" echo %APPDATA%& exit /b 0
start "" "%GODOT_BIN%" --path "%~dp0."
