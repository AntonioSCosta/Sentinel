# P2A handoff: R2-H Hostile Highlands in the Godot campaign

Branch `feature/sentinel-hostile-highlands-p2a`, from `art/sentinel-hostile-highlands-v07` @ `cc8395b` (which is
`715b01f` + the P1 gallery). Commit: see `git log -1` on this branch. Not merged anywhere.

## Done
- `tools/build_region_r2h.py` writes `data/campaign/region.json` at 280 x 256 km from committed inputs only
  (`tools/r2h/terrain_1km.npz`, `layout.json`, `v06_sites.json`). No temporary paths. `--check` exits 1 if a place
  is unreachable. All 40 place ids kept (fields other than `cell` copied from V0.6); every place reachable.
- Terrain from real elevation: `M`/`h` from relief and height, `f` from the painted woodland, `~` only for the two
  large rivers (drainage >= 12,000 km2, diagonal leaks closed), Roman roads `=` and tracks `:` from the P1 layout.
- Crossings: 5 open (`bridge_aquae` bridge, `ferry_barca`, `ford_ripae`, `ford_vau`, `ford_upper` as fords) plus
  1 hidden (`shallows_hidden` -> hidden path `shallows`). This is the "five vs six" of P1: six crossings, one hidden.
- Penhas Negras moved off the 1974 m summit to rough ground at 1100-1500 m. Conistorgis kept at the south edge;
  its `history.basis` now says it is a direction, not a location.
- Patrol routes (same five names) rebuilt around their home posts; 8 hidden paths re-placed with the same ids/kinds.
- `map_view.gd`: for a 280 x 256 region the ground is one painted texture (`assets/region/r2h_ground.jpg`, same
  layout as the cells) instead of the procedural chunks. Older regions still use the chunks.
- Verified: the campaign boots, HUD and log run, company at Penedo
  (`production/qa/evidence/hostile-highlands-p2a/01-campaign-start-normal-zoom.jpg`, Linux, lavapipe).

## Update (functional completion)
- 48 places live: 7 new castros (identity, profile, secret, role text in `strings.json`) + `castra_aestiva` fort in
  `world_rules.json`; `build_region_r2h.py` builds all 48. The company now starts beside Vau (as in V0.6).
- Save v4: `SaveGame.VERSION = 4`; `WorldUpgrade.to_v4` carries positions by nearest old place
  (`data/campaign/region_v06_anchors.json`, offset <= 1.5 km, off rivers), drops walking orders, resets patrols to
  their beat, re-lays the explored trail (3x3), keeps ids, resources, roster, intel, receipts, pending encounter.
  `tools/test_save_v4.gd` (22 checks) loads a real 715b01f save (`tests/campaign/fixtures/v3_seed49_h233.json`).
- Concept/ground scripts are now path-independent (`R2H_WORK`, `R2H_PROJECT`; see `docs/visual-v07/tools/README.md`);
  the full chain was not re-run after that change.

## Tests (Linux, headless)
Pass: `test_save_v4` OK, `test_sentinel_2d` 33/33, `test_open_world_v03` 57/57, `test_oxthraca_campaign` 23/23,
`test_sentinel_v2` 17/17, `test_hybrid_combat` 46/46, `test_playtest_flow` 9/9.
`journey_v07 --seed=49` 14/15: Vau, rumour, recruit, trade, Oxthraca on foot, back, combat, save/load pass; the one
failure is "A Roman force meets the company on the way" (patrol beats are now far from Vau).
`tests/campaign/run_tests.gd`: 85 pass, **11 fail**:
- Legacy-world assertions (V2 valley, V3 cell-for-cell, "new quarters", v2/v3 save "explored row moved"): the
  V0.6 world no longer ships; superseded by `test_save_v4`. Rewrite or retire them with approval; not edited.
- Geography-dependent behaviour (need R2-H fixtures): acceptance flow ("patrol_2 never seen"), punishment raid,
  two choices diverge, quiet band hears rumours, and the hidden paths `shallows` / `smugglers_ford` (placed on
  arbitrary river cells, so they shorten nothing: fix placement in `build_region_r2h.py`).

