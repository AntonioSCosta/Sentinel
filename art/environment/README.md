# Biblioteca de ambiente de Tribola — V2: granito e vegetação

Cenário natural de um jogo histórico na Lusitânia de 147 a.C. A V1 entregou **granito** (rochas e formações) e
ficou aprovada tecnicamente; a aprovação artística definitiva continua dependente de se ver em Godot. Esta V2
acrescenta a **vegetação** (carvalhos, matos, erva, fetos e sub-bosque), dá um **LOD2** económico às rochas e
monta uma **paisagem de 100 × 100 m** com caminho, clareiras e zonas de ocultação.

**Nada disto está ligado a Tribola**: `src/` não foi tocado, não houve merge e não se gastaram créditos Meshy.

## 1. O que já existia (análise)

| Peça | Como estava antes | Onde |
|---|---|---|
| Terreno | plano 420 m, splat de 5 camadas (erva, seco, rocha, estrada, acampamento), UVs em espaço de mundo | `src/game.js`, `terrainMaterial` em `src/materials.js` |
| Rochas | **uma** `IcosahedronGeometry(1, 0)` (20 triângulos) instanciada ~700 vezes, escala 0,6–2,8 m | `src/game.js`, no bloco das pedras |
| Árvores | tronco + copa de cartões cruzados; ramos só a menos de 48 m (`BOUGHS`) | `src/game.js`, `canopyGeo` |
| Sub-bosque | cartões cruzados de fetos, musgo, giesta e relva | `src/game.js`, `loadFoliage` |
| Castro e acampamento | geometria própria, texturas de pedra e madeira | `src/game.js` |
| Luz e ar | `FogExp2` 0xb7c2bf, densidade 0,017; sol 0xffdcae; hemisfério 0xc9dcff/0x5a4630; câmara 72° | `src/game.js` |

O que faltava era **silhueta**: uma esfera de 20 triângulos com a fotografia de pedra em cima, sempre igual, e uma
copa de dois cartões cruzados, lida como uma cruz verde. As duas bibliotecas substituem essas ideias por peças
modulares com dois ou três LODs.

## 2. Direção de arte

Inspirada nas paisagens montanhosas do **Gerês, Alvão e Serra da Estrela**, sem fixar Tribola num sítio histórico:

- **Granito**: blocos arredondados que a meteorização soltou (corestones), blocos angulares partidos pelas
  diáclases, lajes baixas, tórulos empilhados, campos de blocos e cristas de lajes inclinadas.
- **Carvalhos**: o carvalho-negral e o roble (Quercus pyrenaica): tronco curto e forquilhado, ramos tortos e copa
  larga e densa, mais larga do que alta nos exemplares velhos.
- **Mato**: giesta amarela, carqueja, urze e um arbusto de folha larga. **Erva**: tufo alto e seco, baixo e verde e
  um de beira de água. **Sub-bosque**: fetos, musgo e raízes/paus.
- **Superfície**: faces planas com arestas gastas, grão e normal map de granito; folha com alpha cutout, sem
  cartões cruzados evidentes; cor de casca e folha vinda das texturas que o projeto já usa.
- **Escala**: metros reais, 0,10 m a 11 m. O jogo escala cada peça ao plantá-la.
- **Estilo**: semirrealista e de poucos polígonos, coerente com as rochas e os novos soldados (formas legíveis,
  textura a fazer o detalhe fino, sem ruído geométrico gratuito).

## 3. As bibliotecas

### 3.1 Granito (V1, agora com LOD2)

Todas as peças partilham **um material** («granito») com três texturas (cor, normal e rugosidade).
Cada peça tem **três LODs**; o LOD1 e o LOD2 saem da mesma malha por decimação e voltam a ser ajustados ao
mesmo tamanho, por isso o contorno não muda. O **LOD2** (44–180 triângulos) é o das pedras distantes, para a vista
tática e para além do nevoeiro.

