# Soldados de Tribola — kit v2, demonstração Godot

Kit autoral para o guerreiro lusitano e o legionário romano, montado sobre **o corpo que Tribola
usa** (`assets/chars/body.glb`, Quaternius, 65 ossos) e demonstrável fora do jogo, com o kit militar
original ao lado para comparação.

```
art/soldiers-v2/
  assets/chars/        body.glb, anim_ual1.glb, anim_ual2.glb   (cópia do experimento Tribola, CC0)
  assets/troops/       troops.json, troops.bin                  (cópia do experimento Tribola)
  assets/kit/models/   falcata, gladius, caetra, scutum, montefortino   (kit v1, cópia, CC0 do projeto)
  assets/kit_v2/       as peças v2, uma por ficheiro, geometria já no espaço do osso
  assets/kit_v2/textures/  atlas único (cor, normal, ORM) em JPG e PNG
  kit_manifest.json    sockets, transformações, triângulos, diferenças em relação ao v1
  scripts/troops.gd    montagem do experimento Tribola, adaptada para vestir o v1 ou o v2
  scripts/demo.gd      as vistas e as capturas
  scenes/demo.tscn     cena principal
  docs/captures/       pares v1/v2, mesma câmara, luz, pose e distância
```

## Correr

```sh
# uma vez: dependências do import
godot --headless --path art/soldiers-v2 --import

# as capturas (36 imagens em docs/captures/)
godot --path art/soldiers-v2
```

Num ambiente sem GPU (o que foi usado para produzir as capturas): ver `tools/capturas.sh`, que
arranca Xvfb + llvmpipe. As imagens em `docs/captures/` foram produzidas assim, com Godot 4.7.2 e
OpenGL 4.6 em llvmpipe (`Mesa 26.3.1`), não numa GPU real.

## As vistas

`front`, `profile`, `back` (Idle), `march` (Walk), `run` (Sprint), `attack` (Sword_Attack),
`defence` (Idle_Shield), `tactical` (16 m) e `thirdperson` (câmara próxima, à altura do ombro).
Cada vista é fotografada duas vezes por soldado — `guerreiro-v1-*` e `guerreiro-v2-*` — com a mesma
câmara, a mesma luz, a mesma pose e a mesma distância. Só o kit muda.

## Montagem

Cada peça é um GLB cuja geometria já está no espaço do osso que a segura (`Head`, `hand_l`, `hand_r`,
`spine_01`, `calf_l`). Segue-se `BoneAttachment3D` com `Transform3D.IDENTITY`:

```gdscript
var att := BoneAttachment3D.new()
att.bone_name = "hand_l"          # ou Head, hand_r, spine_01, calf_l
skel.add_child(att)
att.add_child((load("res://assets/kit_v2/scutum.glb") as PackedScene).instantiate())
```

Não há `SHIELD_OFFSET` nem `HELMET_XFORM`: a pega do escudo está no punho e a cale do elmo assenta
na testa porque a geometria foi construída assim, não porque o runtime a desloca. Ver
[`kit_manifest.json`](kit_manifest.json) e [`INTEGRATION-CLAUDE.md`](INTEGRATION-CLAUDE.md).

## O que este kit não é

- Não é o kit modular substituído: as peças têm os mesmos nomes e os mesmos sockets, mas geometria e
  materiais próprios. As diferenças estão listadas no manifesto (`differences_from_v1`).
- Não toca no experimento `experiment/godot-tribola`: o projeto foi copiado para aqui e o original
  não é alterado. O guia para o integrar lá está em `INTEGRATION-CLAUDE.md`.
- Não inclui vélite, centurião nem Viriato, e não faz merge.
