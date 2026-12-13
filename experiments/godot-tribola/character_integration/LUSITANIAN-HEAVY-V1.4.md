# Lusitanian Heavy V1.4 — estocadas com peso, golpe por cima, ombros abertos e couraça de discos

| | |
|---|---|
| Estado | **à espera de aprovação visual**; não integrado no jogo |
| Pedido | "ataques de lança muito mansos", ataque overhead de lança com referências, armadura de metal circular histórica, ombros encolhidos para dentro e para a frente, braço a passar a caetra na marcha |
| Base | GLB V1 (`9069f929…`). Malha, pele, rig, morphs e texturas sem alterações. V1 a V1.3 ficam intactas (`cook_v13.gd` e `build_helmet_v13.gd` não mudam) |
| Créditos Meshy | **0** |
| Validação Godot 4.7.2 | **260/260**, 0 avisos, com a couraça (`validate.gd --helmet --armor`); 258/258 sem ela. A V1.3 no mesmo validador fica em 199/209 |
| Paridade three.js–Godot | 2052 poses de osso em 13 clips, ≤ 0,001 mm e ≤ 0,105° (`pose_parity.mjs`) |
| Recursos | repositório privado `sentinel-assets`, pasta `lusitanian_heavy_v1_4/`; manifesto público `data/lusitanian-heavy-v1.4-manifest.json` |

## 1. Diagnóstico

Medido na V1.3 com os testes novos da secção 4, escritos e vistos a falhar antes de cozinhar:

| Pedido | Medido na V1.3 |
|---|---|
| Estocadas "muito mansas" | a mão recua 16 cm e avança 40 cm em 0,18 s; sem passo; o tronco roda 18° |
| Estocada por cima | não existia |
| Ombros encolhidos para dentro e para a frente | clavícula para a frente na guarda (+7°/+11°), no bloqueio (+12°) e na estocada direita (+20°); ombros até 2,1 cm mais estreitos do que em repouso. Falha em 7 clips |
| Braço através da caetra na marcha | pele do antebraço através da caetra em todos os fotogramas: repouso 2 cm, marcha 7,7 cm, corrida 2,1 cm. Falha em 3 clips. Origem: o encaixe de transporte põe o pulso 1,5 cm atrás da face de trás da caetra; nenhum ângulo do antebraço o resolve |
| Armadura de metal circular | não existia |

## 2. Correções da animação (`cook_v14.gd`)

**Estocadas.** Recuo de 24 cm com o peso atrás e o tronco 24° para trás. Golpe em 0,14 s com um passo de 25 cm,
as ancas 20 cm à frente e 5 cm abaixo, o tronco 30° para dentro e 10° inclinado e o ombro direito à frente. A mão
avança 62 cm. Depois do golpe o peso volta depressa (chaves de recuperação das ancas e da mão), para que uma
estocada interrompida a meio não faça deslizar as ancas.

| Clip | Duração | Preparação | Golpe | Seguimento | Recuperação |
|---|---|---|---|---|---|
| `LH_attack` (baixa) | 0,95 s | 0–0,22 | 0,22–0,36 | 0,36–0,46 | 0,46–0,95 |
| `LH_attack_high` (ascendente) | 1,00 s | 0–0,24 | 0,24–0,39 | 0,39–0,49 | 0,49–1,00 |
| `LH_attack_over` (por cima) | 1,15 s | 0–0,24 | 0,24–0,40 | 0,40–0,52 | 0,52–1,15 |

**Estocada por cima (nova): `LH_guard_high` e `LH_attack_over`.**
- Referências: a pega por cima é a forma prática de estocar por cima de um escudo. A ponta desce sobre a cara, o
  pescoço ou o alto do peito, e o cotovelo sobe ao nível do ombro (fóruns de praticantes, myArmoury,
  romanarmytalk, worldhistory.org). Controla menos do que a pega por baixo, por isso aqui o alcance vem do passo e
  do corpo, não do braço esticado. Não há manual antigo de lança ibérica: são reconstruções modernas. Algumas
  páginas estavam bloqueadas pela rede desta sessão e só li os resumos de pesquisa.
- Guarda alta: a lança roda na mão para a pega por cima (encaixe `spear_over`, a ponta a sair do lado do dedo
  mínimo). A mão fica acima da cabeça, 31 cm para fora, e a ponta 17° para baixo, por cima do rebordo da caetra.
- Golpe: a preparação dura 0,24 s, com o tronco 18° para trás e a mão 12 cm atrás, 18 cm para fora e o cotovelo
  aberto. O golpe dura 0,16 s, com um passo de 26 cm, as ancas 20 cm à frente e o tronco 28° para dentro do golpe;
  a ponta desce até cerca de 25°.
- Correção visual: a primeira guarda alta passava nos testes com o cotovelo à frente do peito (adução −25°). Ficava
  fraca e batia na couraça. O cotovelo passou para fora (`pull` 3 na guarda e 6 no golpe).

