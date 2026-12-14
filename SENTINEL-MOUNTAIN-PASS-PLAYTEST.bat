@echo off
setlocal
set "ROOT=%~dp0"
set "PROJECT=%ROOT%experiments\godot-sentinel-2d"
set "GODOT=%GODOT_EXE%"
if not defined GODOT set "GODOT=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
  where godot >nul 2>nul
  if not errorlevel 1 set "GODOT=godot"
)
if not exist "%PROJECT%\project.godot" (
  echo Cannot find the Godot project at "%PROJECT%".
  pause
  exit /b 1
)
if not exist "%GODOT%" if not "%GODOT%"=="godot" (
  echo Godot 4.7.2 was not found. Set GODOT_EXE to the Godot executable.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%PROJECT%" --resolution 1600x900 res://scenes/mountain_pass_playtest.tscn
