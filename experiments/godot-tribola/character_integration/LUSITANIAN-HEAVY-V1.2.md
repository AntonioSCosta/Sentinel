# Lusitanian Heavy V1.2 — lanceiro com caetra e gorro de nervo

| | |
|---|---|
| Estado | **à espera de aprovação visual**; não integrado no jogo |
| Especificação | `design/quick-specs/lusitanian-heavy-lanceiro-2026-12-12.md` |
| Base | GLB V1 (`9069f929…`), sem alterações à malha, pele, rig, morphs ou texturas. V1 e V1.1 ficam intactas |
| Créditos Meshy | 0 |
| Validação Godot 4.7.2 | **177/177**, 0 avisos (`validate.gd --helmet`). No mesmo validador: V1.1 148/148 e V1 37/40 com 7 avisos, como antes |
| Recursos | repositório privado `sentinel-assets`, pasta `lusitanian_heavy_v1_2/` (38 ficheiros, 22,7 MB); manifesto público `data/lusitanian-heavy-v1.2-manifest.json` |

O guerreiro pesado passa a ser só lanceiro: lança na mão direita, caetra na esquerda, sem falcata. Tem duas
estocadas novas e um gorro de couro e nervo (Estrabão III, 3, 6). Os ombros e os braços dos dois lados são medidos
em cada fotograma de cada clip, com limites fixados antes de cozinhar.

## 1. Clips

| Clip | Conteúdo | Duração |
|---|---|---|
| `LH_idle`, `LH_walk`, `LH_run` | sem armas, iguais à V1.1 (marcha e corrida byte a byte da V1) | 2,5 / 1,03 / 0,63 s |
| `LH_idle_spear` | lança ao lado, conto junto ao pé (0,17 m do chão), caetra ao flanco | 2,5 s, loop |
| `LH_walk_armed` | lança na mão pendente à altura da anca, ponta à frente e 13–16° acima, conto atrás; caetra ao flanco | 1,03 s, loop |
| `LH_run_armed` | lança à anca, ponta 25–28° acima; caetra ao flanco | 0,63 s, loop |
| `LH_defrun` | lança pronta à anca; caetra ao peito | 0,63 s, loop |
| `LH_guard` | lança por baixo, mão à frente da anca direita, ponta ao adversário; caetra ao peito | 1,67 s, loop |
| `LH_block` | a caetra avança; a lança fica na guarda | 0,8 s |
| `LH_attack` | estocada baixa ao tronco | 0,9 s |
| `LH_attack_high` | estocada alta à cara, por cima da caetra | 1,0 s |

`LH_idle_falcata` sai. As fases das estocadas ficam em `clips_v12.json` (`attack_phases`), para o sistema de combate:

| Clip | Preparação | Golpe | Seguimento | Recuperação |
|---|---|---|---|---|
| `LH_attack` | 0–0,18 s | 0,18–0,36 s | 0,36–0,46 s | 0,46–0,9 s |
| `LH_attack_high` | 0–0,24 s | 0,24–0,42 s | 0,42–0,52 s | 0,52–1,0 s |

**Estocadas.** Partem da guarda e acabam nela (0,0° do primeiro fotograma da guarda). A mão recua 12–14 cm, o
tronco roda 8–10° para trás e depois 14–16° para a esquerda. A anca avança 6 cm e a mão segue a haste:
- baixa: 16 cm à frente, ponta até 12° acima, ao tronco;
- alta: a mão sobe 16 cm, ponta até 16° acima, à cara de um adversário a 1,3 m.

O cotovelo direito fica sempre dobrado (≥ 51° na baixa, ≥ 35° na alta). A clavícula avança até 27,6°: o ombro
acompanha a estocada.

**Pega da lança.** Por baixo, com o polegar para a ponta e a lança diagonal na palma (`sockets.gd` `spear_diag`, ponta
25° para os dedos). É a mesma pega em todos os clips: não há troca a meio. Uma estocada por cima com a mão invertida
obrigaria a encaixes animados e fica fora desta versão.

## 2. Capacete

Gorro de couro com duas tiras de nervo cruzadas na calote e uma tira no rebordo. Gerado por `build_helmet.gd` sobre a
própria cabeça da personagem:
- a superfície interior segue o vértice mais afastado da cabeça em cada direção (grelha 96 × 30), com 6 mm de folga;
- casco de 5 mm;
- rebordo acima das sobrancelhas, sobre as orelhas e mais baixo na nuca.

É um GLB à parte (equipamento modular), preso ao osso `Head` com transformação identidade (`sockets.gd` `helmet()`).
Tem dois materiais (couro e nervo) e texturas geradas com semente fixa, por isso o resultado é determinista (13 888
triângulos, 3,3 MB). As tiras são geometria própria: as cores de vértice eram ignoradas pelo carregamento de glTF
em tempo de execução do Godot.