## Update (strategic crossings)
- `pick_crossings` in `build_region_r2h.py` now places the hidden shallows by measurement: river cells with land on both
  banks, >= 25 km from open crossings, >= 14 km from the map edge, scored by the walking hours saved between pairs of
  native places (company speeds, Dijkstra). One per large river:
  - `shallows` (174, 31), north river: Cova da Loba -> Fonte da Moura 270 h -> 152 h (-44 %); secret now held by Fraguas (42 km).
  - `smugglers_ford` (46, 232), south river: Castro Velho -> Lapa do Sul 132 h -> 79 h (-40 %); secret held by Interannia (45 km).
  Rome's grid never holds them. `tools/test_hidden_crossings.gd` (12 checks) verifies banks, saving and Rome.
- `world_experience_test` (shallows at V0.6 cell 12,14) and `world_expansion_test` (anta -> erisana) encode V0.6
  coordinates; they stay failing, superseded by `test_hidden_crossings`. Not edited.
- `deep_ford` (156, 38) keeps its simple placement; it is not yet measured.

## Known issues / next
1. Patrol beats so a patrol crosses the start area; measure `deep_ford` the same way.
2. Decide the 11 legacy tests with the owner.
3. Terrain sharpness: ground is 125 m/px stretched 3.5x; render 4480x4096 or add a detail layer.
4. No browser/Windows build, no performance measurement.
Launch: `godot --path experiments/godot-sentinel-2d`. Evidence: `production/qa/evidence/hostile-highlands-p2a/`.

## Presença romana e deep_ford (checkpoint seguinte)

- Bug corrigido: as estradas romanas estavam transpostas em `region.json` (as células do layout são [linha, coluna] a 0,5 km).
- Patrulhas reescritas sobre o mapa real: `road_south` e `ford_watch` percorrem estradas entre fortes; `hill_sweep`, `river_watch` e `south_bank` vigiam povoações e travessias estratégicas. Nenhuma patrulha foi posta junto a Vau para satisfazer a seed 49. O norte fica pouco controlado.
- `deep_ford` medido: 145 h → 114 h (-21 %) entre Cromeleque e Montado, no sul, uma volta à ponte romana. Mais modesto que `shallows` (-40 %) e `smugglers_ford` (-47 %), de propósito. Roma continua a não o usar.
- `shallows` e `smugglers_ford` ficam fixos nas posições aprovadas; o `smugglers_ford` agora liga Castra Vetera a Lapa Sul.
- `tools/test_hidden_crossings.gd` cobre os três (12 -> 15 verificações).

### Regression gate (final)

- Suite de campanha: **96 passam, 0 falham**. Os 11 testes legados foram adaptados, nenhum apagado:
  - raides, defesa da aldeia e escolhas divergentes: a aldeia alvo é a mais próxima do forte de `patrol_3` (Souto ficou a ~130 km); o comportamento não mudou;
  - aceitação: espera a patrulha na sua estrada e a coluna de abastecimento (os fortes chamam os primeiros comboios por volta do dia 50);
  - caminhos escondidos: células e pares lidos da região; `deep_ford` e `herders_track` incluídos;
  - mundo V2/V3 e quarteirões: de "célula a célula" para "todos os lugares históricos sobrevivem" e quatro quadrantes com água, relevo, estrada e lugares;
  - migrações v2/v3: continuam a ler os saves reais; a linha explorada deixou de ser comparada célula a célula (a grelha mudou; `to_v4` volta a traçá-la, coberto por `test_save_v4`).
- `herders_track` não poupava nada (10,1 h vs 10,3 h); agora corre 14 km de montanha para oeste de Penhas Negras: 10,9 h → 6,0 h.
- Jornada seed 49: 0 falhas em 2 de 3 execuções. A fixture coloca o bando junto de `patrol_3` (sem mexer em patrulhas); a batalha em tempo real pode terminar em derrota e então o ramo "derrota" verifica o recibo uma vez. Verificação dos caídos corrigida (procurava `key` no cronista; os mortos vão para `company.fallen`).
- Textura `r2h_ground.jpg`: coerente com as estradas corrigidas (brilho +16,9 nas células `=`; transposta -0,8). Não regenerada.
- Captura: `production/qa/evidence/hostile-highlands-p2a/04-roman-road-and-patrol.jpg`.

### Ainda por fazer
- Ritmo: primeiros comboios só por volta do dia 50.
- A jornada continua dependente do resultado da batalha em tempo real.
- Sem validação em Windows nem em GPU real.

## Recuperação da direção de arte regional (checkpoint para aprovação)

