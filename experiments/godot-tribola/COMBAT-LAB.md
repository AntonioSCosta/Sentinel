# SENTINEL Combat Lab (Godot)

O primeiro duelo jogável do prototype de combate, em Godot, fase 2 da série de protótipos (`prototype/combat-system-v1` × `prototype/godot-combat-v1`).

## 0. Estado

- Base técnica: o motor do protótipo JavaScript (`prototype/combat/combat-proto.mjs`, commit `2a9be86`).
- Sistemas Godot reutilizados: `Agent`, `PlayerController`, `AIController`, `Match` (portados do browser game).
- Duelo: 1 vs 1 (controlado vs IA individual), personagens provisórios.

## 1. Arquitetura

- `scripts/combat_lab_sim.gd` → `LabSim` estende `Match`: contexto de simulação do duelo (fases, stats, eventos).
- `scripts/combat_lab.gd` → `CombatLab` estende `Node3D`: orquestra o duelo, o input do jogador, a câmara, o
  feedback visual e o registo de eventos.
- `scripts/combat_lab_test.gd` → checks headless automatizados.

Separação pretendida: simulação (`LabSim`) / estado do combatente (`Agent` + controllers) / input do jogador
(`PlayerController`) / input da IA (`AIController`) / eventos (`LabSim.events`) / apresentação visual (`CombatLab`).

## 2. Controles

- Movimento: WASD (+ Shift corrida) → input `combat_lab_move_*`.
- Ataque: botão esquerdo do rato → `combat_lab_attack`.
- Bloqueio: botão direito do rato → `combat_lab_block`.
- Run: Shift → `combat_lab_run`.

## 3. Validação headless

- `godot --headless --path experiments/godot-tribola -s res://scripts/combat_lab_test.gd`
- Última execução: **exit 0 — todos os checks PASS**:

| Check | Resultado |
| --- | --- |
| spawn | PASS — dois combatentes vivos |
| IA ataca | PASS — o legionário pousou um golpe no jogador |
| player atinge dentro do alcance | PASS — o golpe do jogador chegou à strike phase e magoou |
| player falha fora do alcance | PASS — golpe fora do reach não magoou |
| bloqueio | PASS — o golpe foi bloqueado |
| separação | PASS — combatentes sobrepostos empurram-se |
| espada-vs-lança | PASS — o polearmista (lança) resolveu para a espada |
| morte | PASS — o jogador morreu de um golpe fatal |

- Correções desta sessão que destravaram o fluxo: fix do clip no `_begin_swing` (o swing agora gira no clip correto),
  clock de swing (`_wind_t`/`_wind_rate`) no `PlayerController` para as janelas de wind-up / strike / recover, e
  isolamento de estado entre checks (sem novo swing a partir de `attack_down` residual).

## 4. Entrega

- Branch: `prototype/godot-combat-v1`.
- Draft PR contra `experiment/godot-tribola`.
- Export: `SENTINEL-Combat-Lab-V1.exe` (se o ambiente permitir).