| id | tipo | tamanho (m) | LOD0 | LOD1 | LOD2 |
|---|---|---|---:|---:|---:|
| `rocha_01` | corestone arredondado | 1,15 × 1,00 × 0,85 | 400 | 140 | 52 |
| `rocha_02` | bloco angular | 1,45 × 1,15 × 1,05 | 420 | 140 | 52 |
| `rocha_03` | laje baixa | 1,90 × 1,30 × 0,55 | 340 | 110 | 44 |
| `rocha_04` | dois blocos juntos | 2,20 × 1,30 × 1,35 | 620 | 200 | 64 |
| `rocha_05` | bloco tombado (cunha) | 1,50 × 1,10 × 0,95 | 400 | 130 | 50 |
| `rocha_06` | cascalho grande (5 pedras) | 1,60 × 1,20 × 0,45 | 560 | 180 | 60 |
| `formacao_tor` | tórulo: base, bloco médio e coroa | 3,40 × 2,60 × 3,40 | 1 400 | 460 | 120 |
| `formacao_blocos` | campo de blocos (6) | 5,20 × 3,00 × 1,50 | 1 800 | 600 | 180 |
| `formacao_crista` | crista de lajes inclinadas | 4,60 × 2,20 × 2,20 | 1 300 | 420 | 120 |
| `detalhe_pedra_01` | pedra pequena | 0,30 × 0,26 × 0,22 | 140 | 60 | 32 |
| `detalhe_pedra_02` | pedra chata | 0,42 × 0,34 × 0,16 | 160 | 70 | 34 |
| `detalhe_cascalho` | empedrado fino (7) | 0,75 × 0,60 × 0,10 | 300 | 120 | 40 |
| `detalhe_laje` | duas lajes | 0,85 × 0,65 × 0,14 | 220 | 90 | 38 |

Total **8 060 / 2 720 / 886** triângulos e **735 KB** de GLB (texturas 1024², 512² e 512²). Pivot no centro da
base (y = 0), +Y para cima, sem rotação nem escala no nó.

### 3.2 Vegetação (V2)

Onze materiais partilhados: «casca» (bark_oak) e um de folhagem por espécie (oak_leaves, e as cores derivadas de
shrub_leaves, grass_tuft, fern_leaves e moss_clump). A folhagem é **MASK a 0,5 e dos dois lados**: a silhueta vem
do alpha da folha. A casca repete a cada 1,15 m; a folha é um cartão de 0,9–2,0 m.

| id | tipo | tamanho (m) | LOD0 | LOD1 | materiais |
|---|---|---|---:|---:|---|
| `carvalho_01` | carvalho jovem, estreito | 2,60 × 2,40 × 5,60 | 1 174 | 230 | casca + folhagem_carvalho |
| `carvalho_02` | carvalho adulto, largo | 9,40 × 8,60 × 9,80 | 1 654 | 366 | casca + folhagem_carvalho |
| `carvalho_03` | carvalho velho, forquilhado | 11,00 × 9,80 × 9,60 | 1 606 | 322 | casca + folhagem_carvalho |
| `mato_giesta` | giesta amarela | 1,50 × 1,40 × 1,70 | 320 | 96 | casca + folhagem_giesta |
| `mato_carqueja` | carqueja | 1,30 × 1,20 × 1,10 | 264 | 92 | casca + folhagem_carqueja |
| `mato_urze` | urze, baixa e densa | 1,60 × 1,50 × 0,80 | 144 | 30 | folhagem_urze |
| `mato_folha_larga` | arbusto de folha larga | 1,80 × 1,70 × 1,50 | 296 | 98 | casca + folhagem_folha_larga |
| `erva_alta` | tufo alto e seco | 0,90 × 0,85 × 0,85 | 78 | 24 | folhagem_erva_alta |
| `erva_baixa` | tufo baixo e verde | 0,70 × 0,65 × 0,35 | 66 | 20 | folhagem_erva_baixa |
| `erva_agua` | tufo de beira de água | 1,10 × 1,00 × 1,20 | 72 | 24 | folhagem_erva_agua |
| `feto_01` | feto | 1,30 × 1,20 × 0,95 | 32 | 8 | folhagem_feto |
| `sub_bosque_01` | monte de musgo | 1,10 × 1,00 × 0,45 | 48 | 8 | folhagem_musgo |
| `sub_bosque_02` | raízes e paus com musgo | 0,90 × 0,80 × 0,55 | 136 | 52 | casca + folhagem_musgo |

Total **5 890 / 1 370** triângulos e **2,1 MB** de GLB (13 texturas, 512²–1024², PNG para a folha, JPEG para a
casca). Sem `EXT_meshopt_compression` nem `KHR_mesh_quantization`, porque o importador glTF do Godot 4.7 não os lê.

