# Biblioteca de ambiente de Tribola — V1: granito

Cenário natural de um jogo histórico na Lusitânia de 147 a.C. Esta V1 trata **apenas de rochas e formações
graníticas**; a vegetação fica para depois da aprovação visual, para não gastar trabalho numa direção que ainda
pode mudar.

## 1. O que já existia (análise)

| Peça | Como está hoje | Onde |
|---|---|---|
| Terreno | plano 420 m, splat de 5 camadas (erva, seco, rocha, estrada, acampamento), UVs em espaço de mundo | `src/game.js`, `terrainMaterial` em `src/materials.js` |
| Rochas | **uma** `IcosahedronGeometry(1, 0)` (20 triângulos) instanciada ~700 vezes, escala 0,6–2,8 m, achatada e enterrada 25 % | `src/game.js`, no bloco das pedras |
| Árvores | tronco + copa de cartões cruzados; ramos só a menos de 48 m (`BOUGHS`) | `src/game.js`, `canopyGeo` |
| Sub-bosque | cartões cruzados de fetos, musgo, giesta e relva | `src/game.js`, `loadFoliage` |
| Castro e acampamento | geometria própria, texturas de pedra e madeira | `src/game.js` |
| Luz e ar | `FogExp2` 0xb7c2bf com densidade 0,017; sol 0xffdcae; hemisfério 0xc9dcff/0x5a4630; câmara 72° | `src/game.js` |

O que faltava para o ambiente ler como granito da Beira: **silhueta**. Havia uma esfera de 20 triângulos com a
fotografia de pedra em cima, sempre igual, sem LOD e sem escala de detalhe. A V1 substitui essa ideia por uma
biblioteca modular com 13 peças e dois LODs.

## 2. Direção de arte

Inspirada nas paisagens montanhosas do **Gerês, Alvão e Serra da Estrela**, sem fixar Tribola num sítio histórico:

- **Formas**: blocos arredondados que a meteorização soltou (corestones), blocos angulares partidos pelas
  diáclases, lajes baixas, tórulos empilhados, campos de blocos e cristas de lajes inclinadas.
- **Superfície**: faces planas com arestas gastas, uma diáclase com degrau (sombra própria), grão e normal map de
  granito com feldspato pálido e líquenes.
- **Cor**: cinza-granito, não bege. O tom deriva da fotografia de pedra que o projeto já usa
  (`assets/textures/terrain_rock`, Poly Haven, CC0), multiplicada por um cinzento e dessaturada.
- **Escala**: metros reais, 0,10 m a 3,40 m. O jogo escala cada peça ao plantá-la.
- **Estilo**: semirrealista e de baixo polígono, coerente com os soldados (formas legíveis, textura a fazer o
  detalhe fino, sem ruído geométrico gratuito).

## 3. A biblioteca

Todas as peças partilham **um material** («granito») com três texturas (cor 1024², normal 512², rugosidade 512²).
Cada peça é um par **LOD0/LOD1**; o LOD1 sai da mesma malha por decimação e volta a ser ajustado ao mesmo
contorno, por isso não há popping de silhueta.

| id | tipo | tamanho (m) | LOD0 | LOD1 |
|---|---|---|---:|---:|
| `rocha_01` | corestone arredondado | 1,15 × 1,00 × 0,85 | 400 | 140 |
| `rocha_02` | bloco angular | 1,45 × 1,15 × 1,05 | 420 | 140 |
| `rocha_03` | laje baixa | 1,90 × 1,30 × 0,55 | 340 | 110 |
| `rocha_04` | dois blocos juntos | 2,20 × 1,30 × 1,35 | 620 | 200 |
| `rocha_05` | bloco tombado (cunha) | 1,50 × 1,10 × 0,95 | 400 | 130 |
| `rocha_06` | cascalho grande (5 pedras) | 1,60 × 1,20 × 0,45 | 560 | 180 |
| `formacao_tor` | tórulo: base, bloco médio deslocado e coroa | 3,40 × 2,60 × 3,40 | 1400 | 460 |
| `formacao_blocos` | campo de blocos (6) | 5,20 × 3,00 × 1,50 | 1800 | 600 |
| `formacao_crista` | crista de lajes inclinadas | 4,60 × 2,20 × 2,20 | 1300 | 420 |
| `detalhe_pedra_01` | pedra pequena | 0,30 × 0,26 × 0,22 | 140 | 60 |
| `detalhe_pedra_02` | pedra chata | 0,42 × 0,34 × 0,16 | 160 | 70 |
| `detalhe_cascalho` | empedrado fino (7) | 0,75 × 0,60 × 0,10 | 300 | 120 |
| `detalhe_laje` | duas lajes | 0,85 × 0,65 × 0,14 | 220 | 90 |

