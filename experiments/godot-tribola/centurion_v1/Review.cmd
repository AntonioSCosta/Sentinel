@echo off
setlocal
cd /d "%~dp0.."
set "ENGINE="
if defined GODOT_EXE if exist "%GODOT_EXE%" set "ENGINE=%GODOT_EXE%"
if not defined ENGINE if exist "%~1" set "ENGINE=%~f1"
if not defined ENGINE for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" set "ENGINE=%%~$PATH:G"
if not defined ENGINE for %%G in ("%CD%\Godot_v4.7*.exe" "%~dp0Godot_v4.7*.exe") do if exist "%%~fG" set "ENGINE=%%~fG"
if not defined ENGINE (
  echo Drag the Godot 4.7.2 editor executable onto this file.
  echo Arraste o executavel do editor Godot 4.7.2 para este ficheiro.
  pause
  exit /b 1
)
if not exist "centurion_v1\models\Centurion_LOD0.glb" goto problem
"%ENGINE%" --headless --path "%CD%" --import
if errorlevel 1 goto problem
"%ENGINE%" --path "%CD%" res://centurion_v1/review.tscn
if errorlevel 1 goto problem
exit /b 0
:problem
echo Import or launch failed. Check the console above.
echo Falha na importacao ou no arranque. Consulte a consola.
pause
exit /b 1
