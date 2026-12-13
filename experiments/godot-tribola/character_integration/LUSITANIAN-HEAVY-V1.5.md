# Lusitanian Heavy V1.5 — braços e mãos a 90%, corpo mais magro, sem couraça

| | |
|---|---|
| Estado | **à espera de aprovação visual**; não integrado no jogo |
| Pedido | "retira só a peça de armadura circular (ficou muito mal) e diminui o comprimento dos braços para ficarem só 90% do que está agora, assim como as mãos. Torna o soldado menos robusto (menos massa muscular) se conseguires. Faz uns retoques no que aches que falta sem quebrar o que já está conseguido" |
| Base | GLB V1 (`9069f929…`), remodelado por `reshape_v15.py`: mesma malha (topologia), UV, pesos da pele, morphs, materiais, texturas e esqueleto de 28 ossos. Mudam as posições dos vértices e o comprimento dos ossos abaixo do ombro. V1 a V1.4 ficam intactas |
| Créditos Meshy | **0** |
| Validação Godot 4.7.2 | **258/258**, 0 avisos (`validate.gd --helmet`, sem couraça). A V1.4 no mesmo validador continua em 260/260 |
| Paridade three.js–Godot | 2052 poses de osso em 13 clips, ≤ 0,001 mm e ≤ 0,105° |
| Recursos | repositório privado `sentinel-assets`, pasta `lusitanian_heavy_v1_5/`; manifesto público `data/lusitanian-heavy-v1.5-manifest.json` |

## 1. O que mudou

| Pedido | V1.4 | V1.5 |
|---|---|---|
| Retirar a couraça de discos | dois discos de bronze com correias, opcional | retirada do visualizador e dos recursos da V1.5. `build_armor_v14.gd`, `armor_proxy.gd` e `validate.gd --armor` ficam no repositório como registo da V1.4 |
| Braços e mãos a 90% | ombro ao pulso 48,3 cm (esq.) e 48,8 cm (dir.) | 43,5 e 43,9 cm; braço, antebraço e mão a 90% do comprimento e da grossura, à volta da articulação do ombro |
| Menos massa muscular | ver medidas | ver medidas |
| Retoques | — | secção 3 |

Medidas de forma (largura × espessura, cm, nos vértices de cada osso à altura indicada):

| Zona | V1.4 | V1.5 |
|---|---|---|
| Ombro esquerdo (1,40 m) | 20,7 × 27,3 | 20,5 × 24,9 |
| Peito (Spine1, 1,30 m) | 35,1 × 31,7 | 33,5 × 29,2 |
| Cintura (Spine, 1,15 m) | 36,7 × 28,4 | 34,2 × 26,5 |
| Coxa (0,80 m) | 23,0 × 32,9 | 21,4 × 29,2 |
| Perna (0,35 m) | 13,2 × 14,6 | 11,9 × 13,2 |

## 2. Como foi feito

**`reshape_v15.py` (determinista, sem regenerar nada).**
- **Braços:** cada ponto ligado ao braço, antebraço, mão e osso terminal da mão é escalado a 90% à volta da articulação
  do ombro, mistura feita pelos pesos da pele. As translações dos ossos abaixo do ombro (e as chaves de translação dos
  clips da V1, `LH_walk` e `LH_run`) são multiplicadas por 0,9. As matrizes de ligação inversa são reconstruídas.
- **Corpo:** cada vértice aproxima-se do seu osso pelo fator `SLIM` desse osso, mistura feita pelos pesos da pele.
  - Membros, ombros e pescoço: radialmente para o eixo do osso, sem mudar o comprimento.
  - Tronco: na largura e na espessura, à volta do meio do próprio tronco.
  - Fatores:

    | Zona | Fator |
    |---|---|
    | Coxa | 0,88 |
    | Perna | 0,90 |
    | Ombros | 0,90 |
    | Braço (além dos 90%) | 0,92 |
    | Antebraço | 0,94 |
    | Pescoço | 0,93 |
    | Tronco (largura × espessura) | 0,93 × 0,92–0,93 |
    | Anca | 0,94 × 0,95 |

  - A cabeça, as mãos e os pés não mudam de forma, por isso o capacete, as pegas e o apoio dos pés ficam iguais.
- **Normais:** transpostas inversas do mapa de cada osso.
- **Morphs de pega:** os deltas de posição seguem a parte linear do mapa.
- **Verificação interna (asserts):**
  - a pose de repouso reconstruída a partir das articulações e matrizes novas dá a malha nova (≤ 0,001 mm);
  - braço e antebraço a 90% exatos;
  - vértices só da cabeça sem alterações;
  - UV, articulações e pesos iguais byte a byte.

**Animações (`cook_v15.gd`, cópia de `cook_v14.gd`, que fica intacto).**
- Cada alvo da mão aproxima-se do ombro de cada fotograma na mesma proporção do braço (`_in_reach`). A fotografia da
  guarda de onde partem as estocadas é guardada sem essa escala (`_out_of_reach`). Assim cada braço faz os mesmos
  ângulos que fazia na V1.4 (cotovelos, pulsos e ombros, já validados), com a lança e a caetra 10% mais perto do
  ombro.
- As pegas passam a vir do esqueleto (`sockets.gd grip_for`): `GRIP_LEFT`/`GRIP_RIGHT` são escalados à volta do ombro
  pela razão entre o antebraço e o da V1. Na V1 a V1.4 a razão é 1 e as pegas são as de antes (V1.4: 260/260 sem
  mudanças). O `validate.gd` e o visualizador usam a mesma regra.

## 3. Retoques

- Golpe por cima: a mão sobe 2,5 cm no golpe e no seguimento. Com o braço mais curto o pulso passava 0,5° do limite de
  desvio radial (15,5° contra 15°). Não alarguei o limite.
