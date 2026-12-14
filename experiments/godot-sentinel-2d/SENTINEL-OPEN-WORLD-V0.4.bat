@echo off
setlocal
title SENTINEL: Eagles' Road - Open World V0.4
rem SENTINEL-OPEN-WORLD-V0.4.bat - copy this file to the desktop and double-click it.
rem Usage: SENTINEL-OPEN-WORLD-V0.4.bat [new | continue | seed | practice | hybrid]   (no argument: menu)
rem It plays the checkout of branch integration/sentinel-open-world-v04 in PROJECT. Run from inside the project folder,
rem it plays that folder instead. Edit PROJECT or GODOT_BIN below if they live elsewhere.
set "PROJECT=C:\Users\joseb\sentinel-2d-v04\experiments\godot-sentinel-2d"
set "CHECKOUT=C:\Users\joseb\sentinel-2d-v04"
set "BRANCH=integration/sentinel-open-world-v04"
set "REPO=https://github.com/AntonioSCosta/Sentinel.git"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "%~dp0project.godot" set "PROJECT=%~dp0."
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at:
    echo   %GODOT_BIN%
    echo Edit GODOT_BIN at the top of this file.
    pause
    exit /b 1
)
if exist "%PROJECT%\project.godot" goto menu
echo The V0.4 project is not at:
echo   %PROJECT%
where git >nul 2>nul
if errorlevel 1 (
    echo Git is not installed. Check out branch %BRANCH% into %CHECKOUT% and run this file again.
    pause
    exit /b 1
)
choice /c YN /n /m "Download branch %BRANCH% into %CHECKOUT% now? (Y/N): "
if errorlevel 2 exit /b 1
git clone --branch %BRANCH% --single-branch "%REPO%" "%CHECKOUT%"
if errorlevel 1 (
    echo The download failed. Check your GitHub access and try again.
    pause
    exit /b 1
)
if not exist "%PROJECT%\project.godot" (
    echo The project is still missing at %PROJECT%.
    pause
    exit /b 1
)
"%GODOT_BIN%" --headless --path "%PROJECT%" --import >nul 2>nul
:menu
set "MODE=%~1"
if not "%MODE%"=="" goto run
echo.
echo   SENTINEL: Eagles' Road - Open World V0.4
echo   ------------------------------------------
echo   1  New campaign
echo   2  Continue the last campaign (autosave)
echo   3  New campaign, fixed seed 147
echo   4  Tactical practice (default battle engine)
echo   5  Hybrid combat experiment (O Vau, on its own)
echo.
echo   Map: click to march - Tab company - R rest - A ambush - F1 keys - F5 save - F9 load - L language
echo   Encounters: "Fight" uses the default engine; "Fight - hybrid (experimental)" tries the new one.
echo.
choice /c 12345 /n /m "Choose (1-5): "
if errorlevel 5 (set "MODE=hybrid" & goto run)
if errorlevel 4 (set "MODE=practice" & goto run)
if errorlevel 3 (set "MODE=seed" & goto run)
if errorlevel 2 (set "MODE=continue" & goto run)
set "MODE=new"
:run
if /i "%MODE%"=="practice" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/tactical_practice.tscn"
    exit /b 0
)
if /i "%MODE%"=="hybrid" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn"
    exit /b 0
)
set "ARGS="
if /i "%MODE%"=="continue" set "ARGS=-- --continue"
if /i "%MODE%"=="seed" set "ARGS=-- --seed=147"
start "" "%GODOT_BIN%" --path "%PROJECT%" %ARGS%
exit /b 0