Total: **8 060** triângulos em LOD0 e **2 720** em LOD1 para a biblioteca inteira, com **680 KB** de GLB
(uma cópia de cada textura). Pivot no centro da base (y = 0), +Y para cima, sem rotação nem escala no nó.

Convenções e orçamentos estão em [`assets/environment/budgets.json`](../../assets/environment/budgets.json) e são
verificados por [`tools/environment/check-rocks.mjs`](../../tools/environment/check-rocks.mjs).

### Nota sobre a compressão

O GLB **não** leva `EXT_meshopt_compression` nem `KHR_mesh_quantization`: o importador glTF do Godot 4.7 não os
suporta sem um plugin. `tools/export-map-assets.mjs` ganhou `--no-compress` por isso; o resto do pipeline (dedup,
weld, JPEG e `.glb.js`) é o mesmo das peças do mapa. Quando o jogo integrar a biblioteca, qualquer um dos dois
motores lê o ficheiro tal como está.

Verificado a 3 de dezembro de 2026 com as dependências instaladas (`npm ci`): o caminho por omissão corre
**exatamente** a mesma lista de transformações de antes desta entrega (`git show 0ebec82 -- tools/export-map-assets.mjs`
só acrescenta o salto condicional), duas corridas sobre a mesma entrada dão bytes idênticos, e o GLB da biblioteca
não tem `EXT_meshopt_compression` nem `KHR_mesh_quantization` (foi produzido com `--no-compress`). Numa entrada que
já venha comprimida a opção não remove as extensões que lá estão — só não acrescenta compressão nova.

## 4. Ficheiros

```
art/environment/
  rocks.blend                 fonte Blender 5.3 (LFS) — coleção «export», 26 objetos «mapa_…»
  src/rocks_build.py          gerador da biblioteca (geometria, UVs, material, LODs)
  src/render_rocks.py         capturas de aprovação em Cycles (CPU)
  texturas/granito_cor.jpg    cor do granito (derivada de terrain_rock/color.jpg, CC0)
  renders/                    capturas de aprovação (rochas, detalhes, formações, LOD0/LOD1)
  demo/                       projeto Godot isolado
assets/environment/
  models/granito.glb(+.js)    o modelo que o jogo/demo carregam
  budgets.json                orçamentos e convenções
tools/environment/
  check-rocks.mjs             verificação dos orçamentos
```

## 5. Reproduzir

```sh
# 1. constrói art/environment/rocks.blend e art/environment/texturas/granito_cor.jpg
blender -b --factory-startup -P art/environment/src/rocks_build.py -- art/environment/rocks.blend
#    (ou, com o módulo bpy:  python art/environment/src/rocks_build.py art/environment/rocks.blend)

# 2. exporta a coleção «export» para GLB
blender -b art/environment/rocks.blend -P tools/blender/export_kit.py -- /tmp/granito.glb

# 3. pós-processa para o GLB do jogo (+ .glb.js) e verifica
node tools/export-map-assets.mjs /tmp/granito.glb assets/environment/models/granito.glb --max-tex 1024 --no-compress
node tools/environment/check-rocks.mjs

# 4. capturas de aprovação (Cycles na CPU; ~15 s cada)
blender -b art/environment/rocks.blend -P art/environment/src/render_rocks.py -- art/environment/renders
```

Duas corridas seguidas com a mesma versão do Blender dão a mesma geometria (semente fixa e ruído de Perlin);
os bytes do GLB podem variar com o exportador.

## 6. Demonstração em Godot

