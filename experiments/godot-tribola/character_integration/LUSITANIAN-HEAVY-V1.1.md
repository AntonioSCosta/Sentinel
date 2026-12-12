# Lusitanian Heavy V1.1 — postura e animação de combate

Refinamento da apresentação da V1 (`LUSITANIAN-HEAVY-V1.md`). Mudam a postura, o equipamento e as animações.
**Não mudam** a malha, as texturas, o rig nem os pesos: são os bytes da V1, conferidos acessor a acessor.

**Aguarda aprovação visual. Não está integrada no jogo.** Não altera outras personagens nem o CP5.1.

| | |
|---|---|
| Créditos Meshy | **0** |
| GLB V1.1 | `lusitanian_heavy_v1_1/runtime/lusitanian_heavy_v1_1.glb` no repositório privado. 11 clips, 11 428 696 bytes, SHA-256 `1680e940…7d50` |
| Validação Godot 4.7.2 | **148/148**, 0 avisos (`validate.gd`). A V1 no mesmo validador (`--kit-sockets v1`) dá 37/40 e 7 avisos |
| Checkpoint V1 | intacto: Sentinel `baba3bc`, `sentinel-assets` `8707631`, pasta `lusitanian_heavy_v1/` sem alterações |
| Manifesto | [`data/lusitanian-heavy-v1.1-manifest.json`](data/lusitanian-heavy-v1.1-manifest.json) |

Notas da revisão V1, ponto de partida: repouso 2/10, marcha 7, corrida 8, guarda 6, bloqueio 6, naturalidade 6.

## 1. Diagnóstico da V1

Todos os números vêm de `measure.gd`, a 30 Hz, com o esqueleto reposto antes de cada pose. Convenções:
- personagem virada para +Z;
- inclinação do tronco: vetor anca → pescoço;
- cabeça: vetor Head → HeadFront.

### 1.1 Repouso curvado: uma fuga entre clips, não o clip

O importador glTF do Godot **descarta as pistas de rotação constantes e iguais ao rest**. Esses ossos ficam com a pose
do clip anterior se o esqueleto não for reposto. Os GIF da V1 foram capturados em sequência, por isso o repouso
herdou a guarda:

| `LH_idle` V1 | tronco | cabeça para baixo | altura da cabeça |
|---|---|---|---|
| Esqueleto reposto | 1,8° | 12,7° | 1,50 m |
| Depois de `LH_guard`, sem reposição: o que a revisão viu | **28,0°** | **48,0°** | 1,40 m |
| V1.1, com ou sem reposição | 1,5° | 4,0° | 1,50 m |

Imagens: `review/stills/rest_as_reviewed_*.png` (V1 curvada | V1.1 direita, nas mesmas condições) e
`rest_front/side.png` (as duas com reposição).

O que a V1.1 faz:
- Grava uma pista para cada osso com peso de pele. Se a pista ficasse constante no rest, leva uma oscilação de 0,05°
  (0,1 mm na ponta do pé) para o importador não a descartar.
- O teste `clips do not depend on the previous clip` mede sem reposição: pior caso 0,1°.
- A reposição continua recomendada na integração (secção 8).

### 1.2 Ataque exagerado: `LH_attack2`

É o clip UAL `Sword_Attack` (Quaternius, CC0). O `LH_attack` (Meshy 240) também baixa a anca 0,185 m e dura 3,0 s.

| | anca desce | cabeça mais baixa | joelhos até | torção peito/bacia | clavícula esq. |
|---|---|---|---|---|---|
| V1 `LH_attack2` | **0,418 m** | **1,02 m** | **119°** | 62° | 43° |
| V1 `LH_attack` (Meshy 240) | 0,185 m | 1,31 m | 83° | 32° | 12° |
| **V1.1 `LH_attack`** | 0,133 m (guarda 0,098 m) | 1,36 m | 55° | 16° | −21° |