| Medida (todos os 404 fotogramas dos 11 clips) | Resultado | Limite |
|---|---|---|
| Vértice da cabeça mais próximo da superfície interior | 5,4 mm por dentro | sem penetração |
| Folga na calote | 15,7 mm | ≤ 25 mm |
| Pele em repouso vs. malha (controlo do teste) | 0,07 mm | < 1 mm |

O teste lança raios do centro do capacete através de cada vértice da cabeça. Os 147 vértices só da cabeça são
testados em repouso, porque se movem com o capacete. Os 1109 que a cabeça partilha com o pescoço são testados com
pele calculada na CPU em cada fotograma. Controlo negativo: com o capacete reduzido 7%, o teste falha (2,4 mm através).

## 3. Ombros e braços

Limites fixados antes de cozinhar a V1.2, para os dois lados, em todos os clips com kit. São a referência dos clips
V1 de captura e a guarda Meshy da V1.1. A especificação foi corrigida para estas medidas, as que o validador usa.

| Medida | Limite | Referência |
|---|---|---|
| Elevação do braço (vs. eixo do tronco para baixo) | ≤ 95°; ≤ 110° em `LH_attack_high` | abaixo da elevação em que a pele Meshy do ombro dobra |
| Flexão do cotovelo | 5–150° | nem trancado, nem dobrado para lá do músculo |
| Abdução com o cotovelo dobrado > 45° ("asa de galinha") | ≤ 40° | clips V1: ≤ 36° |
| Elevação da clavícula | −25…+10° | clips V1: −13…+4°; guarda Meshy: −22° |
| Protração da clavícula | ≤ 30° | clips V1: ≤ 9,2°; guarda Meshy: 20,6°; uma estocada avança a omoplata |
| Antebraço, rolamento | < 25° descontraído, < 66° em combate | M4.2E.3, como na V1.1 |
| Pulso | ≤ 60° | como na V1.1 |

| Clip | Braço direito (lança) | Braço esquerdo (caetra) |
|---|---|---|
| `LH_idle_spear` | elev. 18,8°, cotovelo 68–70° | elev. 24,9°, cotovelo 27–30° |
| `LH_walk_armed` | elev. 30,4°, cotovelo 63–93° | elev. 29,4°, cotovelo 13–45° |
| `LH_run_armed` | elev. 20,8°, cotovelo 72–87° | elev. 46,1°, cotovelo 85–96° |
| `LH_defrun` | elev. 38,8°, cotovelo 59–83° | elev. 36,8°, cotovelo 86–112° |
| `LH_guard` | elev. 43,7°, cotovelo 48–57° | elev. 18,7°, cotovelo 123–127° |
| `LH_block` | elev. 42,8°, cotovelo 51° | elev. 34,1°, cotovelo 121–128° |
| `LH_attack` | elev. 53,7°, cotovelo 51–79°, protração 27,6° | cotovelo 112–130° |
| `LH_attack_high` | elev. 76,5°, cotovelo 35–95°, protração 27,6° | cotovelo 108–129° |

O antebraço direito chega aos 40° de rolamento e o pulso aos 40° na guarda, no bloqueio e nas estocadas. É o fim da
amplitude que o solucionador permite (`ARM_RANGE`), dentro dos limites do teste (< 66°, ≤ 60°). A pega por baixo
pede a mão voltada para cima.

## 4. O que os testes novos encontraram e o que mudou

Os testes de lança, ombro e capacete foram escritos depois de cozinhar a primeira versão. Na primeira passagem deram
164/177. As causas foram corrigidas no `cook_v12.gd`, sem mexer nos limites:

| Problema medido | Causa | Correção |
|---|---|---|
| Conto da lança dentro da anca direita na guarda, bloqueio, estocadas e corrida (até −0,12 m) | a ponta apontava para fora (para a direita), o conto vinha para trás do corpo | ponta apontada ao eixo do adversário: o conto passa ao lado da anca (folga 0,13–0,15 m na guarda e estocadas) |
| Haste a atravessar a caetra na guarda, bloqueio, estocadas e corrida defensiva (até 244 amostras) | caetra no meio do peito, haste junto ao rebordo direito | caetra 6 cm para a esquerda: 0 cruzamentos |
| Braço direito a girar 3 500 °/s a meio da estocada baixa | a mão pedida ficava fora do alcance; o braço trancava direito e o antebraço trocava de lado no limite do rolamento | golpe de 40 para 16 cm (a rotação do tronco e o passo da anca fazem o resto) e continuidade do rolamento no solucionador das estocadas: pico 337 °/s |
| Estocada baixa acabava a 3,9° da guarda | a janela de regresso à guarda estava em segundos absolutos (0,8–1,0 s) num clip de 0,9 s | janela relativa ao fim do clip: 0,0° |
| Estocada alta com a ponta a 24° (35 cm acima da cara) | direção pedida demasiado alta | direção ao nível da cara: 16° |
| Braço da caetra fechado a 140–146° na guarda, bloqueio e estocadas, com o bíceps visivelmente esmagado nos grandes planos | caetra demasiado perto do ombro | caetra 8 cm à frente: 108–130°; a corrida defensiva fica com a distância anterior (`defensive_run`), onde já estava natural |
| Conto a roçar a anca na corrida defensiva | haste junto ao corpo | mão 4 cm mais para fora |