- `r2h_ground.jpg` perdeu o que dava identidade ao renderer anterior: árvores, cristas e picos carimbados à mão, rios e estradas como fitas nítidas, clareiras legíveis, aldeias integradas. Ficou um relevo sombreado desfocado, tipo satélite.
- Proposta: usar o renderer por chunks de V0.6/V0.7.1 (`regional_landscape.gd`) sobre a geografia R2-H, com o rio afinado só na pintura (Zhang-Suen) para ficar uma fita limpa em vez de blocos. Simulação, `region.json` e testes intactos.
- Ativar com `--stamped` (argumento de utilizador). **Por omissão continua o `r2h_ground.jpg`**: nada muda no resto do mundo até haver aprovação.
- Capturas Godot reais, mesmo zoom e mesmo arranque (1600x900): `production/qa/evidence/regional-art-recovery/` (01 anterior, 02 atual, 03 proposta, 00 recortes lado a lado).
- Por afinar antes de generalizar: o mundo inteiro está muito povoado de relevo carimbado (80 % de colinas e montanha no raster), falta o grade frio/azulado do fog anterior e clareiras abertas entre bosques; 70 chunks de 1120x728 px (~230 MB de render targets) pedem medição de memória e tempo de arranque.

## Refinamento artístico R2-H (checkpoint para aprovação visual)

Ainda atrás de `--stamped`; o `r2h_ground.jpg` fica como recurso de reserva. Só pintura: simulação, geografia, travessias e testes intactos.

- **Montanhas**: já não há carimbos dispersos. `assets/region/r2h_height.png` (elevação real 280x256, 8 bit, gerada de `tools/r2h/terrain_1km.npz`) dá a crista (célula acima da média 5x5: picos), o ombro (cristas menores) e o vale/passagem (aberto, com mato). Mundos antigos sem o mapa usam o carimbo anterior.
- **Rios**: esqueleto de 1 célula, relaxamento da linha (4 passes) com bordas de travessia fixas (pontes e vaus ficam exatamente onde a simulação os tem), e largura 12–21 px variável ao longo do curso.
- **Floresta**: sem alterações de código; as massas vêm do mapa de tipos e já lêem-se como manchas densas com clareiras. Laranjas dos carvalhos algo saturados.
- **Medidas** (lavapipe, CPU, 1600x900): arranque + chunks ~4,7-5,0 s; memória de texturas ~500 MB (70 chunks de 1120x728 mais atlas); memória estática ~128 MB. Mais do dobro do previsto; falta comparar com o renderer antigo e testar em GPU real.
- **Ainda por fazer**: atmosfera (equilíbrio entre o azul frio do V0.7.1 e o brilho atual), aldeias e campos (só Vau visto), estrada romana com aspeto próprio (no corredor lê-se igual a um trilho), picos ligeiramente grandes e escuros, relevo das planícies.
- Capturas Godot reais: `production/qa/evidence/regional-art-refinement/` (Vau, serra, floresta, corredor romano; 1600x900).

## Vertical Slice V0.2A — early gameplay recovery (branch feature/sentinel-vs-v02a-early-gameplay)

- Painel de lugar: a chave de reconstrução incluía a hora de jogo; ao ritmo rápido o painel reconstruía-se e redimensionava-se cada ~1 s (pisca). Passa a depender só de dia/noite.
- Ritmo: todos os fortes romanos estavam a 137–200 km de Vau, por isso nada aparecia organicamente. O `castra_aestiva` (já existente) passa a acampamento de verão a ~25 km a norte de Vau; `patrol_5` tem casa lá e uma ronda `vau_watch` (acampamento, Vau, Souto); `convoy_4` abastece-o e a reserva inicial do acampamento é baixa (8) para o comboio ser chamado cedo. Os saves v3/v4 antigos voltam a ler casa e rota das regras (`to_v4`).
- Medido em 5 seeds (11–15), sem teleportes: o bando fica parado até ver uma patrulha e depois segue-a com o comando normal. Primeira patrulha visível às 19 h de jogo em todas; primeira ação (contacto) às 21,5–24,25 h (campo aberto ou defesa de aldeia). Ao ritmo normal (0,87 h/s) são ~22 s e ~25–28 s; ao rápido (2,3 h/s) ~8 s e ~10 s. Muito mais cedo que os alvos de 2–4 e 5–8 min: não há mais nenhuma forma de os atrasar sem mover Roma de novo.
- Limitações: `castra_ripae` perdeu patrulha e comboio (a SE fica menos vigiada); o comboio do acampamento ainda tem de percorrer ~230 km desde o depósito; o painel não foi observado a piscar nem validado visualmente; a jornada seed 49 não foi repetida nesta ronda.