Os UAL2 `Sword_Regular_A/B` também foram medidos e descartados: a anca desce 0,38 m e 0,48 m.

### 1.3 Guarda, bloqueio e caetra

- **Guarda V1 (Meshy 89):**
  - anca deslocada 0,38 m em x, o que dá 38 cm de deslize nas transições;
  - tronco a 17,4°, cabeça 28,5° para baixo e 31° para o lado;
  - falcata à altura da coxa, atrás do corpo.
- **Bloqueio V1 (Meshy 146):** anca desce 0,263 m, cabeça a 1,15 m, inclinação lateral até 23,5°.
- **Caetra V1:** encaixe fixo na mão.
  - Fica deitada sob a mão no repouso e na marcha.
  - Interseções no ataque e no bloqueio: falcata −0,065 m, caetra −0,101 m, 12 e 20 de 181 fotogramas.
- **Lança V1:** atravessa a coxa na marcha (−0,041 m).

## 2. O que a V1.1 contém

O GLB tem 11 clips, cozinhados por `cook_v11.gd` a partir do rig V1.

| Clip | Origem | Correção |
|---|---|---|
| `LH_idle` | `LH_idle` V1 (UAL Idle_Loop) | cabeça a 4°, olhar em frente; respiração de 1,2° por ciclo (peito e ombros); pistas completas |
| `LH_idle_falcata` | idem | caetra ao flanco, segura de lado (encaixe de transporte, secção 4.2), face para fora; falcata na mão do próprio clip (secção 4.1) |
| `LH_idle_spear` | idem | lança vertical ao lado, conto à frente do pé; caetra ao flanco |
| `LH_walk`, `LH_run` | V1 | **inalterados**: os mesmos canais e os mesmos bytes |
| `LH_walk_armed` | marcha V1 | pernas, tronco e cabeça da V1; braço da caetra da própria marcha (oscilação 0,6), caetra ao flanco; braço da falcata da própria marcha (secções 4.1 e 4.2) |
| `LH_run_armed` | corrida V1 | idem, braço da caetra com oscilação 0,2, face a 33° do flanco; braço da falcata da própria corrida |
| `LH_defrun` | corrida V1 | corrida defensiva: caetra ao peito, virada à ameaça; falcata pronta |
| `LH_guard` | guarda V1 | anca centrada, tronco a 9° (antes 17°), cabeça no adversário; caetra à frente do peito (rebordo ao queixo); cotovelo junto às costelas, antebraço à frente, falcata com a ponta para a frente (secção 4.2) |
| `LH_block` | **procedural** sobre a guarda | a caetra avança em 0,12 s, a anca desce 5 cm, o ombro esquerdo fica atrás do escudo; volta à guarda aos 0,8 s |
| `LH_attack` | **procedural** sobre a guarda | corte compacto de falcata, 1,0 s (secção 3) |

O `LH_attack2` sai da V1.1. A V1 continua a tê-lo.

### Técnicas reutilizadas (sem alterar as originais)

- Transporte do escudo da Roman Light V1.1: `roman_light_demo.gd`, `Unit._carry_parma`, commit `7e78d91`.
  - resolução de dois ossos;
  - cotovelo no círculo onde o pulso dobra menos;
  - metade da torção no antebraço;
  - rotação da pega escolhida uma vez;
  - escudo no referencial do peito com parte da oscilação do próprio clip.
- `carry_right` para a falcata no bloqueio.
- `_flatten_hips` para centrar a anca.

Aqui correm pose a pose, depois das camadas de tronco, cabeça e pernas, que são duas cadeias de IK que mantêm os pés.
Os limites de torção do antebraço vêm da M4.2E.3: menos de 25° descontraído, menos de 66° em combate.

## 3. Ataque compacto: receita reutilizável

Constante `ATTACK` em `cook_v11.gd`. Pensada para outras personagens com a mesma convenção: 28 ossos `mixamorig_*`,
pose T, +Z à frente, uma guarda cozinhada e encaixes de arma. **Nenhuma outra personagem foi alterada.**

