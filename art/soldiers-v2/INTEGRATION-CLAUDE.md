# Integrar o kit v2 no projeto Tribola (para o Claude)

O kit vive em `art/soldiers-v2/assets/kit_v2/` na branch `art/tribola-soldiers-v2`. Não há
alterações em `experiment/godot-tribola`: a integração é uma cópia de ficheiros e três mudanças em
`scripts/troops.gd`.

## 1. O que copiar

| Para | De |
|---|---|
| `assets/kit_v2/*.glb` | `art/soldiers-v2/assets/kit_v2/*.glb` |
| `assets/kit_v2/textures/*.jpg` | `art/soldiers-v2/assets/kit_v2/textures/*.jpg` (e os `.png`, se quiseres ler as imagens diretamente) |
| `kit_manifest.json` (opcional) | `art/soldiers-v2/kit_manifest.json` |

Onze peças: `falcata`, `gladius`, `caetra`, `scutum`, `montefortino`, `cap` (barrete lusitano),
`belt`, `cingulum`, `puttee_l`, `puttee_r`, `ocrea`.

## 2. Montagem

Cada GLB tem **uma** malha, um material e a geometria já no espaço do osso indicado no manifesto.
Monta-se com identidade, sem offsets:

```gdscript
var att := BoneAttachment3D.new()
att.bone_name = sockets[piece]["bone"]     # Head | hand_l | hand_r | spine_01 | calf_l | calf_r
sk.add_child(att)
att.add_child((load("res://assets/kit_v2/%s.glb" % piece) as PackedScene).instantiate())
```

O que isto substitui no `troops.gd` atual:

- `SHIELD_OFFSET` e `shield_xform`: deixam de ser precisos (a pega está no punho).
- `HELMET_XFORM`: deixa de ser preciso (a cale foi medida à cabeça de `troops.bin`).
- Os remendos do montefortino do kit v1 (`knob` fora, `finial` assentado, `brim` estreitado,
  material de duas faces): a peça v2 já é uma cúpula fechada com aro, guarda de nuca e abas.

## 3. Material

Um atlas para todas as peças: `textures/soldado_atlas_color.jpg` (sRGB),
`..._normal.jpg` (Non-Color), `..._orm.jpg` (Non-Color; oclusão no vermelho, rugosidade no verde,
metalidade no azul). As peças já trazem o material no GLB, mas o importador do Godot 4.7 não liga as
texturas de um material glTF que aponta para um `.jpg`: o `scripts/troops.gd` da demo constrói o
`StandardMaterial3D` a partir das imagens (`_tex()`), e o mesmo se recomenda aqui.

## 4. LOD

As peças v2 são LOD0. `troops.gd` espera `<peça>_lod1` para os escudos e o elmo; enquanto não
existirem LOD1 v2, mantém-se o LOD1 do kit v1 para essas duas peças, ou desliga-se `visibility_range`
para elas. Nesta entrega não há LOD1 v2.

## 5. O que muda em relação ao kit v1

- **Elmo**: cúpula construída sobre a elipse do crânio (0,181 × 0,221 m) com 10 mm de folga; aro em
  cima da testa, guarda de nuca atrás, abas com discos. Sem `HELMET_XFORM` nem escala 1,05.
- **Escudos**: a face interior fica a 10 mm do punho; a pega é uma barra que vai do punho à madeira.
  No scutum a face pintada é a de fora e a spina, os rebites e a pega estão na face interior.
- **Materiais**: um atlas e três texturas para os dois soldados, em vez de até nove materiais por
  romano.
- **Peças novas**: barrete de tendão com três cristas, cinto e fivela, puttees (lusitano); cingulum
  com avental, bainha e ócrea (legionário).

## 6. O que ainda não está à altura (para revisão, não para copiar às cegas)

As capturas de `docs/captures/` mostram-no sem esconder: a pintura do scutum do v2 lê-se mais fraca
do que a do v1; a caetra fica alta tapando o peito; as lâminas de falcata e gládio são estreitas e
escuras; a paleta do atlas está dessaturada de mais. A montagem, o encaixe do elmo e a pega dos
escudos estão resolvidos; a leitura de material ainda não.