## 4. Ficheiros

```
art/environment/
  rocks.blend                  fonte Blender 5.3 (LFS) — 39 objetos «mapa_…» (13 peças × 3 LODs)
  vegetation.blend             fonte Blender 5.3 (LFS) — 26 objetos «mapa_…» (13 peças × 2 LODs)
  src/rocks_build.py           gerador do granito (geometria, UVs, material, LODs)
  src/vegetation_build.py      gerador da vegetação (troncos, copas, matos, erva, fetos, sub-bosque)
  src/render_rocks.py          capturas de aprovação em Cycles (CPU)
  src/render_vegetation.py     capturas da vegetação (luz dos dois lados, como no motor)
  texturas/granito_cor.jpg     cor do granito (derivada de terrain_rock/color.jpg, CC0)
  texturas/folhagem_*.png      cores da vegetação (derivadas de assets/textures/foliage, CC0)
  renders/                     rochas.png, detalhes.png, formacoes.png, lod0-lod1.png (rochas),
                               carvalhos.png, matos_e_erva.png, sub_bosque.png, copa.png,
                               lod-vegetacao.png (vegetação)
  demo/                        projeto Godot isolado (paisagem + biblioteca)
assets/environment/
  models/granito.glb(+.js)     as rochas (13 peças × 3 LODs)
  models/vegetacao.glb(+.js)   a vegetação (13 peças × 2 LODs)
  budgets.json                 orçamentos e convenções do granito
  vegetation.json              orçamentos e convenções da vegetação
tools/environment/
  check-rocks.mjs              verificação do granito
  check-vegetation.mjs         verificação da vegetação
  prepare-foliage.mjs          deriva as cores da folhagem das folhas do projeto
  estimate-impact.mjs          impacto das rochas no vale (700 colocações)
  estimate-vegetation.mjs      impacto da paisagem (1 326 colocações)
```

## 5. Reproduzir

```sh
# 1. deriva as cores da vegetação das folhas que o jogo já usa (512², com alpha)
node tools/environment/prepare-foliage.mjs

# 2. constrói as fontes .blend
blender -b --factory-startup -P art/environment/src/rocks_build.py -- art/environment/rocks.blend
blender -b --factory-startup -P art/environment/src/vegetation_build.py -- art/environment/vegetation.blend
#    (ou, com o módulo bpy: python art/environment/src/vegetation_build.py art/environment/vegetation.blend)

# 3. exporta a coleção «export» de cada .blend para GLB
blender -b art/environment/rocks.blend -P tools/blender/export_kit.py -- /tmp/granito.glb
blender -b art/environment/vegetation.blend -P tools/blender/export_kit.py -- /tmp/vegetacao.glb

# 4. pós-processa para o GLB do jogo (+ .glb.js) e verifica
node tools/export-map-assets.mjs /tmp/granito.glb assets/environment/models/granito.glb --max-tex 1024 --no-compress
node tools/export-map-assets.mjs /tmp/vegetacao.glb assets/environment/models/vegetacao.glb --max-tex 1024 --no-compress --alpha
node tools/environment/check-rocks.mjs
node tools/environment/check-vegetation.mjs

# 5. capturas de aprovação (Cycles na CPU; ~40 s cada)
blender -b art/environment/rocks.blend -P art/environment/src/render_rocks.py -- art/environment/renders
blender -b art/environment/vegetation.blend -P art/environment/src/render_vegetation.py -- \
        art/environment/vegetation.blend art/environment/renders
```

O `--alpha` (novo) é para a vegetação: as texturas com transparência ficam em PNG e os materiais que as usam
passam a `MASK` a 0,5 dos dois lados. **Sem essa opção o caminho é exactamente o de antes**: com as mesmas
entradas, o GLB do granito produzido hoje com `--no-compress` é byte a byte igual ao publicado na V1
(`sha256 a944101b…c8049c`), e as extensões continuam sem meshopt e sem quantização. Numa entrada já comprimida a
opção só não acrescenta compressão nova, como antes.

Duas corridas seguidas com a mesma versão do Blender dão a mesma geometria (semente fixa e ruído de Perlin);
os bytes do GLB podem variar com o exportador.

## 6. Demonstração em Godot

