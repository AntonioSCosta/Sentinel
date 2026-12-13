# Sentinel · Character Integration Standard (v1, 2026-12-12)

Pipeline comum para as personagens de Tribola. Reúne as soluções que já foram medidas e testadas em quatro personagens, para que a próxima não volte a ser um protótipo isolado. Cada solução indica onde está o código, que prova existe e se passa a ser obrigatória.

| Personagem | Estado | Onde |
|---|---|---|
| **Roman Heavy V2** (M4.1F) | aprovada no executável M4.1F e usada pela UnitFactory no CP4 | `feature/tribola-character-integration` (`c5d22b8`), `M4.1-RECOVERY.md`, `M4.1B-POSTURE.md`, `M4.1C-ROMAN-POSTURE.md` |
| **Roman Light V1.1** (vélite) | aprovada a 2026-12-07 (`7e78d91`), 119/119 | `art/roman-light-v1`, `ROMAN-LIGHT-V1.1-ENCERRAMENTO.md` |
| **Lusitanian Light M4.2E.3** (lanceiro e espadeiro) | aprovada a 2026-12-07 (`419629d`), 7/7 regressões | `feature/tribola-m42e3-natural-posture`, `M4.2E.3-ENCERRAMENTO.md` |
| **Lusitanian Heavy V1.5** | **aprovação visual humana pendente**; 258/258 | `art/lusitanian-heavy-v1` (`6ed6414`), `LUSITANIAN-HEAVY-V1.5.md`, `LUSITANIAN-HEAVY-CHECKPOINT.md` |

Os ficheiros das outras branches foram lidos no estado de `origin/feature/tribola-cp5.1-integrated-combat` (`8833410`, que inclui a UnitFactory e a PresentationBridge). Nada fora desta branch foi alterado.

## 0. Decisão de arquitetura: cozinhar, não resolver em cada frame

Há duas maneiras comprovadas de pôr uma personagem equipada a mexer-se.

| | Resolução em runtime | Cozedura (bake) |
|---|---|---|
| Quem usa | Roman Heavy V2 (`equipped_pose.gd`, `legionary_posture.gd`), M4.2E.3 (`lusitanian_pose.gd`) | Lusitanian Heavy (`cook_v15.gd`), Roman Light (`Unit._cook_all`, uma vez por tipo) |
| Custo medido | cerca de **1 ms de CPU por figura e por frame** (`unit_presentation.gd`, `POSE_LOD`) | **27–40 µs** por figura e por frame (exemplo isolado, headless, sem skinning) |
| Terreno | resolve o escudo e a lança contra o chão real (com teto `GROUND_CAP`) | o clip não conhece o terreno; os pés precisam de IK à parte |
| Validação | testes a 60 Hz sobre o demo | validador sobre o GLB final; o mesmo GLB corre em Godot e em three.js (paridade ≤ 0,001 mm) |

**Norma:** as personagens novas cozinham braços, pegas, transporte do escudo e ataques nos clips do GLB. Em runtime ficam só o IK dos pés e uma correção ao terreno, quando a cena o pedir. Os corpos já aprovados com IK em runtime não se reescrevem: continuam atrás do LOD de pose da `UnitPresentation`.

## 1. Pipeline comum (ordem e ferramentas)

| # | Etapa | Ferramenta comprovada | Obrigatória |
|---|---|---|---|
| 1 | Modelo base (Meshy ou próprio), remesh para cerca de 19 k triângulos | Meshy remesh; `decimate_velite.py` (IoU da silhueta 0,98) | sim |
| 2 | Rig de 28 ossos, pose T, metros | `convert_velite_rig.py` (RL), `tools/lusitanian_heavy/convert_rig.py` (LH) | sim |
| 3 | Pesos: elmo e cabeça a 100 % `Head`, mangas em rampa de 12 cm, gola ≤ 25 % | `fix_head_weights.py`, `fix_sleeves.py`, `fix_collar.py` (RL, local) | sim, com limiares revistos por personagem |
| 4 | Morphs de pega `Grip_Left` / `Grip_Right` | `build_velite_grip_curl.py` (no Git) | sim |
| 5 | Proporções (opcional): braços, mãos, massa | `tools/lusitanian_heavy/reshape_v15.py` | quando a direção de arte pedir |
| 6 | Clips: biblioteca e retarget, depois cozedura dos estados equipados | `retarget.py` (RL), `cook_v15.gd` (LH) | sim |
| 7 | Injeção dos clips no GLB | `tools/lusitanian_heavy/inject_clips.py` | sim (personagens cozinhadas) |
| 8 | Validação automática | `tools/lusitanian_heavy/godot/validate.gd` | sim, sem enfraquecer limites |
| 9 | Paridade three.js e Godot | `dump_pose.gd` + `pose_parity.mjs` | sim, para o visualizador |
| 10 | Revisão visual humana (telemóvel) | visualizador base64 (secção 15) | **bloqueante** |
| 11 | Persistência privada com SHA-256 e restauro | `package_assets.py`, `restore_assets.py` | sim |
| 12 | Contrato de integração gerado | `export_contract.gd` → `data/<unit>-integration.json` | sim |