**Ombros (`_open_shoulders`).** Em cada fotograma, cada clavícula que esteja à frente do limite roda para trás sobre
o eixo vertical do peito, e uma clavícula descaída sobe (`LIFT_MIN` −8°), com até 3 passagens. A caetra recua com o
ombro no golpe (z −0,05), e o bloqueio afasta-a 3 cm da lança.

| Clavícula para a frente | V1.3 | V1.4 |
|---|---|---|
| Guarda E/D | 6,6° / 11,3° | 1,0° / 0,9° |
| Bloqueio E/D | 12,3° / 11,3° | 2,0° / 0,9° |
| Estocada, direita | 19,8° | 13,2° (o ombro acompanha o golpe; limite 14°) |
| Marcha E/D | −2,0° / −5,3° | −7° / −7° |
| Estreitamento na guarda | 1,9 cm | 0 |

**Braço da caetra no transporte.** Encaixe novo `caetra_carry_v14` (`sockets.gd`): a caetra roda −25° sobre a pega,
e são os nós dos dedos, não o pulso, que encostam à caetra. O antebraço passa 15° atrás do plano
(`CARRY_BEHIND`). O encaixe `caetra_carry` da V1.3 não muda. Resultado: 0 fotogramas através, no repouso, na marcha
e na corrida.

## 3. Couraça de discos (opcional)

**Peça:** dois discos de bronze com 21 cm de diâmetro, ao peito e às costas, abaulados (1,4 cm), com três nervuras
em relevo, umbo pequeno e rebordo virado. Presos por correias de couro de 3,2 cm sobre os ombros e à volta dos
flancos. GLB à parte, rígido no osso `Spine2`, transformação identidade, como o capacete na cabeça. 29 856
triângulos, bronze com textura de ruído 512² e couro.

**Justificação histórica, com honestidade.**
- Discos-couraça ibéricos (kardiophylax): atestados do séc. VI ao III a.C., pouco mais de 50 conhecidos (Graells i
  Fabregat 2012). Exemplos: o peitoral de Aguilar de Anguita, séc. V–IV a.C. (Museu Arqueológico Nacional), e os
  guerreiros de Porcuna, que mostram discos.
- Políbio 6.23.14 chama kardiophylax ao peitoral de bronze dos romanos pobres: o mesmo tipo de peça.
- **Em 147 a.C. um disco destes seria uma peça antiga, de herança.** Estrabão III, 3, 6: a maioria dos lusitanos
  usava couraças de linho, poucos cota de malha. Para a elite lusitana desta época, a cota de malha é mais bem
  atestada. Por isso a couraça é opcional, e a cota de malha fica como alternativa.

**Construção (`build_armor_v14.gd`, determinista, 0 créditos).**
- O plano de cada disco é um ajuste por mínimos quadrados ao tronco em repouso.
- O disco é depois empurrado para fora até a face de dentro ficar a 6 mm (`LINER`) de todos os pontos do corpo em
  movimento: os vértices do tronco de todos os clips a 15 fps, no referencial de repouso do `Spine2` (`--anim`).
- As correias são polares sobre o centro de cada correia. O raio acompanha o corpo mais o forro.
- Grava ao lado um proxy analítico (`<couraça>.glb.json`: discos e correias) que o validador usa
  (`armor_proxy.gd`).
- Peito em (0,000, 1,343, 0,140) m, normal (0,005, 0,374, 0,928); costas em (0,001, 1,328, −0,204) m. Folga mínima
  ao corpo 6,0 mm.

## 4. Validação

Testes novos no `validate.gd`, escritos antes de cozinhar e vistos a falhar na V1.3 (10 falhas, 199/209):
- **ombros abertos:** clavícula para a frente ≤ +2° em combate, ≤ −6° no transporte, ≤ +14° no golpe;
  estreitamento < 1 cm (`_check_shoulders`);
- **braço da caetra:** nenhum vértice da pele do antebraço através da caetra, em cada fotograma dos clips de
  transporte (`_check_shield_arm`);
- **couraça** (só com `--armor`): nenhum vértice do tronco através dos discos ou das correias, e nenhum braço entre
  um disco e o peito, a 30 fps em todos os clips (`_check_armor`);
- **transições** novas: guarda ↔ guarda alta, guarda alta → golpe por cima e volta, guarda alta → bloqueio.

Resultados:
- V1.4: **260/260**, 0 avisos, com a couraça; 258/258 sem ela. Nenhum limite foi alargado.
- Couraça: 498 fotogramas; vértice do tronco mais próximo a 5,5 mm; 0 braços entre um disco e o peito.
- Pulsos dentro dos limites anatómicos da V1.3 em todos os clips. No golpe por cima, a extensão do pulso direito
  chega a 40° (limite 45°) e o desvio radial a 13° (limite 15°).
- Folgas da lança ≥ 3,7 cm.
- Determinismo: dois cozinhados e duas construções da couraça dão ficheiros iguais byte a byte.
- Paridade three.js–Godot: 2052 poses de osso, 13/13 clips, ≤ 0,001 mm e ≤ 0,105°.
- Revisão visual: cada pose vista no Godot; 13 GIF V1.4; 8 comparações V1.3 | V1.4 (estocadas, guarda, repouso,
  marcha e corrida); volta completa à couraça e a couraça nos clips (`review/`, repositório privado).