[`demo/`](demo/) é um projeto Godot 4.7 isolado (não faz parte do jogo e não toca em `src/`). Lê os dois GLB e as
texturas do repositório em tempo de execução quando corre do repositório, e as cenas importadas quando corre de um
build. Usa a luz e o ar de Tribola: sol 0xffdcae vindo da mesma direção, nevoeiro 0xb7c2bf com densidade 0,017,
olho a 1,70 m e 72° de campo de visão.

- **`landscape.tscn`** (cena principal): paisagem de **100 × 100 m** com um caminho de terra, carvalhos em bosques,
  mato, erva, formações graníticas nas cristas, **três clareiras** e **três zonas de ocultação** (carvalhos e mato
  fechados, com uma pedra baixa para cobertura e um esconderijo para futuras emboscadas). A câmara começa à altura
  de um soldado e **Tab** passa à vista tática elevada (a ~96 m de distância, a olhar o vale).
- **`biblioteca.tscn`**: a vista de catálogo da V1 — as 6 rochas lado a lado, as 3 formações atrás e os detalhes
  espalhados; **L** alterna LOD0/LOD1/LOD2.
- LOD por distância com **4 m de histerese**: nas rochas LOD0 até ~26 m, LOD1 até ~70 m e LOD2 daí para fora; nos
  carvalhos LOD0 até ~46 m; no mato e no detalhe corta-se cedo (~16–24 m). A erva e os fetos usam
  **MultiMeshInstance3D** por células de 25 m (um `MultiMesh` por célula, tipo e LOD, que troca à distância).

Abrir a pasta `art/environment/demo` no Godot 4.7 e correr (F5). Teclas: **W/A/S/D** andam (na vista tática
orbitam), **rato** olha, **Shift** corre, **Tab** muda de câmara, **L** liga/desliga o LOD, **F12** guarda uma
captura, **Esc** sai. A raiz dos assets é escolhida no arranque: se `res://../../..` tiver `assets/`, o demo lê do
repositório; se não (build exportado), lê as cenas e texturas importadas de dentro do `.pck`.

**Build para Windows:** [`demo/build/tribola_ambiente_windows.zip`](demo/build/tribola_ambiente_windows.zip) (49,6 MB)
com `tribola_ambiente.exe` (109 MB) + `tribola_ambiente.pck` (11,8 MB), exportado com o Godot 4.7.2
(`Windows Desktop`, x86_64) com o preset `demo/preset-windows.cfg` (copiado para `demo/export_presets.cfg`,
que o `.gitignore` não segue):

```sh
cp art/environment/demo/preset-windows.cfg art/environment/demo/export_presets.cfg
# com os GLB, os orçamentos e as texturas do chão copiados para res://assets (build/ fica no .gitignore)
godot --headless --path art/environment/demo --import
godot --headless --path art/environment/demo --export-release "Windows Desktop" build/tribola_ambiente.exe
``` A pasta `build/` e os `*.exe`/`*.pck` estão no
`.gitignore`, por isso o ZIP não entra no repositório.

**Verificado:** o `.pck` exportado foi corrido aqui com o binário Linux do mesmo Godot (`--main-pack`) e o
controlador **montou a paisagem a partir do pack** (421 peças com LOD, 128 com LOD2, 96 células de erva, 3 zonas de
ocultação, 171 ms) e a biblioteca (43 + 43 + 43 instâncias; 8 060 / 2 720 / 886 triângulos). Ou seja, os GLB, as
texturas e os orçamentos vão dentro do pack e são lidos pelo build. O que **não** foi verificado é a janela do `.exe`
em Windows (binário Windows numa máquina Linux, sem GPU): a janela, a luz, a vista tática e o aspeto das peças no
motor continuam por ver antes de se dar por boa a V2.

## 7. Limites desta entrega

- As capturas de `renders/` são do **Blender** (Cycles), não do Godot. Na vegetação a captura liga a luz dos dois
  lados como o motor a faz; o GLB não leva essa corrente de nós, fica o Principled simples com `MASK`.
- A paisagem **não foi renderizada** aqui (sem GPU nem servidor gráfico): o controlador é o único verificado, e o
  aspeto, o popping dos ramos e a navegação à altura de um soldado precisam de ser vistos no Godot.