[`demo/`](demo/) é um projeto Godot 4.7 isolado (não faz parte do jogo e não toca em `src/`). Lê o GLB e as
texturas do repositório em tempo de execução — não duplica assets — e monta a cena com a luz e o ar de Tribola:
sol 0xffdcae vindo da mesma direção, nevoeiro 0xb7c2bf com densidade 0,017, relva com o tom do terreno, olho a
1,70 m e 72° de campo de visão.

Abrir a pasta `art/environment/demo` no Godot 4.7 e correr (F5). Teclas: **A/D** orbitam, **W/S** aproximam,
**L** alterna LOD0/LOD1, **1/2/3** enquadram rochas, formações e detalhe, **F12** guarda uma captura.

O demo põe as 6 rochas lado a lado, as 3 formações atrás e 34 pedras pequenas espalhadas — a mesma ideia com que o
jogo quebra a repetição do terreno.

A raiz dos assets é escolhida no arranque: se `res://../../..` tiver `assets/`, o demo lê do repositório; se não
(build exportado), lê de `res://assets` dentro do `.pck`. É a única diferença entre correr o demo do repositório e
correr um build autónomo.

Build para Windows: `art/environment/demo/build/granito_demo.exe` + `granito_demo.pck` (109 MB + 3,8 MB),
exportado com o Godot 4.7.2 (`Windows Desktop`, x86_64) e com o GLB, os orçamentos e a textura de relva copiados
para `res://assets`. A pasta `build/` e os `*.exe` estão no `.gitignore`, por isso o build não entra no repositório.
Não foi possível correr o build aqui (binário Windows numa máquina Linux, sem GPU): o que está verificado é que a
**disposição empacotada** carrega os assets (`--headless` imprime 43 instâncias, 8 060 / 2 720 triângulos). A janela
do build continua por ver num Windows antes de se dar por boa.

## 7. Limites desta entrega

- As capturas de `renders/` são do **Blender** (Cycles), não do Godot. O demo foi corrido aqui em `--headless`
  (carrega o GLB, 43 instâncias, 8 060 triângulos em LOD0 / 2 720 em LOD1, sem erros), mas **não foi possível
  renderizá-lo nesta máquina** (sem GPU nem servidor gráfico). A iluminação do demo foi escrita para imitar a do
  jogo e precisa de ser vista no Godot antes de se dar por boa.
- **Nada disto está ligado a Tribola**: `src/` não foi tocado. A integração (instanciar por células, escolher LOD
  por distância com 3–4 m de histerese, colisão) fica para um passo seguinte, depois da aprovação.
- `formacao_*` são a primeira leitura das formações grandes; se a direção estiver certa, ganham uma passagem extra
  de detalhe (diáclases mais marcadas, líquenes por vértice).

## 8. Vegetação — fase 2 (à espera de aprovação)

Plano já definido, para arrancar assim que as rochas estiverem aprovadas:

- **3 carvalhos** (Quercus pyrenaica/roble e carvalho-negral): tronco curto e forquilhado, copa larga e densa;
  LOD0 com copa de cartões + ramos, LOD1 só cartões e tronco simplificado; casca `bark_oak` partilhada.
- **4 arbustos**: giesta amarela, carqueja, urze e um arbusto de folha larga; cartões cruzados, um material de
  folhagem por espécie, LOD1 com metade dos cartões.
- **3 tufos de erva**: alto e seco, baixo e verde, e um tufo de beira de água; planos cruzados com alpha, sem
  sombra projetada abaixo de 8 m.
- **Elementos pequenos**: fetos, musgo, líquenes em pedra, paus e raízes — os mesmos cartões que o jogo já usa,
  agora em GLB com LOD.
- Materiais partilhados com o que já existe (`oak_leaves`, `shrub_leaves`, `fern_leaves`, `grass_tuft`,
  `moss_clump`, `bark_oak`), para não somar texturas novas.

## 10. Impacto no vale

`node tools/environment/estimate-impact.mjs` lê os triângulos reais do GLB e aplica-os às **700** colocações de hoje
(`src/game.js`: 700 × `IcosahedronGeometry(1, 0)` = 20 triângulos num só `InstancedMesh`, 1 draw call, sem LOD):