## 2. Rig de 28 ossos — **comum, comprovado (4/4)**

- **Convenção:** nomes Mixamo `mixamorig:*` no GLB e `mixamorig_*` no Godot (o importador troca `:` por `_`), pose T, metros, personagem virada para +Z, esquerda em +X, `Armature` com transformação identidade. Os 28 ossos, lidos do GLB do LH V1.5: Hips, Spine, Spine1, Spine2, Neck, Head, HeadFront, HeadTop_End; e para Left e Right: Shoulder, Arm, ForeArm, Hand, HandMiddle4, UpLeg, Leg, Foot, ToeBase, Toe_End. Os dedos são um só osso terminal (`HandMiddle4`): a mão fecha pelo morph de pega, não por ossos.
- **Prova:** o RL foi reconstruído a partir do auto-rig Meshy (24 ossos, pose A, cm) com erro de direção < 2e-5 e diferença de rest ≤ 0,04° em relação ao Heavy. As bibliotecas do Heavy servem sem retarget. O LH usa a mesma convenção (`convert_rig.py`).
- **Atenção:** a anca de uma `.res` guarda-se em absoluto; escala-se pela razão das alturas de repouso. O `Spine2` do LH quase não tem peso: o peito é `Spine1` com as clavículas. Uma correção de postura no `Spine2` não se vê.

## 3. Animações e retargeting — **comum**

- **Retarget em espaço mundo** (RL): `R_alvo(t) = R_origem(t) · R_origem_rest⁻¹ · R_alvo_rest`. Comprovado em clips Meshy e Quaternius UAL (CC0).
- **Loops no sítio e one-shots com root motion**, pés à altura de repouso, velocidade de solo medida no pé apoiado (`_flatten_hips`, `_measure_loop`). No LH, a velocidade é medida pelo `export_contract.gd` no ponto de contacto (tornozelo ou planta, o que estiver mais perto do seu chão) em relação à raiz: marcha 1,47 m/s, corrida 5,25 m/s, deslocação da anca 0. A medição anterior (tornozelo contra a anca, 4,81 m/s) fazia a corrida deslizar 0,5 m/s; ver `LUSITANIAN-HEAVY-V1.5-INTEGRATION.md`.
- **Clips cozinhados no GLB** (LH): os estados equipados (`LH_guard`, os três ataques, `LH_block`, as marchas armadas) são gerados sobre clips de base e gravados no próprio GLB. Em runtime não há IK de braço.
- **Prefixo de unidade** nos nomes dos clips (`LH_*`) para nunca colidir com a biblioteca Tribola (`Idle`, `Walk`…), que é a da fachada.

## 4. Transporte de escudos — **comum: alvo no referencial do peito**

- **Padrão:** define-se onde o escudo deve estar (centro, orientação e inclinação no referencial do peito, parte do balanço do clip). O braço resolve-se a partir daí, com o cotovelo no círculo dos dois ossos onde o pulso dobra menos e metade da torção no antebraço.
  - RL `_carry_parma`: o principal ganho da V1.1.
  - Roman Heavy: alvo do scutum no peito, com o bordo superior abaixo da linha dos olhos.
  - LH: o mesmo padrão, cozinhado.
- **Caetra (comprovado em dois lusitanos):**
  - **Em combate,** a face aponta à ameaça e nunca cruza o corpo nem a lança.
  - **Em transporte,** a tábua fica nas costas da mão: socket `caetra_carry_v14`, rodado −25° à volta da pega. São os nós dos dedos, e não o pulso, que encostam ao escudo.
  - **M4.2E.3:** socket rodado +140° a partir da palma e nós dos dedos dentro do umbo, com a torção do antebraço reduzida de 104° para 0,5–21°.
- **Validação comum:**
  - folga escudo/corpo e arma/escudo por cápsulas (−1,5 cm);
  - braço do escudo atrás da tábua;
  - velocidade angular do escudo (falha a 448 °/s no 1.º cozinhado da V1.5).