- **Nada disto está ligado a Tribola**: `src/` não foi tocado. A integração (instanciar por células, escolher LOD por
  distância com 3–4 m de histerese, colisão e MultiMesh por célula para a erva) fica para um passo seguinte.
- A erva em `MultiMeshInstance3D` troca o LOD por **célula de 25 m**, não por tufo: dentro de uma célula todos os
  tufos têm o mesmo LOD. A integração pede células mais pequenas ou LOD por instância.
- As copas continuam massas semirrealistas de cartões: a muito poucos metros veem-se os cartões, e as falhas da copa
  mostram o interior escuro. Não há vento nem animação (fora do âmbito).
- Os carvalhos não têm colisão nem sombra simplificada à distância: `cast_shadow` está ligado nas peças grandes e
  desligado na erva e no detalhe.

## 8. Vegetação — como foi construída

- **Troncos e ramos**: tubos de anéis ao longo de uma polilinha que se curva, com a base a alargar onde encontra o
  chão e a casca a repetir a cada 1,15 m (UV ao longo e à volta). O carvalho adulto tem dois ramos baixos que saem
  do tronco, por isso não é um poste com uma bola em cima.
- **Copas**: 2 a 4 lóbulos que se sobrepõem, cada um um elipsoide achatado pela base, e os cartões distribuídos
  pela casca de cada lóbulo (0,70–1,02 do raio) com normais para fora e alguns para dentro, mais 9 % pendurados na
  base. Uma falha de ruído tira cartões de 16 % das direções, para os ramos e o céu se verem por ali. 140 cartões no
  jovem, 300 no adulto. É a resposta ao plano da V1 («cartões cruzados»): a copa é um **volume**, não dois planos.
- **LOD1**: é construído de novo com menos anéis, menos ramos e 42 % dos cartões (maiores), e as duas versões são
  escaladas para o mesmo tamanho exacto. O contorno não muda (a verificação admite 4 %); não é decimação dos cartões,
  que estragaria as UVs da folha.
- **Proporções**: o `fit` escala os eixos x/y/z para o tamanho pedido. Na primeira corrida as proporções não batiam
  com o tamanho e o tronco saía esticado e fino; as copas passaram a ter quase a largura da altura e o tronco passou a
  0,9–1,1 m de diâmetro no carvalho adulto.
- **Matos**: quatro espécies com a mesma folha mas cor derivada própria (`prepare-foliage.mjs`: giesta amarela,
  carqueja verde-escura, urze verde-acinzentada, folha larga). A giesta, a carqueja e a folha larga têm caules
  finos que nascem dentro da folhagem; a urze não tem caules.
- **Erva e fetos**: a erva não são planos cruzados: são 11–13 folhas em tira, cada uma uma janela da textura do tufo,
  virada para fora. O feto são 8 cartões com a folha inteira, curvados para fora da raiz.
- **Sub-bosque**: musgo são cartões grandes e deitados com cartões pequenos por baixo a fechar as falhas; raízes e
  paus são tubos baixos que se deitam no chão, com musgo por cima.
- **Orçamentos**: os números de `assets/environment/vegetation.json` são os triângulos e as alturas reais medidas no
  GLB; os materiais de cada peça são os declarados (1 ou 2) e o alpha é verificado como `MASK` a 0,5 dos dois lados.

## 9. Impacto

`node tools/environment/estimate-impact.mjs` lê os triângulos reais do granito e aplica-os às **700** colocações do
vale (`src/game.js`: 700 × `IcosahedronGeometry(1, 0)` = 20 triângulos num só `InstancedMesh`):

| cenário | triângulos visíveis | draw calls |
|---|---:|---:|
| hoje (700 × 20 tri) | 14 000 | 1 |
| 6 rochas, 100 % LOD0 (pior caso) | 319 667 (22,8×) | 12 |
| 6 rochas, 30 % LOD0 / 70 % LOD1 | 169 400 (12,1×) | 12 |
| 6 rochas, 100 % LOD1 | 105 000 (7,5×) | 12 |
| rochas distantes em LOD2 (44–64 tri) | ~35 000 | 18 |

O LOD2 corta as pedras distantes para 44–64 triângulos (a `rocha_04` fica em 64), o que resolve o pior caso da
vista tática: sem ele as pedras além dos ~70 m continuavam a pagar LOD1 (105 000 triângulos); com LOD2 pagam 886
triângulos por 13 peças visíveis, ~35 000 nas 700 colocações.

