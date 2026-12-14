@echo off
title SENTINEL: Eagles' Road - Open World V0.3 (Godot 2D)
rem Usage: Play-Open-World-V0.3.bat [new | continue | seed | practice]   (no argument: menu)
rem Edit PROJECT if the integration worktree moves.
set "PROJECT=C:\Users\joseb\sentinel-2d-v03\experiments\godot-sentinel-2d"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%
    pause
    exit /b 1
)
if not exist "%PROJECT%\project.godot" (
    echo Project not found at %PROJECT%
    pause
    exit /b 1
)
set "MODE=%~1"
if not "%MODE%"=="" goto run
echo.
echo   SENTINEL: Eagles' Road - Open World V0.3
echo   -----------------------------------------
echo   1  Nova campanha (mapa regional, batalhas reais)
echo   2  Continuar a ultima campanha (gravacao automatica)
echo   3  Nova campanha, semente fixa 147 (reproduzivel)
echo   4  Treino tatico (emboscada, defesa da aldeia, incursao ao posto)
echo.
echo   No mapa: clique para marchar, Tab companhia, R descansar, A emboscada, F5 gravar, F9 carregar, L lingua
echo   Na batalha: F6 atmosfera, F7 soldados 24/32 px, F1 controlos
echo.
choice /c 1234 /n /m "Escolhe (1-4): "
if errorlevel 4 (set "MODE=practice" & goto run)
if errorlevel 3 (set "MODE=seed" & goto run)
if errorlevel 2 (set "MODE=continue" & goto run)
set "MODE=new"
:run
if /i "%MODE%"=="practice" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/tactical_practice.tscn"
    exit /b 0
)
set "ARGS="
if /i "%MODE%"=="continue" set "ARGS=-- --continue"
if /i "%MODE%"=="seed" set "ARGS=-- --seed=147"
start "" "%GODOT_BIN%" --path "%PROJECT%" %ARGS%