**Fases (1,0 s):**

| Fase | Intervalo |
|---|---|
| Preparação | 0–0,26 s |
| Golpe | 0,26–0,46 s |
| Seguimento | 0,46–0,58 s |
| Recuperação | 0,58–1,0 s |

**Chaves:** todas são desvios da guarda, interpoladas em cúbica no tempo.

| Chave | 0 | 0,26 | 0,46 | 0,58 | 1,0 |
|---|---|---|---|---|---|
| tronco, rotação sobre o próprio eixo (°) | 0 | −16 | 16 | 20 | 0 |
| tronco, inclinação (°) | 0 | −3 | 0 | 0 | 0 |
| parte da rotação na anca | 40 % | | | | |
| anca (m, x/y/z) | 0 | 0/0/−0,03 | 0/−0,03/0,05 | 0/−0,035/0,06 | 0 |
| pega da falcata (m) | 0 | −0,05/0,40/−0,25 (aos 0,1 s: −0,08/0,12/−0,08) | 0,03/0,14/0,26 | 0,16/−0,24/0,12 | 0 |
| direção da lâmina | guarda | atrás do ombro (−0,15/0,55/−0,82; aos 0,1 s: −0,3/0,95/0,1) | à frente e para cima (0,12/0,55/0,83) | à frente e para baixo (0,35/−0,35/0,87) | guarda |
| sugestão do cotovelo | −0,6/−0,8/−0,2 | −0,7/0,4/−0,3 (aos 0,1 s: −0,7/−0,3/−0,3) | −0,3/0,8/0,4 | −0,4/−0,4/0,4 | −0,6/−0,8/−0,2 |
| caetra (m) | 0 | −0,02/0,02/0,02 | 0,07/−0,03/−0,09 | 0,13/−0,04/−0,11 | 0 |
| clavícula direita (°) | 0 | −6 | 8 | 8 | 0 |

**Regras que tornam o corte credível** (cada uma corrigiu um defeito medido durante a V1.1):

1. **Braço anatómico** (`ARM_RANGE`, `_solve_within`, secção 4.2).
   - A mão parte da posição neutra do antebraço; o rolamento sobre o antebraço fica em ±80° (metade no antebraço) e o
     pulso em ≤ 40°.
   - A aresta deixou de ser imposta: sai do braço. O que o pulso não alcança fica por fazer, em vez de torcer a mão.
   - O cotovelo segue a sugestão das chaves (peso `pull` 0,6), entre 72 candidatos no círculo do cotovelo.
2. **IK contínua entre fotogramas.**
   - O cotovelo prefere o lado do fotograma anterior.
   - A torção do pulso é desenrolada, em vez de saltar 180° ao passar ±180°.
3. **Amostragem a 60 Hz** no ataque.
4. **Pontas iguais à guarda.**
   - O braço da arma volta às rotações cozinhadas da guarda, misturadas nos primeiros 0,12 s e nos últimos 0,2 s.
   - A caetra usa o transform da guarda relativo ao peito.
   - Resultado: o último fotograma fica a 0,0° do primeiro da guarda.
5. **Tronco endireitado sobre o eixo lateral do próprio peito.**
   - Sobre o X do mundo, um peito em guarda de perfil (~45°) rolava e deixava o ombro direito 16° mais baixo.
6. **Cabeça fixa no adversário:** 8° para baixo, rotação 0°.

**Resultado:**
- pico de rotação 1 107 °/s, na mão direita aos 0,40 s (Meshy 240: 1 283; UAL: 3 857);
- torção peito/bacia até 16°;
- tronco até 10°;
- a falcata não cruza a caetra (0 amostras);
- distância mínima ao corpo: lâmina 0,064 m, caetra 0,126 m;
- antebraço até 40,0°, pulso até 39,9° (limites 66° e 60°);
- no golpe, a lâmina sobe cerca de 35° acima do horizonte: é o alcance de uma pega de martelo com o pulso a 40°.

