# Créditos de texturas

Todas as texturas abaixo são do Poly Haven e estão sob licença **CC0** (domínio público). Atribuição não é obrigatória; fica aqui por cortesia.

| Pasta | Asset | Página |
|---|---|---|
| terrain_grass | coast_sand_rocks_02 | https://polyhaven.com/a/coast_sand_rocks_02 |
| terrain_dry | forest_ground_04 | https://polyhaven.com/a/forest_ground_04 |
| terrain_rock | rock_boulder_dry | https://polyhaven.com/a/rock_boulder_dry |
| road | rocks_ground_02 | https://polyhaven.com/a/rocks_ground_02 |
| camp_ground | mud_cracked_dry_03 | https://polyhaven.com/a/mud_cracked_dry_03 |
| bark_pine | chinese_cedar_bark | https://polyhaven.com/a/chinese_cedar_bark |
| bark_oak | bark_platanus | https://polyhaven.com/a/bark_platanus |
| castro_stone | stone_wall_04 | https://polyhaven.com/a/stone_wall_04 |
| wood | raw_plank_wall | https://polyhaven.com/a/raw_plank_wall |
| iron | rusty_metal_03 | https://polyhaven.com/a/rusty_metal_03 |
| leather | leather_white | https://polyhaven.com/a/leather_white |
| foliage/oak_leaves.png | tree_small_02 (leaf blades, recomposed on searsia_lucida twigs) | https://polyhaven.com/a/tree_small_02 |
| foliage/shrub_leaves.png | searsia_lucida (leaves and twigs, recomposed) | https://polyhaven.com/a/searsia_lucida |
| foliage/fern_leaves.png | fern_02 (frondes recortadas do atlas e recompostas numa touceira) | https://polyhaven.com/a/fern_02 |
| foliage/moss_clump.png | moss (licopódios recortados do atlas e recompostos) | https://polyhaven.com/a/moss |
| foliage/grass_tuft.png | grass_medium_01 (tufos recortados do atlas e recompostos) | https://polyhaven.com/a/grass_medium_01 |

## Personagens e animações (CC0)
- Corpo e cabelos: **Universal Base Characters** — Quaternius (CC0 1.0). Texturas do corpo repintadas como túnicas.
- Animações: **Universal Animation Library 1 e 2** — Quaternius (CC0 1.0). https://quaternius.com

## Cavalo

`assets/chars/horse.glb.js` — cavalo animado (galope) dos exemplos do three.js (`examples/models/gltf/Horse.glb`, repositório sob licença MIT), modelo original do projeto ro.me (mirada).
- Adereços (saco de marcha, barril, caixas, tenda, balde, armeiro): **KayKit Medieval Hexagon Pack** — Kay Lousberg (CC0 1.0). https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0

## Bibliotecas servidas a partir de `vendor/` (ver `tools/vendor-deps.mjs`)

- **three.js** 0.160.0 — MIT. https://threejs.org
- **Rapier** (`@dimforge/rapier3d-compat`) 0.12.0 — Apache-2.0. https://rapier.rs
- **Cinzel** e **EB Garamond** — SIL Open Font License 1.1, via `@fontsource`. https://fonts.google.com


## Logística romana (peças do Blender)

- **Carro de abastecimento, roda, saco, ânfora, caixote, rolo de corda e jugo** (`assets/roman-logistics/models/*.glb`): modelados no Blender para o projeto. O atlas de cor e o normal map são gerados em numpy pelo próprio construtor (`art/blender/roman_logistics/src/logistics_build.py`); não há modelos, scans nem texturas de terceiros. Licença: CC0 (original). Base histórica e orçamentos em `art/blender/roman_logistics/README.md`.
- **Boi de tiro** (`assets/roman-logistics/models/ox.glb`): modelado, esqueletado e animado no Blender para o projeto (`art/blender/roman_logistics/src/draft_build.py`); pelo, chifre e casco gerados em numpy no próprio construtor. Licença: CC0 (original).

## Mapa 3D (peças do Blender)

- **Casa redonda lusitana** (`assets/map/models/casa_redonda.glb`): modelada no Blender para o projeto; colmo gerado em numpy no próprio gerador e o grão da pedra cozido a partir da textura rock_boulder_dry do Poly Haven (CC0). Fontes, reprodução e licenças em `art/LICENSES.md` e `art/blender/README.md`.

## Kit militar modular de Tribola (primeira geração)

- Geometria, texturas procedurais, manifesto e scripts de build:
  trabalho original deste repositório, gerado por `tools/tribola-kit/build_kit.py`.
- Corpo base, cabelos e animações usados na demo: **Universal Base Characters**
  e **Universal Animation Library 1–2** — Quaternius (CC0 1.0).
  https://quaternius.com
- Render de validação: **Godot 4.7.2** (MIT), com Xvfb e llvmpipe.
  https://godotengine.org
- O kit não usa Blender nem descarrega texturas externas no build.