| cenário | triângulos visíveis | draw calls |
|---|---:|---|
| hoje (700 × 20 tri) | 14 000 | 1 |
| 6 rochas, 100 % LOD0 (pior caso) | 319 667 (22,8×) | 12 |
| 6 rochas, 30 % LOD0 / 70 % LOD1 | 169 400 (12,1×) | 12 |
| 6 rochas, 100 % LOD1 (melhor caso) | 105 000 (7,5×) | 12 |

- As 6 `rocha_*` têm em média **457** triângulos em LOD0 e **150** em LOD1 (média simples; a `rocha_04` tem 620).
- **12 draw calls** = um `InstancedMesh` por peça e por LOD. Para instanciar com LOD por instância é preciso LOD
  **por célula**, e aí o número multiplica-se pelas células visíveis: o vale de 420 m em células de 32 m dá até
  14 × 14, na prática 40–80 draw calls com o nevoeiro a cortar a ~120 m.
- Detalhe miúdo: `detalhe_*` custa ~205 triângulos em LOD0, por isso 400 peças são mais 82 000 triângulos. O
  detalhe tem de ser cortado por distância (~25 m), não usado como enchimento cego.
- Formações (`formacao_*`, 1 300–1 800 triângulos): 12–30 no vale inteiro, só em cristas e ombros.
- Colisão: hoje são 700 círculos (`addCol(x, z, .85 s, .55 s)`); a biblioteca pede uma forma por peça partilhada
  pelas instâncias — o mesmo número de formas, com contorno melhor. Não foi medida neste passo.

Conclusão: a troca custa ~7,5–22,8× triângulos e 12–80 draw calls em vez de 1, o que serve 700 peças num vale com
nevoeiro **desde que** o LOD seja por célula com histerese e o detalhe seja cortado cedo. Sem LOD por célula passa
a ser 12 draw calls fixos, mas as pedras distantes continuam a pagar LOD0 (319 667 triângulos, 22,8×).

## 11. Como distribuir as rochas

Regras para a integração (e para quem espalhar as peças à mão no vale), contra a repetição e as interseções:

1. **Dois padrões ao mesmo tempo**: campos de 3–9 peças num raio de 6–12 m, e peças soltas entre os campos. A
   densidade dos campos vem do mesmo ruído que hoje escolhe as pedras (`vnoise(x * .04, z * .04) > .3`), para o vale
   continuar a ter sítios limpos.
2. **Espaçamento mínimo** entre peças grandes: a distância ao centro ≥ 0,55 × (pegada A + pegada B) (pegadas em
   `assets/environment/budgets.json`). Abaixo disso as peças interpenetram-se e lê-se uma massa disforme. Para o
   detalhe miúdo basta 0,25 ×.
3. **Enterrar 20–35 %** da altura (`y - s * .25`, como hoje) e inclinar no máximo ±0,3 rad em X/Z. Mais do que isso
   deixa uma face a flutuar ou a peça a boiar no ar.
4. **Terreno**: assentar na altura mínima dos quatro cantos da pegada e nunca numa inclinação acima de ~35°; fora de
   estradas (|x − roadX(z)| < 8 m), do acampamento e do esconderijo (raios que o jogo já usa).
5. **Rotação**: Y aleatório (semente fixa), e nunca a mesma peça com a mesma escala e a mesma rotação a menos de 8 m.
   Três peças iguais num raio de 5 m é repetição visível.
6. **Formações** só em cristas e ombros, alinhadas com o declive (o tórulo no ombro, o campo de blocos na base, a
   crista na linha de cume): uma por 40–60 m de crista, nunca duas iguais seguidas.
7. **LOD por célula**: uma célula de 32 m mostra LOD0 até ~35 m e LOD1 daí para fora, com 4 m de histerese para não
   piscar ao andar. O detalhe miúdo desaparece a ~25 m, as formações só passam a LOD1 a ~60 m.
8. **Escala**: variar ±20 % (o demo usa 0,85–1,6 no detalhe) e nunca usar a mesma combinação peça + escala duas
   vezes no enquadramento inicial da câmara.

## 12. Licenças

Tudo CC0 e registado em [`art/LICENSES.md`](../LICENSES.md): geometria e material originais do projeto,
cor do granito derivada de `assets/textures/terrain_rock/color.jpg` (Poly Haven, CC0), normal e rugosidade
também de Poly Haven.
