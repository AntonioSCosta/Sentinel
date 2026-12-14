# Recuperação do projeto 3D (suspenso a 2026-12-14)

O desenvolvimento 3D em Godot está suspenso. Este ficheiro diz como repor o estado exato.

## Código: repositório público `AntonioSCosta/Sentinel`

| Branch | Commit | Conteúdo |
|---|---|---|
| `feature/tribola-full-battlefield` | `02e9e9f` | base: campo de batalha Tribola completo |
| `feature/tribola-combat-anim-polish` | `ac1aa40` | morte do Roman Heavy V2 / Lusitanian Light, estocada do LH V1.5, testes, cena de comparação |
| `wip/tribola-visual-perf` | este commit | câmara, vegetação, F7/F8, desempenho da IA, launcher (`tools/playtest/`) |

```
git clone https://github.com/AntonioSCosta/Sentinel.git
cd Sentinel
git switch wip/tribola-visual-perf
```

## Recursos privados: repositório privado `AntonioSCosta/sentinel-assets` (`main`, `6dab4ed`)

Clonar para `experiments/godot-tribola/character_integration/local/sentinel-assets` (pasta ignorada pelo git):

```
git clone https://github.com/AntonioSCosta/sentinel-assets.git experiments/godot-tribola/character_integration/local/sentinel-assets
```

| Recurso | Caminho no sentinel-assets |
|---|---|
| Roman Heavy V2 | `tribola_local/humanoids/roman_heavy_v2_smooth_grip.glb`, `heavy_v2s_m22_anims.res` |
| Roman Light V1.1 | `tribola_local/humanoids/roman_light_v1.glb`, `tribola_local/runtime/equipment/ROM-EQ-005/` |
| Lusitanian Light | `tribola_local/humanoids/lusitan_light_v1_smooth_grip.glb`, `lusitan_light_v1_posture_v6.res` |
| Lusitanian Heavy V1.5 | `lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb` + capacete `lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb` |
| Viriato V1 | `viriato_v1/` (P1 em curso: `runtime_p1_wip/viriato_v1.glb`) |
| Boi | `draft_ox_v1/runtime/draft_ox_v1.glb` |

O resto de `character_integration/local/` (`humanoids/`, `runtime/`, `attachment-profiles.json`) corresponde a
`sentinel-assets/tribola_local/`: copiar o conteúdo dessa pasta para `character_integration/local/`.

## Executar

Godot 4.7.2. Launcher: `tools/playtest/Sentinel-Playtest.bat` (ajustar os caminhos de Godot e do projeto).
Cena de comparação: `res://character_integration/lineup.tscn`. 4v4: `--scenario=four_archetypes_4v4`.