## 5. Pega de armas — **comum: morph de punho e linha da pega**

- **Morph procedural** `Grip_Left` / `Grip_Right`: os dedos enrolam-se num cilindro sob a palma e o polegar passa por baixo. O script imprime a **linha da pega**, que é o encaixe, sem medições manuais. Funciona em qualquer topologia de mão; a transferência por dador amarrotava a mão.
- **Sockets em espaço modelo, na pose T** (`sockets.gd`): convertem-se para o osso com `pivot = rest_global(mão)⁻¹ · socket`.
- **Lança:**
  - `spear_diag`: a haste cruza a palma 25° em diagonal, como numa pega real.
  - `spear_over`: a mesma linha virada ponta-por-cabo, para a guarda alta e a estocada por cima.
- **Achado M4.2E.2-HOTFIX, confirmado no LH V1.3:** a única coisa que alivia o pulso numa pega de martelo é o ângulo entre o antebraço e a haste. Uma lança nivelada à cintura obriga a 80–95° de pronação. Solução: baixar a mão, fazer a estocada alta a subir (cerca de 22°) e encostar à barriga a lança em repouso.
- **Mãos remodeladas:** `grip_for(skel, side)` escala a pega à volta da articulação do ombro pela razão do antebraço. Sem isto, a lança flutua 5 cm fora do punho da V1.5.

## 6. IK — **comum em bake; em runtime só pés e terreno**

- **Braço** (RL, LH): dois ossos, cotovelo escolhido entre 48 candidatos pela direção de tração e pelo cotovelo anterior. O solver de conforto do LH (`_anat_hand`) faz uma grelha grossa e depois uma fina, com custo de pontaria, conforto por eixo e continuidade.
- **Alcance com proporções novas** (LH V1.5): `_in_reach` escala o alvo da mão à volta do ombro atual. O snapshot da guarda guarda posições sem escala (`_out_of_reach`), para os ângulos de V1.4 se manterem com braços a 90 %.
- **Pés** (RL): `FootPlanner` com `TwoBoneIK3D`.
  - O contacto é o calcanhar ou a planta, conforme o que estiver mais baixo.
  - O pé prende a < 3 cm e < 1,5 m/s, solta a 5 cm de subida ou 8 cm de atraso, e agarra em 0,04 s / larga em 0,12 s.
  - O deslize mediano fica em 0,02 / 0,11 / 0,12 m/s.
  - Em terreno, troca-se `floor_y` por um raycast.
- **Runtime em multidão:** LOD de pose por distância (`POSE_LOD` da `UnitPresentation`: a cada 1, 2, 4 ou 8 frames), já em uso.

## 7. Correção de posturas — **comum: no referencial do peito, antes do IK dos braços**

- Retração e elevação das clavículas, com uma pequena extensão torácica. O olhar na corrida é corrigido entre `Neck` e `Head` (M4.1C).
- Dobradiça anatómica do ombro projetada a partir do eixo de flexão na pose T: erro de 71–73° para 2,6°, mantendo 98,5–99,7 % do volume (M4.2E.3).
- Ombros abertos e clavículas ligeiramente atrás na guarda (LH V1.4, métricas `SHOULDER` do validador).
- **Proporções:** `reshape_v15.py` escala os membros radialmente à volta do eixo do osso e o tronco em x e z.
  - Normais pela inversa transposta; morphs esparsos com a parte linear; IBMs reconstruídos.
  - O autoteste exige erro de skin em repouso < 1e-5 e UV/pesos iguais byte a byte.
  - Emagrece por osso, não por músculo, e a textura pintada não muda.

## 8. Ataques compactos — **comum: clips com fases no manifesto**

- Cada ataque tem fases `windup / strike / follow / recover` gravadas no manifesto. LH: `LH_attack` 0,22 → 0,36 s em 0,95 s; `LH_attack_high` 0,24 → 0,39 s em 1,0 s; `LH_attack_over` 0,24 → 0,40 s em 1,15 s. O M4.2E.3 tem a janela `strike_phase()` entre 0,19 e 0,42.
- O ataque parte da guarda e regressa a ela usando a pose local do primeiro frame do clip de guarda, não uma resolução nova. Sem isto, o golpe começa e acaba cerca de 16° fora da guarda.
- As fases alimentam a tabela de tempos da CP5.1 (`combat-timings.json`, `hit_start_s` / `hit_end_s` / `total_s`). O contrato do LH traz uma proposta com o estado `clip_measured`.

