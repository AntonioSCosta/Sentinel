@echo off
rem Launches SENTINEL: Eagles' Road — Open World V1. Needs Godot 4.7 on PATH, or set GODOT to its full path.
setlocal
if "%GODOT%"=="" set GODOT=godot
"%GODOT%" --path "%~dp0" %*
if errorlevel 1 echo Could not start Godot. Install Godot 4.7 and add it to PATH, or set GODOT=C:\path\to\Godot.exe
pause