## 5. Validação

`validate.gd` deteta a V1.2 pelo clip `LH_attack_high`. Corre todos os testes V1.1 que se aplicam, com os mesmos
limites, mais estes:
- ombros e braços (secção 3);
- lança livre do corpo e conto ≥ 0,03 m do chão em cada clip armado;
- ponta à frente na guarda (1,48 m à frente da mão);
- lança sem cruzar a caetra;
- as duas estocadas com os critérios do ataque V1.1: ≤ 1,2 s, acaba na guarda, anca, tronco ≤ 15°, torção ≤ 35°,
  cabeça no adversário;
- capacete (secção 2);
- transições da V1.2 (18 pares).

Resultados: 177/177, 0 avisos. `LH_walk` e `LH_run` são iguais à V1 (0,000°). As marchas armadas e a corrida
defensiva mantêm as pernas, o tronco e a cabeça da V1 (≤ 0,05°). O teste de cruzamento da lança com a caetra só corre na V1.2:
a lista de testes da V1.1 continua a mesma (148).

O cozinhado e o capacete são deterministas: duas execuções dão o mesmo SHA-256. Recozinhar a V1.1 com o
`cook_v11.gd` inalterado dá o GLB do manifesto V1.1, byte a byte.

**Revisão visual:**
- 10 GIF e 24 grandes planos, um de cada lado (caetra e lança) em cada clip, com a preparação, o golpe e a
  recuperação das duas estocadas (`review/`, repositório privado);
- ombros, mãos e capacete vistos em todos.

## 6. O que não foi validado

- Integração no jogo: não feita, por regra, antes da aprovação.
- Troca do encaixe da caetra entre transporte e combate (90° sobre a pega): só na integração.
- Capacete noutras personagens: ajustado só a esta cabeça.
- FootPlanner, Roman Heavy V2 e equipamento LUS-EQ, como na V1.1.

## 7. Ficheiros, restauro e reconstrução

| Ficheiro | Papel |
|---|---|
| `tools/lusitanian_heavy/godot/cook_v12.gd` | clips V1.2 (derivado de `cook_v11.gd`, que fica intacto) |
| `tools/lusitanian_heavy/godot/build_helmet.gd` | capacete |
| `tools/lusitanian_heavy/godot/sockets.gd` | `spear_diag`, `helmet`, `HELMET_CENTER` (os encaixes existentes não mudam) |
| `tools/lusitanian_heavy/godot/validate.gd` | modo V1.2 e `--helmet`; `ARM_PROBE`/`ARM_TRACE` imprimem as medidas do braço por clip ou por fotograma |
| `tools/lusitanian_heavy/review_v12.py` | GIF e grandes planos |
| `tools/lusitanian_heavy/package_assets.py --v12`, `restore_assets.py` | repositório privado e verificação |

```sh
python tools/lusitanian_heavy/restore_assets.py   # V1, V1.1 e V1.2: tamanho e SHA-256 de cada ficheiro
V1=local/sentinel-assets/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
godot --headless --path tools/lusitanian_heavy/godot -s cook_v12.gd -- --glb $V1 --out clips_v12.json
python tools/lusitanian_heavy/inject_clips.py $V1 clips_v12.json lusitanian_heavy_v1_2.glb --keep LH_walk LH_run
godot --headless --path tools/lusitanian_heavy/godot -s build_helmet.gd -- --glb $V1 --out lusitanian_helmet_v1_2.glb
godot --headless --path tools/lusitanian_heavy/godot -s validate.gd -- --glb lusitanian_heavy_v1_2.glb \
  --kit ../assets/kit/models --ref $V1 --helmet lusitanian_helmet_v1_2.glb --report report.json   # 177/177
GODOT=godot python tools/lusitanian_heavy/review_v12.py lusitanian_heavy_v1_2.glb lusitanian_helmet_v1_2.glb review/
```

Os caminhos passados ao Godot com `--path` têm de ser absolutos.

**Na integração, depois da aprovação:**
- repor o esqueleto (`reset_bone_poses`) ao trocar de clip;
- kit por clip, como em `validate.gd` `_kit`: sem armas em `LH_idle`, `LH_walk` e `LH_run`; lança e caetra no resto;
  capacete sempre;
- encaixes de `sockets.gd`: `spear_diag` na mão direita; `caetra_carry` nos clips descontraídos e `caetra` nos de
  combate, com a troca interpolada durante a mistura; `helmet` no osso `Head`;
- morphs de pega só na mão que segura.
