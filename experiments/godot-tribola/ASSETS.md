# Recursos do protótipo Tribola: origem e licença

Só entram recursos CC0, recursos originais do projeto ou fontes com licença aberta, conforme `art/LICENSES.md`. Os
recursos de outras branches foram **copiados**, nunca movidos, a partir de commits fixos, pelo script
`tools/import-assets.sh`, que corre na raiz do repositório. As branches de origem ficam intactas.

| Pasta neste projeto | Origem (commit fixo) | Conteúdo | Licença | Onde foi verificada |
|---|---|---|---|---|
| `assets/chars/` | `origin/experiment/godot-vau-live` @ `da87861`, `experiments/godot-vau/assets/chars/` | corpo e cabelo Universal Base Characters; animações Universal Animation Library 1 e 2; texturas de roupa repintadas | CC0 1.0 (Quaternius) | `assets/CREDITS.md` @ `da87861`, secção «Personagens e animações» |
| `assets/tex/` | idem, `experiments/godot-vau/assets/tex/` | terreno (erva, seco, rocha) e estrada | CC0 (Poly Haven: coast_sand_rocks_02, forest_ground_04, rock_boulder_dry, rocks_ground_02) | `assets/CREDITS.md` @ `da87861` |
| `assets/fonts/` | idem, `experiments/godot-vau/assets/fonts/` | Cinzel, EB Garamond | SIL Open Font License 1.1 (`assets/fonts/LICENSE.txt`) | `LICENSE.txt` copiado |
| `shaders/vau/` | idem, `experiments/godot-vau/shaders/` | shaders de referência (folhagem, terreno, água, tropas) | código do projeto | — |
| `assets/env/` | `origin/art/lusitanian-environment` @ `abccf15`, `assets/lusitanian-environment/` | sobreiro, cerquinho, urze, feto, bloco e afloramento de granito (LOD0/LOD1), texturas do chão da cena, `manifest.json` | CC0, original do projeto | `art/LICENSES.md` @ `abccf15` e `art/blender/lusitanian_environment/README.md` («Licença») |
| `assets/env/serra/serra.glb` | `tools/build_serra.py` (Blender 4.3) a partir de `assets/environment/models/vegetacao.glb` @ `bc5a1475f7edafed927410549c677d9f62a8ebad` | Granito e carvalhos remodelados, vegetação rasteira e das margens, dois níveis de detalhe | Geometria original do projeto e recursos CC0 (incluindo Poly Haven) | `art/environment/README.md`, §11 e `art/LICENSES.md` @ `bc5a147` |
| `assets/logistics/` | `origin/art/roman-logistics` @ `b44d7db`, `assets/roman-logistics/` | carro, roda, jugo, boi de tiro (Idle/Walk), caixote, saco, ânfora, `manifest.json` | CC0, original do projeto | `art/LICENSES.md` (linhas do carro e do boi) |
| `assets/audio/` | gerado por `tools/gen-ambience.mjs` (síntese determinista, sem amostras) | vento, ribeiro, pássaros (loops) | CC0, original do projeto | este ficheiro |
| `assets/audio/sfx/` | gerado por `tools/gen-sfx.mjs` (síntese determinista, sem amostras) | marcha, carroça, cornetas, choques de armas, pancadas, mortes, gritos, funda, pedra a rolar, alavanca | CC0, original do projeto | este ficheiro |
| `assets/kit/` | `origin/art/tribola-military-kit` @ `6adc7db` (Freebuff), `assets/tribola-military-kit/` | falcata, gládio, pilum, lança, caetra, scutum e montefortino (LOD0 e LOD1 dos escudos e do elmo), `kit_manifest.json`, `INTEGRATION.md` | original do projeto (geometria e texturas procedurais, `tools/tribola-kit/build_kit.py`) | `assets/CREDITS.md` @ `6adc7db` («Kit militar modular de Tribola») e `licence` do `kit_manifest.json` |
| `assets/troops/` | exportado por `tools/export-troops.mjs` a partir de `src/tactical/proto/troops.js` (branch `main` @ `e487e9b`) | 18 variantes de soldados com esqueleto (lusitanos lanceiro, espadeiro, guerreiro, fundeiro e Viriato; romanos legionário, vélite, centurião) e o equipamento desenhado no projeto | corpo Quaternius CC0 1.0; equipamento original do projeto (CC0) | cabeçalho de `troops.js` e `assets/CREDITS.md` (Quaternius) |

Código adaptado, com o crédito no cabeçalho de cada ficheiro:
- `scripts/camera_rig.gd`, adaptado de `experiments/godot-vau/scripts/camera_rig.gd` @ `da87861`;
- `shaders/ground.gdshader` e `shaders/stream.gdshader`, adaptados de `experiments/godot-vau/shaders/` @ `da87861`;
- a malha da erva, de `experiments/godot-vau/scripts/landscape.gd` @ `da87861`.

Equipamento militar (T1.1): as armas, os escudos e o elmo vêm do kit do Freebuff (`assets/kit/`, cópia do commit
fixo, sem alterações aos ficheiros). As tropas em `assets/troops/` passaram a ser exportadas sem a lança, a caetra, a
falcata, o montefortino, o scutum e o penacho cosidos em `troops.js`; ficam a cota, a parma e a pele de lobo do
vélite, o capacete do chefe e a bolsa e a faixa do fundeiro, que o kit não traz. O penacho do centurião é a mesma
caixa de `troops.js`, posta em runtime por cima do elmo do kit. Não houve produção artística nova.

Sons futuros: só CC0 (síntese própria, Kenney CC0 ou Freesound com filtro CC0), com URL, autor e licença de
cada ficheiro registados nesta tabela. Não entram licenças CC-BY-NC nem ficheiros sem direito de redistribuição.

T2V: Viriato (traje «chefe») leva também a caetra do mesmo kit (`KIT_LOADOUT` em `scripts/troops.gd`), para a defesa com
escudo. Sem recursos novos; o penacho do centurião passou a ser um arco gerado em código (`Troops._crest_mesh`) e do
montefortino deixou-se de fora o «botão» do kit (ver T2.0 no README).
