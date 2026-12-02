# Soldados de Tribola v2 — alvo corrigido para a Godot e validação visual

**Data:** 2026-12-01
**Branch:** `art/tribola-soldiers-v2` (checkpoint anterior: `844f526`; este trabalho não faz merge)
**Alvo:** o corpo, o esqueleto e as animações que o experimento `experiment/godot-tribola` usa de
facto (`c89964a`, checkpoint T2V), montados por `scripts/troops.gd`.

## 1. O que foi medido no projeto de Tribola

A branch `experiment/godot-tribola` foi obtida com `git fetch` e extraída para fora do worktree, sem
nunca ser alterada (`git archive`).

| Recurso | O que é |
|---|---|
| `assets/chars/body.glb` | Quaternius Universal Base Characters, 65 ossos, T-pose, 1 unidade = 1 m |
| `assets/chars/anim_ual1.glb`, `anim_ual2.glb` | UAL 1 e 2; `Idle_Shield_Loop` está no ual2 |
| `assets/troops/troops.bin` + `.json` | 18 variantes exportadas de `src/tactical/proto/troops.js`, na mesma pele de 65 ossos |
| `assets/kit/` | kit modular v1, 7 GLB + LOD1 dos escudos e do elmo, `kit_manifest.json`, `INTEGRATION.md` |
| `scripts/troops.gd` | monta as peças com `BoneAttachment3D`; escudos em `hand_l` com `SHIELD_OFFSET` e um `shield_xform` derivado da pose `Idle_Shield` frame 1; elmo em `Head` com `HELMET_XFORM` |

Medições novas (`art/blender/soldiers/src/soldiers_probe.py`):

- cabeça de `body.glb`: **0,181 m de largura × 0,221 m de profundidade**, coroa a 1,810 m;
- cabeça de `troops.bin` (vértices com peso > 0,6 no osso `Head`): **0,179 × 0,227 m**, queixo a
  1,550 m, coroa a 1,812 m — é a mesma cabeça, com o queixo e o pescoço incluídos;
- punho esquerdo na pose `Idle_Shield` frame 1: (0,005; 0,877; −0,086).

Conclusão: o V2 do checkpoint `844f526` já estava construído sobre a mesma pele (a de
`assets/chars/body.bin`), por isso não foi reconstruído: foi **re-exportado para o espaço do osso** e
corrigido onde estava errado.

## 2. O que mudou

1. **Montagem**: cada peça é agora um GLB com a geometria já no espaço do osso que a segura
   (`inv(bind[osso])` aplicado aos vértices, determinante negativo corrigido invertendo as faces).
   O runtime monta com `Transform3D.IDENTITY`; `SHIELD_OFFSET` e `HELMET_XFORM` deixam de existir.
2. **Elmo**: a cúpula era construída sobre um raio único de 0,111 m — 2 cm larga de mais em cada
   lado, 1 cm funda de mais. Passa a ser uma elipse de 0,181 × 0,221 m com 10 mm de folga, aro em
   cima da testa e guarda de nuca atrás. Corrigidos também o barrete lusitano (mesma elipse) e as
   plumas, que estavam com 30 cm.
3. **Escudos**: a tábua estava 7,5 cm (caetra) e 10 cm (scutum) à frente do punho, com a barra da
   pega suspensa no ar. Passam a ficar a 10 mm do punho, com a barra a ligar o punho à madeira. No
   scutum a face pintada é a de fora; a spina, os rebites e a pega estão na face interior.
4. **Discos**: `ellipse_disc` gerava um quadriculado (um quadrado com cantos a mais, vértices fora
   da elipse) — os escudos saíam quadrados com o contorno em escada. Passa a malha polar com o
   contorno exatamente elíptico e a orientação das faces corrigida (antes as faces pintadas eram
   eliminadas pelo *backface culling*).
5. **Armas**: ficam no punho com a lâmina ao longo de +Z do osso `hand_r`, como no kit v1 (antes a
   geometria tinha ficado 1,4 m fora da mão).
6. **Peças novas** já no v1 lidas do corpo: barrete (lusitano), cinto e fivela, puttees, cingulum
   com avental e bainha, ócrea.
7. **Ficheiros**: um atlas partilhado, três texturas (cor, normal, ORM) em JPG e PNG. O
   `soldiers_gltf_external.py` reescreve os GLB para referenciarem `textures/*.jpg` em vez de
   embutirem o JPEG (o importador do Godot 4.7 não liga um JPEG embutido ao material) e deixa o
   binário só com a malha: 11 peças em 1,1 MB.

Orçamento: lusitano **5 422 triângulos / 6 peças**, legionário **11 068 / 5 peças** (o scutum sozinho
leva 8 638 por causa do novo contorno a 44 × 56). O alvo do plano era ≤ 8 500 por soldado: o
legionário está acima e o contorno do escudo é o primeiro sítio a cortar.

## 3. Validação visual

Godot 4.7.2 portátil, Xvfb 21 e llvmpipe (Mesa 26.3.1, OpenGL 4.6), 1280 × 800, sem GPU. O demo
`art/soldiers-v2/` usa **os recursos do experimento** (corpo, animações, `troops.bin`, kit v1) e a
montagem de `troops.gd`, com uma bandeira: `Troops.new(false)` veste o v1, `Troops.new(true)` o v2.

36 capturas em `art/soldiers-v2/docs/captures/`: para cada soldado (`guerreiro`, `legionario`) e cada
versão (`v1`, `v2`), as vistas `front`, `profile`, `back`, `march`, `run`, `attack`, `defence`,
`tactical` e `thirdperson`, com a mesma câmara, luz, pose e distância dentro de cada par.

## 4. O que as capturas mostram, sem filtro

Resolvido: a montagem (nada flutua), o encaixe do elmo (nenhuma cale a atravessar a cabeça), a pega
dos escudos (a barra vai do punho à tábua), a face pintada do scutum virada para fora, os discos
elípticos.

Ainda não está no nível pedido:

- a pintura do scutum v2 lê-se pálida e vaga ao lado do vermelho e dos aros do v1;
- a caetra v2 fica alta, à altura do peito, e tapa a leitura do tronco;
- as lâminas de falcata e gládio saem estreitas e escuras — parecem espigões, não armas;
- o barrete lusitano continua com a fita sobre a sobrancelha e as três cristas com ar de cenoura;
- a paleta do atlas está dessaturada de mais; o vermelho de garança do plano não chega ao ecrã.

Não há LOD1 v2, não há benchmark de 46 soldados nesta entrega, e as imagens são de llvmpipe, não de
uma GPU real.

## 5. Portão

Isto para no portão de aprovação visual. Vélite, centurião e Viriato não foram começados; não houve
merge; `experiment/godot-tribola` não foi tocado.
