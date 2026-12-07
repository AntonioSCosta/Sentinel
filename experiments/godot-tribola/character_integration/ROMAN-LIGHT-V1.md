# Roman Light V1 — Velite (147 a.C.)

Branch `art/roman-light-v1`, cortada de `985b4a8` (pipeline de personagens Godot com Roman Heavy V2 e Lusitanian Light).
Recursos Meshy aprovados copiados para `character_integration/local/` (fora do Git) a partir de `sentinel-m42e1-validation`.

## Imagem de referência (aprovada)

- Meshy `image-to-image`, modelo `nano-banana-pro`, 9 créditos.
- Referência de estilo: `roman_heavy_v2_smooth-frente.png` (captura do Roman Heavy V2 aprovado).
- Prompt:

> Full-body character reference sheet of a young adult Roman velite, Republican Rome 147 BC, matching the semi-realistic
> game-character rendering of the reference image. Athletic, lean and agile build, about 1.70 m tall, natural anatomy,
> proportional arms. Short-sleeved knee-length plain red wool tunic, plain leather belt, simple bronze Montefortino
> helmet without crest, with small cheek guards, Roman military hobnailed caligae sandals. No body armour, no animal
> skin, no weapons, no shield, no scabbard, empty hands. Symmetrical A-pose, arms 45 degrees from the body, fingers
> clearly separated, feet shoulder-width apart, front view facing the camera, neutral expression. Plain pure white
> background, even studio lighting, no cast shadows.

## Orçamento (teto 60 créditos, aumentado para 80 na aprovação provisória do rig; preços de docs.meshy.ai/en/api/pricing lidos a 2026-12-06)

| Etapa | Créditos |
|---|---|
| Imagem de referência (nano-banana-pro) | 9 |
| Image-to-3D, texturas 2K (latest) | 30 |
| Remesh para 12–20 k triângulos | 5 |
| Rigging automático | 5 |
| **Subtotal** | **49** |
| 10 animações Meshy próprias do vélite (3 cada) | 30 |
| **Total gasto** | **79 de 80** |

LODs, UVs de runtime e validação anatómica: locais (Blender), sem custo Meshy.
Animações: escolhidas na biblioteca Meshy para o vélite (ver abaixo); do Roman Heavy V2 só se reaproveitou o que serve a
um escaramuçador ligeiro, não por ser compatível com o esqueleto.

## Registo de produção

| Etapa | Tarefa Meshy | Créditos | Resultado |
|---|---|---|---|
| Imagem de referência | image-to-image `01a24dc8-3a8d-7723-8747-6cc427a9c504` | 9 | `local/roman_light_v1/reference/velite_ref_v1.png` — aprovada |
| Modelo 3D, PBR 2K, pose A | image-to-3d `01a24dcc-0faf-7155-80f3-1832e9d32204` | 30 | `local/roman_light_v1/source/velite_v1_source.glb` (750 812 triângulos) — aprovado |
| Remesh quad | remesh `01a24dda-030f-730a-bb56-4ebedaa95e3a` | 5 | `local/roman_light_v1/game/velite_v1_remesh_quad.glb` (19 096 triângulos, mesmas texturas 2K) |
| Rigging automático | rigging `01a24ddc-20d7-70f1-a70f-36594544e813` | 5 | `local/roman_light_v1/rig/velite_v1_rigged.glb` (+ marcha e corrida Meshy) |

| Animações (10 tarefas) | animate, ver tabela seguinte | 30 | `local/roman_light_v1/anims/velite_*.glb` |

Saldo inicial 1 128 créditos; gasto acumulado 79 de 80. O crédito restante não foi gasto (não havia nada que o justificasse).

## Otimização e rig (fase da aprovação 3)

- Dizimação local por colapso (`game/velite_v1_20k.glb`, 20 010 triângulos) rejeitada: triângulos finos, maus para
  deformar. Escolhido o remesh quad do Meshy: topologia regular, silhueta IoU 0,98 frente / 0,986 perfil.