## 4. Caetra e falcata por estado

| Estado | Clip | Face | Folga ao braço | Rotação máx. | Torção antebraço | Pulso |
|---|---|---|---|---|---|---|
| Repouso, ao flanco | `LH_idle_falcata` | 4,1° do flanco | 0,079 m | 10 °/s | 6,0° | 20,2° |
| Marcha | `LH_walk_armed` | 18,0° do flanco, nunca para dentro | 0,041 m | 310 °/s | 17,9° | 12,9° |
| Corrida | `LH_run_armed` | 33,4° do flanco | 0,072 m | 292 °/s | 2,7° | 18,0° |
| Corrida defensiva | `LH_defrun` | 12,0° da ameaça | 0,287 m | 63 °/s | 14,5° | 21,2° |
| Guarda | `LH_guard` | 8,4° da ameaça | 0,246 m | 9 °/s | 3,0° | 16,2° |
| Bloqueio | `LH_block` | 9,8° da ameaça | 0,241 m | 40 °/s | 6,8° | 44,3° |
| Ataque | `LH_attack` | 12,1° da ameaça | 0,164 m | 52 °/s | 12,3° | 23,9° |

Em todos os estados:
- falcata e caetra não se cruzam (0 amostras);
- nenhum fotograma com a face virada para o corpo;
- distância da caetra ao corpo ≥ 0,052 m (repouso), ≥ 0,126 m nos clips de combate.

O pulso esquerdo de 77–92° no transporte, limitação da primeira versão, foi resolvido na segunda revisão (secção 4.2).


### 4.1 Braço da falcata no transporte (correção depois da revisão)

**O que viste:** na marcha e na corrida armadas, braço da falcata rígido e mão torcida sobre o punho.

**Causa, medida:** a IK prendia a lâmina a uma direção fixa no peito (para a frente e para baixo) enquanto o braço
balançava com o clip. O pulso absorvia a diferença:

| Clip | pulso antes | torção do antebraço antes | pulso depois | torção depois |
|---|---|---|---|---|
| `LH_idle_falcata` | 58,6° | 91,0° | 27,6° | 4,3° |
| `LH_walk_armed` | 76,2° | 81,3° | 55,6° | 17,9° |
| `LH_run_armed` | **113,8°** | 85,0° | 55,6° | 17,9° |
| `LH_walk` / `LH_run` sem armas (referência) | 26,4° / 41,4° | 2,9° | | |

**Correção (`cook_v11.gd`, colocações com `"fk": true`):**
- O braço é o do próprio clip, sem IK: ombro, cotovelo e balanço da marcha e da corrida V1.
- A mão roda uma vez, no seu próprio referencial, para a lâmina descair na direção pedida:
  - primeiro pronação, até 30°, metade no antebraço e metade no pulso, como o `_solve`;
  - depois o pulso, até 35°, o desvio cubital do pulso humano.
- O que falta para a direção pedida (49–88°) não é forçado: a lâmina acompanha o antebraço.
  - Na corrida, sobe quando o braço vai à frente e desce quando vai atrás.
- Testei 40° de pronação: só ganha 4° e fica encostado aos limites (22,9° e 58,3°), por isso não foi adotada.

**Teste novo:** `weapon wrist and forearm`, nos transportes descontraídos (repouso armado, marchas, corrida). Limites:
- antebraço < 25° (M4.2E.3, o mesmo da mão da caetra);
- pulso ≤ 60°, dentro da amplitude do pulso (flexão cerca de 80°, extensão 70°, desvio cubital 35°).

O GLB anterior chumbava neste teste.

Nesta primeira correção, os clips de combate ficaram por tratar (torção 81–126°). Foram corrigidos na segunda revisão
(secção 4.2), e o teste passou a cobri-los.

Imagens: `review/stills/weapon_arm_*.png` (V1.1 anterior | V1.1 corrigida).

