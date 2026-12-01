# Etapa 0 — guerreiro lusitano e legionário romano (V2)

Branch `art/tribola-soldiers-v2`. Sem merge. O vélite e o centurião aguardam aprovação visual.

## O que foi produzido

Dois conjuntos de equipamento autorais, modelados no Blender 5.3 e montados no esqueleto Quaternius de 65 ossos que o
jogo já usa; o corpo, as 20 animações e as camadas `lo`/`up`/`sh` ficam intactas, porque as peças são rígidas e
penduradas por osso (`Head`, `hand_l`, `hand_r`, `spine_01`, `calf_l`/`calf_r`).

| Soldado | Peças | Triângulos | Montagens |
|---|---|---|---|
| Guerreiro lusitano | barrete de tendão com três cristas, caetra (Ø 0,58 m) com umbo de ferro e oito cravos, falcata, cinto de couro com fivela de bronze, perneiras de pano | 3 230 | `Head`, `hand_l`, `hand_r`, `spine_01`, `calf_l`, `calf_r` |
| Legionário romano | montefortino (aba, guarda-nuca, três plumas), scutum curvo oval (1,18 × 0,66 m) com spina e umbo, gladius hispaniensis, cingulum com avental e bainha, ócrea | 4 036 | `Head`, `hand_l`, `hand_r`, `spine_01`, `calf_l` |

Materiais: **um** material para os dois soldados, três texturas partilhadas (`soldado_atlas_color/normal/orm`), todas
geradas em numpy no próprio construtor, sem scans nem texturas de terceiros. Paleta das duas facções:

- lusitanos: couro e tendão crus, lã por tingir, linho, madeira de freixo, ferro forjado; vermelho de garança baço nas
  cristas e pintura da caetra;
- romanos: bronze envelhecido (pátina verde nas reentrâncias), ferro escuro, madeira pintada e vermelho pouco saturado no
  scutum, com emblema em latão.

Sem materiais brilhantes por omissão: o metal vive na textura ORM (G = rugosidade, B = metalidade) e o bronze só reflecte
onde a pátina não o cobre.

## Como se reproduz

Ambiente isolado do repositório (o mesmo procedimento do kit logístico anterior): Python 3.13 portátil num diretório
temporário e `pip install bpy==5.3.0`. Nada disto entra no repositório.

```sh
# constrói o .blend, as três texturas e os dois GLB
python art/blender/soldiers/src/soldiers_build.py -- \
    assets/chars/body.bin assets/chars/anim_ual1.bin assets/chars/anim_ual2.bin \
    art/blender/soldados.blend art/blender/texturas /tmp/soldado-kit
# empacota para o jogo e verifica o contrato do kit
cp /tmp/soldado-kit/soldado_lusitano.glb   assets/chars/soldado_lusitano.bin
cp /tmp/soldado-kit/soldado_legionario.glb assets/chars/soldado_legionario.bin
node tools/pack-chars.mjs
node tools/check-soldier-kit.mjs
```

Duas corridas dão o mesmo número de triângulos e o mesmo número de peças; os bytes do GLB podem variar no exportador,
como nos outros modelos do projeto.

Capturas de estudo (Cycles CPU, câmara e luz fixas por vista — a mesma câmara, luz, pose e distância para as sete
vistas; `SHOT_ONLY=front,profile` limita a corrida):

```sh
python art/blender/soldiers/src/soldiers_shots.py -- \
    assets/chars/body.bin assets/chars/anim_ual1.bin assets/chars/anim_ual2.bin \
    assets/chars/soldado_lusitano.bin assets/chars/soldado_legionario.bin assets/chars /tmp/capturas
```

## Integração no jogo

- `src/kit.js`: `kitFor(chars, kind)` escolhe o kit do tipo de soldado (o vélite fica no kit processual até à etapa
  seguinte; o centurião veste o do legionário) e `wearKit(rig, kit, { unarmed })` pendura cada peça no seu osso e
  acrescenta-a à lista de sombras.
- `src/game.js`: `loadChars` carrega `assets/chars/soldado_{lusitano,legionario}.glb.js` (opcional; sem eles o jogo cai
  no kit processual, como antes); `rigSoldier` deixa de construir o casco/arma/escudo/cinto/ócrea processuais quando há
  kit autoral. `?kit=0` volta ao kit anterior — é o interruptor das comparações.
- `soldados-v2.html`: demonstração isolada (`?view=front|profile|back|march|combat|attack|far&side=both`), com a mesma
  luz do jogo.
- `window.__game.setKit(false)` e `get charsForTest()` existem para as verificações e para o benchmark.

## Validações

| Verificação | Resultado |
|---|---|
| `node --test tests/rig.test.mjs tests/materials.test.mjs tests/props.test.mjs` | 32/32 |
| `node tools/smoke.mjs` (jogo completo, jsdom) | 429 verificações, sem erros |
| `node tools/check-soldier-kit.mjs` | 19 verificações: 65 ossos, montagens válidas, um material, três texturas, orçamento de triângulos |
| Atlas | não preto; cor média (0,70, 0,59, 0,52); normais (0,50, 0,50, 0,97); ORM rugosidade 0,85 / metalidade 0,10 |

### O que não ficou feito nesta máquina

- **Capturas no browser e benchmark com GPU real**: o Chrome descarregado para o ambiente isolado não arranca neste
  runner (faltam bibliotecas de sistema: `libglib-2.0`, `libnss3`, … e não há root para as instalar). O benchmark de 46
  soldados foi por isso medido em Node/jsdom — **CPU e software apenas**, sem draw calls e sem GPU — e não substitui uma
  medição real.
- **Render offline comparativo**: `soldiers_shots.py` compõe luz, câmara e vistas, mas a conversão de pele
  (linear blend skinning) entre o espaço glTF e o Blender ainda está errada: o corpo sai fora de escala nas capturas.
  Falta corrigir a leitura da matriz inversa de bind por osso antes de emitir as imagens finais.

## Ficheiros

- `art/blender/soldiers/src/{soldiers_build,soldier_atlas,meshkit,gltfmath,soldiers_shots}.py` — fontes
- `art/blender/soldados.blend`, `art/blender/texturas/soldado_atlas_{color,normal,orm}.jpg` — fontes editáveis (LFS)
- `assets/chars/soldado_{lusitano,legionario}.bin(.glb.js)` — modelos que o jogo carrega
- `src/kit.js`, alterações em `src/game.js`
- `tools/check-soldier-kit.mjs`, `tools/soldier-bench.mjs`, `tools/shot-soldiers.mjs`
- `soldados-v2.html`