- O rig Meshy (24 ossos, pose A, centímetros) foi convertido no Blender para a convenção do Roman Heavy V2: nomes
  `mixamorig:*`, 28 ossos (folhas `HandMiddle4`, `Toe_End`), pose T, mesmas direções e rolls, metros. Erro máximo de
  direção 2e-05; no Godot o rest local difere do Heavy no máximo 0,04°, logo todas as animações do Heavy (GLB e
  `heavy_v2s_m22_anims.res`) servem sem retarget. A anca do vélite fica 5 cm mais alta (0,944 m contra 0,893 m):
  a biblioteca `.res` guarda a anca em absoluto e o demo escala essa pista.
- Pesos: elmo e tudo acima da articulação da cabeça a 100 % `Head` (antes 40–90 % misturado com pescoço e ombros);
  mangas da túnica passam a seguir o braço numa rampa de 12 cm em torno do ombro; vértices vermelhos da gola com
  pescoço+cabeça limitados a 25 % (resto para `Spine2`). Resto dos pesos do auto-rig Meshy. Revisão do
  character-animation-specialist: glúteos na corrida, punhos/antebraços, elmo e túnica em marcha/corrida/sprint OK;
  riscos em poses extremas (braços acima de 70°, cotovelo totalmente fletido, lunge, guarda com aba entre as coxas).
- Clips do lusitano e a marcha/corrida próprias do Meshy convertidos por retarget em espaço mundo
  (`LUS_*`, `MESHY_*`). Ficheiro de jogo: `local/humanoids/roman_light_v1.glb` (28 clips).
- Texturas: as franjas das faces do elmo vêm da geometria do remesh (re-bake da origem não as resolve);
  a gola clara irregular já existe na origem. Ver relatório da aprovação 3.

Scripts Blender da conversão em `local/roman_light_v1/scripts/` (fora do Git, como os recursos).
Demo isolado: `roman_light_demo.tscn` (Light ao lado do Heavy); vídeos: `roman_light_video.gd`.

## Animações (aprovação final)

| Estado | Clip | Ação Meshy | Tarefa | Notas |
|---|---|---|---|---|
| Repouso | `VL_idle` | 252 | `01a24e02-bd7f-701c-b803-0cea295cf320` | descontraído; parma baixa à anca |
| Marcha | `MESHY_walking_man` (do rig) | — | rigging | 1,52 m/s |
| Corrida | `MESHY_running` (do rig) | — | rigging | 3,97 m/s |
| Sprint | `VL_defrun` | 9 | `01a24e02-f9af-727f-bae8-da1635f4b77c` | sprint verdadeiro (inclinação 41°, 5,36 m/s), não uma corrida acelerada |
| Corrida defensiva | `VL_sprint` | 509 | `01a24e02-db52-7018-9335-9caf541af7fd` | passada curta, encolhido atrás da parma, 3,45 m/s |
| Guarda | `VL_stance` | 89 | `01a24e02-ea21-7369-aa48-5d387838c19e` | pose de referência do transporte do escudo |
| Lançamento | `VL_throw_pitch` | 393 | `01a24e03-144b-7211-9a36-e4ece6466d69` | cortado à preparação; volta à guarda 0,6 s após soltar |
| (pega de lançamento) | `VL_throw_grip` | 389 | `01a24e03-076d-779b-94fb-49e59e96e275` | avaliada; o demo usa o lançamento por cima (393) |
| Bloqueio | `VL_block` | 146 | `01a24e03-21fd-75ff-8e7f-3afc77b23795` | braço do gládio na pose de guarda |
| Ataque | `VL_attack` | 240 | `01a24e03-2f02-73ab-9026-f4f11eca920d` | preparação e recuperação a partir da guarda |
| Golpe recebido | `VL_hit` | 178 | `01a24e03-4344-72ad-8851-da7985bb0517` | |
| Morte | `VL_death` | 189 | `01a24e03-510d-76e9-a358-26ee9a0082b2` | larga a parma e as armas, que caem planas no chão |