### 4.2 Segunda revisão: braço da caetra e braço da falcata em combate

**O que viste (vídeo):** braço da caetra torcido com ela equipada, em várias situações; braço da espada "todo parvo"
no ataque e não só.

**Causas, medidas:**
- **Caetra no transporte:** a caetra tem pega de punho e o encaixe põe a face ao longo do antebraço. Com o braço
  pendente e a face para fora, o pulso dobrava 77–92° e a mão ficava deitada.
- **Falcata, encaixe:** o encaixe V1 punha o gume do lado da palma. Na pega de martelo, o gume fica ao longo do
  antebraço; com o encaixe V1, a IK tinha de torcer a mão até 180° para pôr o gume à frente.
- **Falcata em combate:** a IK impunha a orientação da lâmina e o pulso e o antebraço absorviam o resto:
  - guarda e bloqueio: torção 97–100°, cotovelo para fora ("asa de galinha"), lâmina em gancho;
  - ataque: torção 125,5°, pulso 75,5°, antebraço a atravessar a cara;
  - o alvo da guarda estava no referencial do peito, que está rodado 52° na guarda: a mão ficava 0,46 m ao lado.

**Correções (`sockets.gd`, `cook_v11.gd`):**
- `caetra_carry`: segundo encaixe da caetra, rodado 90° sobre a pega, com a face nas costas da mão. É usado nos clips
  descontraídos (`LH_idle_falcata`, `LH_idle_spear`, `LH_walk_armed`, `LH_run_armed`). O braço é o do próprio clip
  (FK), com uma rotação limitada da mão (`_within`) e a oscilação amortecida (0,6 na marcha, 0,2 na corrida).
- `falcata`: o gume passa para o lado do antebraço (pega de martelo). O encaixe antigo fica como `falcata_v1`, só para
  medir a V1 (`validate.gd --kit-sockets v1`).
- IK anatómica do braço da arma (`ARM_RANGE` 80°/40°, `ELBOW_PULL` 1,0):
  - a mão parte da posição neutra do antebraço;
  - o rolamento sobre o antebraço fica em ±80°, metade no antebraço;
  - o pulso fica em ≤ 40°;
  - o cotovelo puxa para baixo, junto às costelas;
  - o rolamento é desenrolado entre fotogramas.
- Guarda no referencial do mundo (`follow.x` 0), com a pega mais baixa: cotovelo junto às costelas e lâmina à frente.
- Ataque com as chaves novas da secção 3, incluindo uma chave aos 0,1 s que leva a mão para trás e para a direita
  antes de subir, para a lâmina não cruzar a caetra.

**Antes → depois:**

| | antebraço | pulso |
|---|---|---|
| caetra, repouso | 1,5° → 6,0° | 76,9° → 20,2° |
| caetra, marcha | 18,3° → 17,9° | 91,6° → 12,9° |
| caetra, corrida | 15,4° → 2,7° | 43,8° → 18,0° |
| falcata, guarda | 100,4° → 33,0° | 4,9° → 40,0° |
| falcata, bloqueio | 97,6° → 33,0° | 4,4° → 39,8° |
| falcata, ataque | 125,5° → 40,0° | 75,5° → 39,9° |
| falcata, corrida defensiva | 81,4° → 40,0° | 29,5° → 40,0° |

O teste `weapon wrist and forearm` passou a cobrir os clips de combate, com os limites da M4.2E.3 (< 66° em combate,
pulso ≤ 60°). O GLB anterior chumbava.

Imagens: `review/stills/arms_*.png`, 10 pares (V1.1 anterior | V1.1 corrigida): caetra em repouso, marcha e corrida;
guarda a três quartos e de perfil; bloqueio; ataque na preparação, no golpe e no seguimento.

## 5. Validação

`validate.gd` corre sobre o GLB final. As imagens de captura vêm do mesmo ficheiro.

