@echo off
title SENTINEL 2D V0.2 - Eagles' Road ambush (Godot 2D)
rem Local launcher. Edit PROJECT if the integration worktree moves.
set "PROJECT=C:\Users\joseb\sentinel-2d-v02\experiments\godot-sentinel-2d"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at %GODOT_BIN%
    pause
    exit /b 1
)
echo.
echo   SENTINEL 2D V0.2  -  Emboscada na Estrada das Aguias
echo   ----------------------------------------------------
echo   1  Jogar (dia, soldados de 32 px)
echo   2  Jogar ao anoitecer (noite)
echo   3  Jogar com chuva
echo   4  Jogar com soldados de 24 px
echo.
echo   No jogo:  F6 atmosfera (dia/chuva/noite)   F7 soldados 24/32 px   F1 controlos   F3 desempenho
echo.
choice /c 1234 /n /m "Escolhe (1-4): "
set "ARGS="
if errorlevel 4 set "ARGS=-- --px=24"
if errorlevel 3 if not errorlevel 4 set "ARGS=-- --sky=1"
if errorlevel 2 if not errorlevel 3 set "ARGS=-- --sky=2"
start "" "%GODOT_BIN%" --path "%PROJECT%" %ARGS%