Nomes Meshy trocados de propósito: a ação "defensive run" (9) é o melhor sprint e a ação "sprint" (509) a melhor
corrida defensiva. O Light é mais rápido do que o Heavy em todas as marchas (Heavy: 1,03 / 3,36 / 4,02 / 1,45 m/s).

## Integração no Godot (`roman_light_demo.gd`)

- **Cozedura dos clips** (uma vez por tipo de unidade, partilhada entre instâncias): deriva da anca retirada (loops no
  sítio, one-shots com root motion), pés assentes à altura de repouso, velocidade de solo medida no pé apoiado.
- **Transporte da parma** (pega central: o braço pendente deita o escudo): ombro, braço, antebraço e mão misturados com
  o primeiro fotograma da guarda, com uma parte do movimento do próprio clip (`carry`); em marcha o cotovelo abre e o
  pulso compensa (`carry_low`), baixando a parma à anca sem a inclinar. O braço do gládio segue a guarda no bloqueio,
  baloiça menos na corrida e prepara/recupera a partir da guarda no ataque (`carry_right`), para a lâmina não
  atravessar a parma. O tronco é amortecido no fim do lançamento (`carry_spine`).
- **IK dos pés** (`FootPlanner` + `TwoBoneIK3D`): prende o ponto de contacto (calcanhar ou planta, o que estiver mais
  baixo) enquanto o clip o tem apoiado; deslize mediano a 60 fps: marcha 0,02, corrida 0,11, sprint 0,12 m/s.
- **Pega**: morphs `Grip_Left` / `Grip_Right` (`build_velite_grip_curl.py`), abrem e fecham em 0,08 s.
- **Equipamento modular** (`build_velite_equipment.py`, manifesto `data/equipment-manifest.json`):
  ROM-EQ-004 parma (0,92 m, 3 180 triângulos, mapas 1K, veio de madeira direito no verso) e ROM-EQ-005 hasta velitaris
  (1,19 m, 392 triângulos); gládio ROM-EQ-002 partilhado com o Heavy. Três dardos: um na mão, dois de reserva atrás da
  parma; ao fim dos três passa ao gládio.

## Validação

- `test_roman_light.gd` (58 verificações na V1, todas a passar; 119 na V1.1): estados, morphs, equipamento, velocidades, deslize dos pés em
  condução livre, parma de pé em todas as marchas e ações, lâmina fora da parma, dardos de reserva longe do elmo,
  três lançamentos, troca para o gládio, morte e reposição.
- Vídeos de revisão (`roman_light_video.gd`): `comparacao`, `livre-light`, `livre-heavy`, `sem-ik`, `detalhe`.
- Revisões do art-director, character-animation-specialist, technical-artist e godot-specialist, e code-review.

## Limitações conhecidas

- No pico do golpe de gládio a lâmina passa pela parma durante um único fotograma (1/60 s); o teste tolera esse fotograma.
- Franjas das faces do elmo vêm da geometria do remesh; não foram corrigidas por dilatação de UV.
- Sem LODs nem atlas de equipamento: a fazer na integração em batalha. O chão do demo é plano (y = 0).
- Os recursos (modelos, texturas, GLB do equipamento) estão em `local/`, fora do Git; o executável leva-os empacotados.

## V1.1 — parma e lançamento (playtest V1: 8,3/10)

Checkpoint da V1 testada: commit `2c2b84d`; recursos do executável V1 copiados para
`local/roman_light_v1/backup/v1-release/`. Sem créditos Meshy. Roman Heavy V2 inalterado (clips cozidos, dados e
encaixes do equipamento idênticos à V1, comparados chave a chave).