### 5.1 Testes originais da V1, com os mesmos limites

| Teste | V1 | V1.1 |
|---|---|---|
| Rig, malha, material, morphs | passa | passa |
| Pés no chão, loops | passa | passa (11 clips) |
| Transições: pico ≤ max(1,25 × o do clip, 1500 °/s) | **falha** repouso → guarda (2 606 °/s, fuga) | passa (16 pares) |
| Falcata para a frente na guarda | passa (0,46 m) | passa (0,59 m) |
| Falcata e caetra livres do corpo | **falha** ataque; avisos repouso, marcha, corrida | passa (9 clips) |
| Lança livre do corpo | **falha** (−0,041 m na marcha) | passa (0,056 m) |
| Caetra em encaixe fixo | 4 avisos | substituída pela IK por estado |

**Correções ao instrumento,** nenhuma das quais muda um limite:
- **Kit lido da pose do osso.** O `BoneAttachment3D` só segue o osso no fotograma seguinte, por isso os testes da V1
  liam o equipamento uma pose atrasado. Um teste de face leu 73° onde o valor real era 7°.
- **Esqueleto reposto antes de cada pose** (secção 1.1). A fuga passou a ter um teste próprio.
- **Ângulos pequenos com `2·asin`.** O `acos` em float32 tem um piso de 0,08°: o GLB comparado consigo próprio lia
  0,079°.
- **Capturas com o `AnimationPlayer` em pausa.** Antes, avançava cerca de dois fotogramas antes de gravar.
- **Diagnóstico mais preciso:** as transições e a lança indicam o osso, o ponto e o instante.

### 5.2 Testes novos da V1.1

| Teste | Limite (fundamento) | Resultado |
|---|---|---|
| Deslize da anca na transição | ≤ 0,12 m (V1: 0,38 m na guarda) | ≤ 0,060 m |
| Face da caetra | ≤ 40° da ameaça (combate), ≤ 50° do flanco (transporte), nunca para dentro | passa nos 8 clips |
| Folga do rebordo ao braço | > −0,015 m (como as interseções da V1) | ≥ 0,041 m |
| Rotação da caetra | ≤ 400 °/s; 900 no ataque e no bloqueio | ≤ 310 °/s |
| Torção do antebraço (caetra) | < 25° descontraído, < 66° em combate (M4.2E.3) | ≤ 17,9°; pulso ≤ 44,3° |
| Pulso e antebraço da falcata | antebraço < 25° descontraído, < 66° em combate; pulso ≤ 60° (secções 4.1 e 4.2) | transporte ≤ 17,9° e ≤ 55,6°; combate ≤ 40,0° e ≤ 40,0° |
| Falcata dentro da caetra | 0 amostras | 0 |
| Ataque compacto e a terminar na guarda | ≤ 1,2 s; ≤ 3° do 1.º fotograma da guarda | 1,0 s; 0,0° |
| Anca no ataque | ≤ 0,08 m abaixo da guarda | 0,035 m |
| Tronco no ataque | ≤ 15°; cabeça ≥ rest − 0,25 m | 10,0°; 1,36 m |
| Torção no ataque | ≤ 35° | 15,6° |
| Cabeça no adversário | rotação ≤ 25°, para baixo ≤ 20° | 0,0° / 8,0° |
| Ossos sem rotação excessiva, 120 Hz | ≤ 2 500 °/s (acima de Meshy 240 e dos pés da corrida, abaixo do UAL e dos saltos de IK) | pico 1 917 °/s (pés da corrida V1); ataque 1 107 |
| Independência do clip anterior | ≤ 5° sem reposição | 0,1° |
| Marcha e corrida iguais à V1 | ≤ 0,05° em todos os ossos | 0,000° |
| Marchas armadas e corrida defensiva | pernas, tronco e cabeça ≤ 0,05° da V1 | 0,050°: é a oscilação de 0,05° posta de propósito nos ossos que ficariam constantes |

