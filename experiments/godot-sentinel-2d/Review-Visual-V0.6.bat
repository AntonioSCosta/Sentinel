@echo off
setlocal
title Sentinel - Visual review 0.6
cd /d "%~dp0"
if not defined GODOT_BIN if exist "%USERPROFILE%\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT_BIN=%USERPROFILE%\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_BIN for %%g in ("%~dp0Godot_v4.7.2-stable_win64.exe" "%~dp0godot.exe") do if exist "%%~g" set "GODOT_BIN=%%~g"
if not defined GODOT_BIN for %%g in (godot.exe) do set "GODOT_BIN=%%~$PATH:g"
if not defined GODOT_BIN (
  echo Set GODOT_BIN to your Godot 4.7.2 executable or place godot.exe beside this file.
  pause
  exit /b 1
)
echo Preparing Godot assets...
"%GODOT_BIN%" --path . --headless --import
if errorlevel 1 goto failed
echo 1  Oxthraca - standalone walk   (WASD, E or Space, mouse wheel, Esc)
echo 2  Regional campaign
echo 3  Recorded comparisons
choice /c 123 /n /m "Choose (1-3): "
if errorlevel 3 (
  start "" "%~dp0docs\identity\index.html"
  exit /b 0
)
if errorlevel 2 (
  set "SCENE=res://scenes/main.tscn"
) else (
  set "SCENE=res://scenes/oxthraca_exploration.tscn"
)
"%GODOT_BIN%" --path . --rendering-method gl_compatibility "%SCENE%"
if not errorlevel 1 exit /b 0
:failed
echo Godot stopped. Review the messages above.
pause
exit /b 1
