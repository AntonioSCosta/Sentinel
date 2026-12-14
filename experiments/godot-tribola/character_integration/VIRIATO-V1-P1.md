# Viriato V1 · P1 e P2 (checkpoint de trabalho)

Data: 2026-12-14. Estado: **experimental, à espera de aprovação visual**. Viriato não está ligado ao `UnitFactory` nem à batalha, e as quatro personagens existentes não foram alteradas.

Os assets (modelo, kit, GLB animado, demos e capturas) estão só no repositório privado `sentinel-assets`, em `viriato_v1/runtime_p1_wip/` e `viriato_v1/review/p1_wip/`. Este repositório tem as ferramentas, a cena de avaliação e o contrato.

## O que foi feito

- **Arte (P1):** fivela sem forma medieval, punhal com bainha, pele de cabra mais escura, cabelo visto de trás, cicatriz, tom de pele, funda do lado certo. Pesos e morphs de pega para cabelo, pele e túnica. Feito em bpy (`tools/viriato/vtex.py`, `fix_body.py`, `fix_weights.py`); sem novas operações Meshy.
- **Equipamento:** duas azagaias LUS-EQ-005 (uma na mão direita, uma de reserva na esquerda), caetra às costas, falcata na bainha (`build_kit.py`, `godot/vir_sockets.gd`, `viriato_kit_sockets.json`).
- **Animação:** 13 clips cozinhados em Godot sobre a base UAL (CC0) com IK de braço limitado pelo pulso (`godot/cook_viriato.gd`): `VIR_idle`, `walk`, `run`, `idle_melee`, `walk_melee`, `run_melee`, `guard`, `block`, `cut`, `thrust`, `throw`, `reload`, `draw`.
- **Validação:** `godot/validate_viriato.gd`, com os limites do Lusitanian Heavy sem os afrouxar: rig, pés, loops, fases, velocidade dos ossos, transições, ombros e cotovelos, pulsos, folga do equipamento ao corpo e contacto das mãos.
- **Cena de avaliação:** `viriato_review/viriato_review.tscn` (teclas 1-9, 0, -, =, ⌫ para os clips; C compara com o Heavy e o Light; Espaço pausa; `--cap` grava os frames).
- **Contrato:** `data/viriato-integration.json`, gerado por `tools/viriato/export_contract.py`. Leva as falhas da validação e o estado "experimental".

## Validação (190 verificações, 18 falhas)

Passam: rig, pés, os loops de repouso, marcha, corrida e guarda, bloqueio, corte, estocada, quase todas as transições e o contacto das mãos fora do desembainhar.

| Clip | Falha | Valor (limite) |
|---|---|---|
| VIR_throw | velocidade do braço direito | 4028 °/s (2500) |
| VIR_throw | elevação e cotovelo direitos | 162° (130), 157° (150) |
| VIR_throw | pulso direito: ulnar e passo | 33° (32), passo por frame acima de 12° |
| VIR_throw | pulso esquerdo: passo | 17,5° por frame (12) |
| VIR_throw | azagaia de reserva na coxa esquerda | -7,7 cm, 11 de 88 frames |
| VIR_throw | caetra das costas no braço direito | -4,0 cm, 5 de 88 frames |
| VIR_reload | azagaia de reserva na coxa direita | -8,3 cm, 34 de 54 frames |
| VIR_draw | pulsos, ombros, contacto das mãos, falcata no tronco, velocidade | o desembainhar cruzado não é alcançável dentro dos limites do pulso: tem de ser redesenhado |
| VIR_guard → VIR_block | velocidade na mistura de 0,12 s | 1585 °/s (1530) |
| VIR_run_melee | abdução do braço direito | 49,9° (40) |
| VIR_run | abdução do braço esquerdo (vem do clip UAL) | 41,9° (40) |
| VIR_walk_melee | desvio radial do pulso esquerdo | 21,9° (15) |

## Revisões independentes

(ver secção seguinte, preenchida com o que os agentes devolveram)

## Ferramentas usadas

Godot 4.7 sem interface (cozinhar, validar, capturar com lavapipe), Blender em bpy sem interface, ffmpeg. Agentes: `art-director` e `character-animation-specialist`. Não há skills de desenho, animação ou design instaladas, e o Blender não foi usado com interface. Créditos Meshy gastos nesta fase: 0 (restam 42).

## Como reproduzir

```sh
G=<godot 4.7>
RT=character_integration/local/sentinel-assets/viriato_v1/runtime
$G --headless --fixed-fps 60 --path character_integration/tools/viriato/godot -s validate_viriato.gd -- \
  --glb $RT/viriato_v1.glb --meta $RT/viriato_v1_meta.json --sockets $RT/viriato_kit_sockets.json
$G --path . character_integration/viriato_review/viriato_review.tscn
```

Os GLB vêm do `sentinel-assets` (privado) para `character_integration/local/`, que o git ignora.