- Visualizador: visto num Chromium com o tamanho de um telemóvel (WebGL por software), sem erros na consola. Os
  botões da versão, da couraça e dos clips foram verificados.

**Passar nos testes não aprovou nada.** A primeira guarda alta passava e foi corrigida pelo que se via (secção 2).

## 5. O que não foi validado ou continua limitado

- **Integração no jogo:** não feita, por regra, antes da aprovação.
- **Couraça:** foi ajustada ao corpo em movimento. Por isso, em repouso, o disco do peito fica até cerca de 2 cm à
  frente do peito, e o das costas fica um pouco levantado na borda. Ajustada só a este corpo.
- **Braços contra as correias:** não são testados; passam por cima delas, como sobre a túnica.
- **Custo:** a couraça tem 29,9 mil triângulos e texturas 512², por isso precisa de LOD na integração.
- **Dedos:** amarrotam-se um pouco nas estocadas. É o morph de pega da V1, e a malha está fora do âmbito.
- **Pés:** deslizam nos clips V1 no lugar (marcha, corrida), o que é normal sem deslocação da raiz. Nas estocadas o
  pé da frente dá o passo e volta.
- **Visualizador:** não testado num telemóvel real.
- **Revisão:** sem agentes especialistas desta vez.
- **Encaixes:** a troca de encaixe da lança (`spear_diag` ↔ `spear_over`) e da caetra entre transporte e combate só
  se resolve na integração.

## 6. Ficheiros, restauro e reconstrução

| Ficheiro | Papel |
|---|---|
| `tools/lusitanian_heavy/godot/cook_v14.gd` | clips V1.4. `cook_v13.gd` fica intacto |
| `tools/lusitanian_heavy/godot/sockets.gd` | encaixes novos `spear_over` (pega por cima) e `caetra_carry_v14` (transporte, −25° sobre a pega) |
| `tools/lusitanian_heavy/godot/build_armor_v14.gd`, `armor_proxy.gd` | couraça de discos e o seu proxy analítico |
| `tools/lusitanian_heavy/godot/validate.gd` | testes de ombros, braço da caetra, couraça (`--armor`) e transições V1.4 |
| `tools/lusitanian_heavy/review_v14.py` | GIF, comparações V1.3 \| V1.4 e vistas da couraça |
| `tools/lusitanian_heavy/package_assets.py --v14`, `restore_assets.py` | repositório privado e verificação (V1 a V1.4) |

```sh
python tools/lusitanian_heavy/restore_assets.py   # V1 a V1.4: tamanho e SHA-256 de cada ficheiro
A=$PWD/local/sentinel-assets
V1=$A/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
HELM=$A/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb
G="godot --headless --path $PWD/tools/lusitanian_heavy/godot"
COOK_WRIST=1 $G -s cook_v14.gd -- --glb $V1 --out $PWD/clips_v14.json
python tools/lusitanian_heavy/inject_clips.py $V1 clips_v14.json lusitanian_heavy_v1_4.glb --keep LH_walk LH_run
$G -s build_armor_v14.gd -- --glb $V1 --anim $PWD/lusitanian_heavy_v1_4.glb --out $PWD/lusitanian_armor_v1_4.glb
$G -s validate.gd -- --glb $PWD/lusitanian_heavy_v1_4.glb --kit $PWD/../assets/kit/models --ref $V1 \
  --helmet $HELM --armor $PWD/lusitanian_armor_v1_4.glb --report $PWD/report.json   # 260/260
$G -s dump_pose.gd -- --glb $PWD/lusitanian_heavy_v1_4.glb --out $PWD/poses.json
node tools/lusitanian_heavy/pose_parity.mjs lusitanian_heavy_v1_4.glb poses.json <pasta com three.module.js e GLTFLoader.js>
GODOT=godot python tools/lusitanian_heavy/review_v14.py <v1.3 glb> lusitanian_heavy_v1_4.glb $HELM lusitanian_armor_v1_4.glb review/
```

Os caminhos passados ao Godot com `--path` têm de ser absolutos, incluindo `--report`. O capacete é o da V1.3, sem
alterações.

Recursos: `AntonioSCosta/sentinel-assets` (privado, LFS), commit `270f84d`, pasta `lusitanian_heavy_v1_4/` (30
ficheiros, 25,3 MB, SHA-256 em
`MANIFEST.json` e em `data/lusitanian-heavy-v1.4-manifest.json`).

**Pontos de restauro.** V1.3: os ficheiros, `cook_v13.gd`, o encaixe `caetra_carry` e a pasta privada
`lusitanian_heavy_v1_3/` não mudam.

**Na integração, depois da aprovação:** as regras da V1.3, mais estas:
- o encaixe da lança muda para `spear_over` em `LH_guard_high` e `LH_attack_over`; interpolar o encaixe durante a
  mistura;
- a caetra usa `caetra_carry_v14` nos clips de transporte;
- a couraça `lusitanian_armor_v1_4.glb` vai no osso `Spine2`, se for escolhida.