**Testes da V1.1 que mudaram durante o trabalho** (ficam registados):
- O teste de face "para dentro" chegou a contar fotogramas num bloqueio frontal.
  - A causa era o bloqueio da V1: inclinado 23° para o lado e com 33 cm de queda da cabeça.
  - A correção foi refazer o bloqueio. O teste ficou como estava.
- O teste de velocidade foi acrescentado depois de um salto de 180° da mão.
  - Esse salto passava o teste de transição, porque esse teste compara com o pico do próprio clip.

### 5.3 Transições

Mistura entre clips no Godot. Pico das rotações durante a mistura e deslize da anca:

| Transição | mistura | pico | deslize |
|---|---|---|---|
| repouso → marcha | 0,25 s | 819 °/s | 0,011 m |
| marcha ↔ corrida | 0,20 s | 1 252 / 1 270 °/s | 0,035 / 0,028 m |
| corrida armada → defensiva → guarda | 0,20 / 0,30 s | 1 243 / 793 °/s | 0,027 / 0,034 m |
| repouso armado ↔ guarda | 0,40 s | 595 / 262 °/s | 0,010 / 0,011 m |
| guarda ↔ ataque | 0,15 / 0,30 s | 1 058 / 321 °/s | 0,013 / 0,060 m |
| guarda ↔ bloqueio | 0,12 / 0,25 s | 729 / 319 °/s | 0,013 / 0,011 m |
| marcha armada → guarda | 0,30 s | 534 °/s | 0,034 m |
| repouso lança → falcata | 0,40 s | 216 °/s | 0,008 m |


### 5.4 Comparação de postura V1 → V1.1

Mínimo, média e máximo de cada clip:

| Clip | tronco | cabeça para baixo | rotação da cabeça | anca desce | inclinação lateral |
|---|---|---|---|---|---|
| repouso | 1,8° → 1,5° | 12,7° → 4,0° | −2° → 0° | 0,052 → 0,052 m | igual |
| guarda | 17,4° → 9,3° | 28,5° → 8,0° | −31° → 0° | 0,155 → 0,115 m | −12,9° → −3,7° |
| bloqueio | 20,1° (máx. 27,5) → 10,0° | 27,5° → 8,0° | até 52° → 0° | 0,263 → 0,148 m | até 23,5° → −2,7° |
| ataque (`LH_attack2` → V1.1) | até 15,1° → 10,0° | até 42,6° → 8,0° | até 43° → 0° | 0,418 → 0,133 m | até 16,4° → −4,0° |

## 6. O que não foi validado

| Validação | Porquê |
|---|---|
| Comparação com o rest e o tamanho do **Roman Heavy V2** | os recursos só existem no teu disco D: |
| Equipamento **LUS-EQ** aprovado | só existe no D:. Usei o kit de Tribola: `assets/kit/models` |
| **FootPlanner** (IK dos pés em terreno) | existe em `roman_light_demo.gd`, mas exige a classe `Unit` da integração, que não corri. Os clips mantêm os pés por IK de duas cadeias em chão plano |
| Sensação em jogo, câmara do jogo, LOD | sem integração antes da aprovação |
| Troca do encaixe da caetra entre clips | o encaixe de transporte e o de combate diferem 90°. O validador e o visualizador trocam-no no início do clip; no jogo, a troca tem de ser interpolada durante a mistura (secção 8) |
| Cabeça na corrida defensiva | herdada da corrida V1, que tem de ficar igual: até 11° para cima |
| Lâmina no golpe | sobe cerca de 35° acima do horizonte, o alcance da pega de martelo com o pulso a 40°. Um golpe mais alto exigiria torcer a mão |
| Pulso da falcata em combate | fica no limite que escolhi (40°, `ARM_RANGE`), dentro do teste (≤ 60°). É uma escolha anatómica, não uma medição de referência |
| Visualizador do telemóvel | usa three.js, não o Godot: as misturas entre clips são do three.js. Os GIF e as imagens vêm do Godot |