## 9. Continuidade angular — **comum: verificações a 60 Hz**

- **Limites do pulso fixados pela anatomia antes de cozinhar, nunca relaxados depois:** flexão 50°, extensão 45°, desvio cubital 32°, desvio radial 15°, pronação 75°, supinação 80°, 12° por frame a 30 fps.
- **Juntas de loop:** resolver duas vezes, semeando a segunda passagem com o último frame. Uma só passagem deixava juntas de 17–23°; o critério de falha é a costura em graus (falhou com 15,7° no 1.º cozinhado da V1.5).
- **Saltos de roll do IK:** um corte da V1.1 chegou a 9146 °/s. A verificação de transições sozinha não o apanhou; é preciso medir a velocidade por clip.

## 10. Transições — **comum**

- Tempos de mistura por par, validados no LH (`blends_s` no contrato). Do repouso para o combate, 0,4 s; para a estocada, 0,15 s; para o bloqueio, 0,12 s.
- **Critério de salto:** nenhum osso roda mais depressa do que `max(1,25 × pico do próprio clip, 1500 °/s)`. Deslize da anca ≤ 0,12 m.
- **Mudança de marcha em fase** (RL): o contacto do pé de um clip passa para o mesmo contacto do seguinte.
- **Repor o esqueleto em cada frame antes de avaliar:** o Godot descarta faixas que só contêm a pose de repouso, e o clip anterior contamina esses ossos. É o mesmo princípio do jogo three.js (`63d684c`).
- **Sockets interpolados durante a mistura:** a pega da lança (`spear_diag` ↔ `spear_over`) e a da caetra (transporte ↔ combate). A volta da lança na troca de guarda mede 673 °/s no exemplo isolado.

## 11. Prevenção de interseções — **comum**

- Cápsulas por segmento contra o escudo e a arma, com tolerância de −1,5 cm (RL); raios de cobertura do escudo e contorno amostrado (Heavy); malha completa a +10 mm (M4.2E.3, 0 cruzamentos).
- LH: braço do escudo atrás da caetra, lança fora do corpo e da caetra, capacete por raios exatos (Möller–Trumbore de duas faces) e couraça por proxy JSON (V1.4).
- **Armadilha do Godot:** `TriangleMesh.intersect_ray` ignora triângulos com determinante < 1e-5, o que deixa um cone cego de cerca de 13° no topo de uma calote. Usar o teste exato como recurso; não alargar a tolerância.

## 12. Equipamento modular — **comum**

- **Montagem:** `BoneAttachment3D` (osso) → `pivot` → GLB do item. O pivot vem do socket.
- **Identificadores:** `ROM-EQ-00x` e `LUS-EQ-00x` (`equipment-manifest.json`, SHA-256 por GLB). Para o kit Tribola, `assets/kit/kit_manifest.json`, com origem na pega, +Z para a ponta e o escudo virado para +Z.
- **Visibilidade por clip, com os morphs de pega a acompanhar:** uma mão só fecha sobre o que segura (`kit_per_clip`).
- **Peças vestidas rígidas** (couraça V1.4 em `Spine2`, capacete em `Head`), com um proxy de colisão em JSON ao lado do GLB.

## 13. Capacetes — **comum**

- Constrói-se em espaço modelo na pose T. O socket no osso `Head` é a identidade em espaço modelo, e o pivot fica `rest_global(Head)⁻¹`.
- **Ajuste:**
  - elipsoide mínimo que contém a cabeça e o cabelo com folga de forro de 8 mm, mais um piso para o ápice;
  - verificar penetração em todos os frames e a folga da coroa (≤ 25 mm);
  - a pele em repouso não pode derivar.
- Pesos acima da articulação da cabeça a 100 % `Head` (RL). Cabelo recolhido sob o capacete (`art/modular-character-poc`).

## 14. Exportação para Godot — **comum**

