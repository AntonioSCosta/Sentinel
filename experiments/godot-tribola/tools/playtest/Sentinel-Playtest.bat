@echo off
chcp 65001 >nul
set "G=C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
set "P=C:\Users\joseb\sentinel-tribola-fb\experiments\godot-tribola"
:menu
cls
echo  SENTINEL - Playtest local (feature/tribola-combat-anim-polish)
echo  ------------------------------------------------------------
echo   1  Comparar soldados: mortes e estocada do LH (original vs refinada)
echo   2  Combate 4v4 com os 4 arquetipos
echo   3  Batalha de Tribola (carroca, bois, comboio, LH)
echo.
echo   4  Duelo 1v1            5  3v3            6  3v3 em encosta
echo   7  Grupos de 30 *       8  Grupos de 60 *  9  Menu normal do jogo
echo   0  Sair
echo.
echo   Cenarios: F5 recomeca, F3 desempenho, Esc fecha.
echo   F7 liga/desliga a vegetacao transparente, F8 a luz de preenchimento dos soldados.
echo   Comparacao (1): teclas 1-6 repouso/guarda/marcha/corrida/ataques/bloqueio, 7 automatico,
echo   8 estocada do LH original (esq.) vs refinada (dir.), 9 todos morrem,
echo   Z X C V B N morte de um so (LL, LH, Roman Heavy, Roman Light, LH orig., LH ref.),
echo   A/D roda, W/S ou roda do rato aproxima, L nomes, F luz.
echo   * 30 e 60: a IA e O(n2); ~25 fps e ~3 fps na GTX 1060 (ver relatorio).
echo.
choice /c 1234567890 /n /m "Escolhe: "
set "R=%errorlevel%"
if %R%==10 exit /b
if %R%==1 start "" "%G%" --path "%P%" res://character_integration/lineup.tscn
if %R%==2 start "" "%G%" --path "%P%" -- --scenario=four_archetypes_4v4
if %R%==3 start "" "%G%" --path "%P%" -- --lh
if %R%==4 start "" "%G%" --path "%P%" -- --scenario=lh_duel_1v1
if %R%==5 start "" "%G%" --path "%P%" -- --scenario=lh_skirmish_3v3
if %R%==6 start "" "%G%" --path "%P%" -- --scenario=lh_skirmish_3v3_slope
if %R%==7 start "" "%G%" --path "%P%" -- --scenario=lh_group_30
if %R%==8 start "" "%G%" --path "%P%" -- --scenario=lh_group_60
if %R%==9 start "" "%G%" --path "%P%"
goto menu
