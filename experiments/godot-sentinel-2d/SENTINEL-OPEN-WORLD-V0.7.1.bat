@echo off
setlocal
title SENTINEL: Eagles' Road - Integrated Vertical Slice V0.7.1
rem SENTINEL-OPEN-WORLD-V0.7.1.bat - copy this file to the desktop and double-click it.
rem Usage: SENTINEL-OPEN-WORLD-V0.7.1.bat [new | continue | journey | exe | oxthraca | hybrid | practice]   (no argument: menu)
rem With SENTINEL-EaglesRoad-V0.7.1.exe in the same folder, option 4 needs neither Godot nor the checkout.
rem It plays the checkout of branch integration/sentinel-open-world-v071 in PROJECT. Run from inside the project folder,
rem it plays that folder instead. Edit PROJECT or GODOT_BIN below if they live elsewhere.
set "PROJECT=C:\Users\joseb\sentinel-2d-v071\experiments\godot-sentinel-2d"
set "CHECKOUT=C:\Users\joseb\sentinel-2d-v071"
set "BRANCH=integration/sentinel-open-world-v071"
set "REPO=https://github.com/AntonioSCosta/Sentinel.git"
set "GODOT_BIN=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if exist "%~dp0project.godot" set "PROJECT=%~dp0."
set "EXE=%~dp0SENTINEL-EaglesRoad-V0.7.1.exe"
if /i "%~1"=="exe" goto exe
if not exist "%GODOT_BIN%" (
    echo Godot 4.7.2 not found at:
    echo   %GODOT_BIN%
    echo Edit GODOT_BIN at the top of this file.
    pause
    exit /b 1
)
if exist "%PROJECT%\project.godot" goto menu
echo The V0.7.1 project is not at:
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
echo   SENTINEL: Eagles' Road - Integrated Vertical Slice V0.7.1
echo   -------------------------------------------------------
echo   1  New campaign
echo   2  Continue the last campaign (autosave)
echo   3  New campaign, journey seed 49 (the recorded journey)
echo   4  Standalone executable (if SENTINEL-EaglesRoad-V0.7.1.exe sits next to this file)
echo   5  Oxthraca ruins on their own (own discoveries, not the campaign's)
echo   6  Hybrid combat V3 on its own (O Vau or Mountain Pass)
echo   7  Tactical practice (previous battle engine)
echo.
echo   Map: click a place to see it and march - 1-4 speed - C follow - wheel zoom - Tab company
echo        R rest - A ambush - F1 keys - F5 save - F9 load
echo   Places: Enter walks Oxthraca on foot (WASD, E to read or leave by an exit).
echo   Encounters: "Fight" opens Hybrid Combat V3 on the ground the encounter names;
echo               "Previous engine (O Vau)" keeps the old battle as a fallback.
echo.
choice /c 1234567 /n /m "Choose (1-7): "
if errorlevel 7 (set "MODE=practice" & goto run)
if errorlevel 6 (set "MODE=hybrid" & goto run)
if errorlevel 5 (set "MODE=oxthraca" & goto run)
if errorlevel 4 (set "MODE=exe" & goto run)
if errorlevel 3 (set "MODE=journey" & goto run)
if errorlevel 2 (set "MODE=continue" & goto run)
set "MODE=new"
:run
if /i "%MODE%"=="exe" goto exe
if /i "%MODE%"=="practice" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/tactical_practice.tscn"
    exit /b 0
)
if /i "%MODE%"=="oxthraca" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/oxthraca_exploration.tscn"
    exit /b 0
)
if /i "%MODE%"=="hybrid" (
    start "" "%GODOT_BIN%" --path "%PROJECT%" "res://scenes/hybrid_combat.tscn"
    exit /b 0
)
set "ARGS="
if /i "%MODE%"=="continue" set "ARGS=-- --continue"
if /i "%MODE%"=="journey" set "ARGS=-- --seed=49"
start "" "%GODOT_BIN%" --path "%PROJECT%" %ARGS%
exit /b 0
:exe
if not exist "%EXE%" (
    echo SENTINEL-EaglesRoad-V0.7.1.exe is not next to this file.
    echo Put the executable in the same folder, or choose 1-3 to play with Godot.
    pause
    exit /b 1
)
start "" "%EXE%"
exit /b 0