## 7. Ficheiros

**Repositório público** (`art/lusitanian-heavy-v1`), em `tools/lusitanian_heavy/`:

| Ficheiro | Função |
|---|---|
| `godot/cook_v11.gd` | cozinha os clips V1.1 a partir do rig V1 |
| `godot/sockets.gd` | encaixes do kit, partilhados por `cook_v11.gd` e `validate.gd` |
| `godot/measure.gd` | métricas de postura por clip |
| `godot/validate.gd` | validador da V1 e da V1.1 |
| `inject_clips.py` | substitui as animações do GLB V1 pelas cozinhadas, com autoverificação byte a byte |
| `review_v11.py` | GIF, imagens comparativas e close-ups V1 \| V1.1 |
| `package_assets.py --v11`, `restore_assets.py` | publicação e restauro |

**Repositório privado** (`lusitanian_heavy_v1_1/`):

| Pasta | Conteúdo |
|---|---|
| `runtime/` | GLB V1.1 |
| `intermediate/` | `clips_v11.json` (1 MB): reconstrói o GLB sem o Godot |
| `review/gif/` | 18 GIF, V1 e V1.1 |
| `review/stills/` | 12 pares V1 \| V1.1, 4 pares do braço da falcata (1.ª revisão) e 10 pares `arms_*` (2.ª revisão) |
| `review/closeups/` | 12 grandes planos de falcata e caetra |
| `review/` | relatórios e métricas JSON |

As fontes Meshy não são duplicadas: a V1.1 deriva do `runtime/lusitanian_heavy_v1.glb` da V1.

Publicação: `sentinel-assets` `e413fcd` (49 ficheiros, 43 em LFS, 21,2 MB); correção do braço da falcata em
`72999d0` (53 ficheiros, 22,3 MB); segunda revisão (caetra e braço da falcata em combate) em `8307a5e` (63 ficheiros,
24,5 MB). Restauro a partir do GitHub num destino vazio: 96/96 ficheiros (V1 33 + V1.1 63) com tamanho e SHA-256
conformes.

## 8. Restauro e reconstrução

```sh
python tools/lusitanian_heavy/restore_assets.py   # V1 e V1.1: tamanho e SHA-256 de cada ficheiro dos dois manifestos
```

Reconstruir o GLB V1.1 a partir da V1 (sem créditos):

```sh
V1=local/sentinel-assets/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
godot --headless --path tools/lusitanian_heavy/godot -s cook_v11.gd -- --glb $V1 --out clips_v11.json
python tools/lusitanian_heavy/inject_clips.py $V1 clips_v11.json lusitanian_heavy_v1_1.glb --keep LH_walk LH_run
godot --headless --path tools/lusitanian_heavy/godot -s validate.gd -- --glb lusitanian_heavy_v1_1.glb \
  --kit ../assets/kit/models --ref $V1 --report report.json          # 148/148 (V1: --kit-sockets v1)
GODOT=godot python tools/lusitanian_heavy/review_v11.py $V1 lusitanian_heavy_v1_1.glb review/   # xvfb-run
```

Para comparar com a V1 no visualizador, `inject_clips.py --v1-prefix V1/` junta os clips V1 com o prefixo `V1/`. Esse
GLB é só para o visualizador, nunca para o jogo.

**Na integração, depois da aprovação:**
- repor o esqueleto (`reset_bone_poses`) ao trocar de clip, ou manter as pistas completas da V1.1;
- kit por clip, como em `validate.gd` `_kit`: sem armas em `LH_idle`, `LH_walk` e `LH_run`; lança e caetra em
  `LH_idle_spear`; falcata e caetra no resto;
- morphs de pega só na mão que segura;
- encaixes de `sockets.gd`: `falcata`; `caetra_carry` nos clips descontraídos e `caetra` nos de combate, com a troca
  interpolada durante a mistura (diferem 90°).