**Parma.** Três alternativas (A baixa ao flanco, B flanco com o cotovelo a 90°, C oblíqua à frente) num executável de
pré-visualização; aprovada a B, afinada depois. O braço esquerdo deixa de ser uma mistura com a guarda: é resolvido por
fotograma (30 Hz) a partir de onde a parma deve estar (`PARMA`, `_carry_parma`): centro e orientação do escudo no
referencial do peito, cotovelo no círculo dos dois ossos onde o pulso dobra menos, metade da torção no antebraço, a mão
sempre na pega.

| Transporte | Estados | Parma |
|---|---|---|
| Descontraído | repouso, marcha, corrida, sprint | ao flanco esquerdo virada 62° para fora, 38 cm de lado; segue metade da torção do peito (marcha 25 %, sprint 40 %) e 80 % do balanço do próprio braço (corrida 50 %, sprint 35 %); cotovelo 84–121° na marcha |
| Defensivo | guarda, corrida defensiva | à frente virada para o inimigo (−9° na guarda, +6° na corrida defensiva; a V1 apontava ~95° para a direita), aba de baixo 10° para fora sobre o joelho |
| Lançamento | — | alta e à frente sobre o joelho na preparação; 0,3 s antes de soltar começa a baixar ao flanco, aba de cima para fora, longe da cabeça |
| Bloqueio | — | sobe em linha reta da guarda à pose final do bloqueio V1 em 0,36 s (a subida da V1 passava a parma por ~45° de inclinação); a pose mantida é a da V1 (diferença 0,000°) |

Corrida defensiva: o braço do dardo fica perto da guarda (15 % do balanço da corrida), o dardo já não atravessa a parma.
Ataque de gládio a partir do repouso ou da marcha: transição 0,25 s (era 0,16 s), só no Light.

**Lançamento.** O salto vinha do transporte da anca da V1 (pés 0,42 m acima do chão) e o lançamento saía 74° para o
lado. Agora: soltura no ponto mais rápido da mão acima do ombro (`_overhead_release`); o clip inteiro roda para o dardo
sair em frente (7°); depois de soltar, anca, pernas e tronco guardam 35 % do próprio movimento (transferência de peso
mantida: a anca sobe 13 cm sobre o pé da frente); o pé de trás tem teto suave (acima de 10 cm só sobe 25 %): pico
0,21 m em vez de 0,50 m, calcanhar a arrastar. O punho roda na preparação (até 75°) para alinhar o dardo com o voo
(40° em vez de 101° na soltura) e o dardo lançado assenta na trajetória em 0,1 s em vez de saltar num fotograma.

**Validação V1.1.** `test_roman_light.gd`: 119 verificações a passar. As 61 novas medem, em ciclos completos a 60 fps,
a folga da parma às coxas, canelas, tronco e cabeça, e a do dardo à parma e ao corpo (cápsulas generosas, tolerância
−1,5 cm); a parma ao flanco no descontraído e de frente no defensivo; o balanço do braço na marcha; o pé de trás e o
alinhamento do dardo no lançamento; a inclinação ao entrar no bloqueio. Vídeos novos em `roman_light_video.gd`:
`parma`, `lancamento`, `transicoes`. P alterna no demo entre a parma V1.1 e a V1, para comparar.
Revisão do character-animation-specialist sobre sequências completas (10 fps) dos ciclos, transições, lançamentos e
jogo livre.

## Encerramento

Milestone V1.1 encerrada a 2026-12-07: pipeline, técnicas reutilizáveis, manifesto de batalha, dependências locais,
licenças, proposta de publicação e otimização pendente em `ROMAN-LIGHT-V1.1-ENCERRAMENTO.md`.

## Licença

Plano Pro ou superior (requisito da API): ativos privados e do cliente, com uso comercial (meshy.ai/pricing e
Terms of Use §3.2, versão de 2026-12-04). Saídas da API apagadas pelo Meshy ao fim de 3 dias (§2.5): descarregar logo.