- Pegas medidas no próprio esqueleto, em vez de constantes: o equipamento segue qualquer comprimento de braço.
- O validador identifica a V1.5 no relatório pelo comprimento do antebraço.

## 4. Validação

- **V1.5: 258/258**, 0 avisos. Os testes são os da V1.4 (pulsos, ombros abertos, braço atrás da caetra, lança,
  capacete, loops, transições, equipamento), sem a couraça. Nenhum limite foi alargado.
- **Primeira tentativa: 254/258.** Falhavam o loop da guarda (15,7°), a rotação da caetra na corrida defensiva
  (448 °/s), a abdução do ombro esquerdo (43° > 40°) e o pulso direito no golpe por cima: o braço mais curto não
  chegava aos alvos da V1.4. Foi corrigido aproximando os alvos do ombro (secção 2) e subindo a mão do golpe por cima
  (secção 3).
- **V1.4 no validador alterado:** 260/260, com as pegas iguais às constantes. A mudança não afeta versões anteriores.
- **Determinismo:** duas remodelações e dois cozinhados dão ficheiros iguais byte a byte.
- **Paridade three.js–Godot:** 2052 poses, ≤ 0,001 mm, ≤ 0,105°.
- **Revisão visual:**
  - 13 GIF V1.5;
  - 9 comparações V1.4 | V1.5;
  - volta completa das duas versões lado a lado;
  - grandes planos dos ombros, das axilas, do pescoço e do capacete, sem rasgos nem dobras.
- **Visualizador:** Chromium com o tamanho de um telemóvel (WebGL por software), sem erros na consola; a lança assenta
  no punho mais pequeno.

## 5. O que não foi validado ou continua limitado

- **Integração no jogo:** não feita, por regra, antes da aprovação.
- **Textura:** a musculatura pintada (sombras dos músculos) não mudou. A silhueta está mais magra, mas a pele ainda
  mostra definição muscular.
- **Emagrecimento:** é um fator por osso, não segue músculo a músculo. Ajusta-se em `SLIM`.
- **Alcance:** a lança e a caetra ficam mais perto do corpo, e as estocadas chegam proporcionalmente menos longe.
- **Dedos:** amarrotam-se um pouco nas estocadas (morph de pega da V1).
- **Pés:** deslizam nos clips da V1 no lugar.
- **Visualizador:** não testado num telemóvel real.
- **Revisão:** sem agentes especialistas.

## 6. Ficheiros, restauro e reconstrução

| Ficheiro | Papel |
|---|---|
| `tools/lusitanian_heavy/reshape_v15.py` | base V1.5: braços e mãos a 90%, corpo mais magro |
| `tools/lusitanian_heavy/godot/cook_v15.gd` | clips V1.5. `cook_v14.gd` fica intacto |
| `tools/lusitanian_heavy/godot/sockets.gd` | `grip_for` e `FOREARM_V1` |
| `tools/lusitanian_heavy/godot/validate.gd` | pegas a partir do esqueleto; relatório "V1.5" |
| `tools/lusitanian_heavy/review_v15.py` | GIF, comparações V1.4 \| V1.5 e volta completa |
| `tools/lusitanian_heavy/package_assets.py --v15`, `restore_assets.py` | repositório privado e verificação (V1 a V1.5) |

```sh
python tools/lusitanian_heavy/restore_assets.py   # V1 a V1.5: tamanho e SHA-256 de cada ficheiro
A=$PWD/local/sentinel-assets
V1=$A/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
HELM=$A/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb
G="godot --headless --path $PWD/tools/lusitanian_heavy/godot"
python tools/lusitanian_heavy/reshape_v15.py $V1 $PWD/base_v15.glb
COOK_WRIST=1 $G -s cook_v15.gd -- --glb $PWD/base_v15.glb --out $PWD/clips_v15.json
python tools/lusitanian_heavy/inject_clips.py base_v15.glb clips_v15.json lusitanian_heavy_v1_5.glb --keep LH_walk LH_run
$G -s validate.gd -- --glb $PWD/lusitanian_heavy_v1_5.glb --kit $PWD/../assets/kit/models --ref $V1 \
  --helmet $HELM --report $PWD/report.json   # 258/258
$G -s dump_pose.gd -- --glb $PWD/lusitanian_heavy_v1_5.glb --out $PWD/poses.json
node tools/lusitanian_heavy/pose_parity.mjs lusitanian_heavy_v1_5.glb poses.json <pasta com three.module.js e GLTFLoader.js>
GODOT=godot python tools/lusitanian_heavy/review_v15.py <v1.4 glb> lusitanian_heavy_v1_5.glb $HELM review/
```

Os caminhos passados ao Godot com `--path` têm de ser absolutos, incluindo `--report`.

Recursos: `AntonioSCosta/sentinel-assets` (privado, LFS), commit `6a72352`, pasta `lusitanian_heavy_v1_5/` (27 ficheiros, 32,1 MB,
SHA-256 em `MANIFEST.json`
e em `data/lusitanian-heavy-v1.5-manifest.json`).

**Pontos de restauro.** V1.4: os ficheiros, `cook_v14.gd` e a pasta privada `lusitanian_heavy_v1_4/` não mudam. O
grau de emagrecimento está todo em `SLIM` (`reshape_v15.py`); a primeira tentativa, mais suave, está descrita lá em
comentário.

**Na integração, depois da aprovação:** as regras da V1.4, sem a couraça, e com as pegas calculadas por `grip_for`
(ou as constantes que ele dá para este rig: esquerda (0,7467, 1,3700, −0,0361), direita (−0,7522, 1,3643, −0,0622)).