- **Formato:** GLB com clips embebidos e morphs esparsos.
- **Godot 4.7.2:** o validador e o exemplo leem o GLB em runtime com `GLTFDocument`, sem importar nada. O jogo pode importar como `PackedScene`, e o corpo aceita os dois.
- **Recursos Meshy nunca no Git público:** ficam em `AntonioSCosta/sentinel-assets` (privado, Git LFS) e são restaurados para `character_integration/local/` com verificação SHA-256 (`restore_assets.py`, `stage_local.py`). No Git público só ficam manifestos, hashes, scripts e documentação.
- **Armadilhas:**
  - os testes correm com `--fixed-fps 60`;
  - o executável de release ignora `-s`; para testar o pack usar `--main-pack`;
  - `--path` e `--report` levam caminhos absolutos;
  - usar `preload` em vez de `class_name` nas ferramentas;
  - **o glTF não guarda o modo de loop**: todos os clips entram com `LOOP_NONE` e um loop para no último frame. O contrato declara `loop` por clip (`kind: loop` → `true`, one-shots → `false`) e o corpo aplica-o no `build` (`LOOP_LINEAR` ou `LOOP_NONE`). Nunca pôr loop em todos os clips. Encontrado no LH a 2026-12-13.

## 15. Visualização em three.js — **comum para revisão**

- Os GLB são servidos como módulos ES em base64 (`export default "<b64>"`), porque o servidor de artifacts não serve `.glb`. Usa-se `GLTFLoader` (three r160) e os mesmos sockets, com `grip_for` reescrito em JavaScript.
- **Paridade obrigatória:** `pose_parity.mjs` compara as poses ósseas de three.js com as do Godot. No LH V1.5: 2052 poses, ≤ 0,001 mm e ≤ 0,105°.
- O jogo three.js legado (`src/rig.js`, `src/moves.js`) é a origem dos princípios de camadas e reposição (`M4.1-RECOVERY.md`). Não partilha os modelos.

## 16. Integração em batalha — **comum: fachada da UnitFactory**

- **O que o `Agent` controla:** um corpo com `AnimationPlayer` "Anim" (clips vazios com os nomes, durações e loops da biblioteca Tribola), um `MeshInstance3D` "Skel/Body" e o meta `kit` com peças substitutas. Agent e PresentationBridge controlam o tempo, o alcance e o dano. O corpo só lê o clip da fachada e anima a personagem (`unit_presentation.gd`).
- **Fallback:** se a personagem aprovada não se construir (recursos privados ausentes ou modelo diferente do contrato), a `UnitFactory` usa o corpo legado. Deve contar por perfil, como pede a auditoria da Codex, e não só `approved/legacy`.
- **Cada personagem entrega um contrato gerado (`data/<unit>-integration.json`)** e um corpo isolado que o cumpre, com teste de aceitação. Exemplo de referência: `lh_example/` (secção 4 do contrato do LH).

## 17. Licenças — **comum**

| Origem | Regra |
|---|---|
| Meshy (Customer Output e Service Assets) | só em repositório privado; nunca publicar JSONs de tarefas (têm URLs assinados) |
| Quaternius (corpos, UAL1/UAL2) | CC0 |
| Kit militar Tribola (`assets/kit/`) | geometria procedural original do projeto |
| Capacete LH V1.3 | construído no projeto (Blender e Godot) a partir das medidas do LH; os renders são privados, como a personagem |

## 18. Critérios de aceitação de uma personagem nova

1. Rig de 28 ossos com a convenção da secção 2; o validador passa sem avisos.
2. Todos os clips com fases (ataques), loops sem costura, transições sem saltos e pulsos dentro dos limites anatómicos.
3. Paridade three.js e Godot ≤ 0,01 mm e ≤ 0,5°.
4. Manifesto com SHA-256 de cada ficheiro, publicação privada e restauro a partir de um checkout limpo verificado.
5. Contrato gerado e corpo isolado a passar o teste de aceitação. O teste mantém cada estado contínuo pelo menos dois ciclos e verifica que o leitor está em loop, que nenhum troço fica parado mais de 0,25 s, que cada loop fecha sem salto (último→primeiro frame ≤ 1,5× o maior passo interno, fim contra início < 12°) e que os one-shots não repetem.
6. **Aprovação visual humana registada**, antes de qualquer ligação à `UnitFactory`.

## 19. O que fica por padronizar (próximos passos, sem prazo)

- Extrair `Unit`, `Lean`, `FootPlanner` e `ThrownJavelin` de `roman_light_demo.gd` para scripts próprios. É a primeira tarefa de integração do vélite.
- Clips de reação ao golpe e de morte aprovados: nenhuma das quatro personagens os tem. O LH (experimental) reutiliza os clips UAL CC0 do projeto (`Death01`, `Hit_*`) com retarget em runtime; as outras três mantêm a queda rígida. Ver `LUSITANIAN-HEAVY-V1.5-INTEGRATION.md`.
- LODs de malha (cerca de 8 k e 2,5 k triângulos) e compressão VRAM para as multidões.
- IK de pés em terreno inclinado para as personagens cozinhadas.