`node tools/environment/estimate-vegetation.mjs` lê a vegetação e as rochas e aplica-as às **1 326** peças que a
paisagem planta (as mesmas contas de `landscape.gd`, semente 147):

| cenário da paisagem | triângulos |
|---|---:|
| todas em LOD0 (pior caso) | 181 868 |
| 30 % LOD0 / 70 % LOD1 | 93 979 |
| todas em LOD1 | 56 312 |

- A erva é o maior custo (~70 000 triângulos em LOD0, 900 tufos) e é o que o nevoeiro corta primeiro: a 45 m já não
  se vê, e a 34 m passa a LOD1.
- Na paisagem há **421 `MeshInstance3D` com LOD por distância** (rochas, carvalhos, matos, fetos, detalhe) e **96
  `MultiMeshInstance3D`** (erva por célula, tipo e LOD). Sem LOD nem distância seriam 421 + 96 desenhos; com a
  histerese e o nevoeiro, só uma parte está visível em cada momento (o controlador conta as peças, não os desenhos).
- Formações (`formacao_*`, 1 300–1 800 triângulos em LOD0, 120–180 em LOD2): 12 na paisagem, só em cristas e ombros.
- Colisão: as 700 pedras do vale são 700 círculos (`addCol(x, z, .85 s, .55 s)`); a biblioteca pede uma forma por peça
  partilhada pelas instâncias. Não foi medida neste passo.

## 10. Como distribuir as peças

Regras para a integração (e para quem espalhar as peças à mão), contra a repetição e as interseções:

1. **Dois padrões ao mesmo tempo**: campos de 3–9 peças num raio de 6–12 m, e peças soltas entre os campos. A
   densidade dos campos vem do mesmo ruído que hoje escolhe as pedras (`vnoise(x * .04, z * .04) > .3`).
2. **Espaçamento mínimo** entre peças grandes: a distância ao centro ≥ 0,55 × (pegada A + pegada B) (`budgets.json`,
   `vegetation.json`). Para o detalhe miúdo basta 0,25 ×. Carvalhos: ≥ 4,2 m entre troncos.
3. **Enterrar 20–35 %** da altura das rochas (`y - s * .25`, como hoje) e inclinar no máximo ±0,3 rad. Os carvalhos
   entram 0,08 m no chão; o mato assenta na altura do terreno.
4. **Terreno**: assentar na altura mínima dos quatro cantos da pegada e nunca numa inclinação acima de ~35°; fora de
   estradas (|x − roadX(z)| < 8 m), do acampamento e do esconderijo. Formações só em cristas e ombros (declive > 0,16
   na paisagem), alinhadas com o declive.
5. **Rotação**: Y aleatório (semente fixa), e nunca a mesma peça com a mesma escala e a mesma rotação a menos de 8 m.
   Três peças iguais num raio de 5 m é repetição visível.
6. **Carvalhos em bosques**, não em fila: 2–4 por grupo num raio de 7 m, grupos separados por 15–25 m; nunca no
   meio das clareiras nem a menos de 6,5 m do caminho. As **zonas de ocultação** são bosques fechados de carvalhos,
   mato e uma pedra baixa, com um raio de ~9 m.
7. **LOD por célula**: uma célula de 32 m mostra LOD0 até ~35 m e LOD1 daí para fora, com 4 m de histerese; o
   detalhe miúdo desaparece a ~25 m; as formações só passam a LOD2 a ~120 m. A erva vive em células de 25 m e é
   cortada a ~45 m (LOD1 a partir de 34 m).
8. **Escala**: variar ±20 % nas rochas e ±30 % no mato e na erva, e nunca usar a mesma combinação peça + escala duas
   vezes no enquadramento inicial da câmara.

## 11. Licenças

Tudo CC0 e registado em [`art/LICENSES.md`](../LICENSES.md): geometria e materiais originais do projeto; cor do
granito derivada de `assets/textures/terrain_rock/color.jpg` (Poly Haven, CC0); casca de `assets/textures/bark_oak`
(Poly Haven, CC0); folhas de `assets/textures/foliage` (Poly Haven, CC0) e as cores da vegetação derivadas delas por
`tools/environment/prepare-foliage.mjs`, sem scans novos.
