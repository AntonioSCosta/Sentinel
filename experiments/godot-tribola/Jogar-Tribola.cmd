@echo off
setlocal
cd /d "%~dp0"
title Sentinel - Tribola
where py.exe >nul 2>nul
if errorlevel 1 goto python
py -3 "%~dp0tools\playtest.py" %*
goto result
:python
python.exe "%~dp0tools\playtest.py" %*
:result
if not errorlevel 1 exit /b 0
echo.
echo Verifica a mensagem acima. Para testar apenas com os corpos de referencia:
echo Jogar-Tribola.cmd --public
pause
exit /b 1
