# Lusitanian Heavy V1.3 — pega anatómica da lança, estocadas legíveis e capacete histórico

| | |
|---|---|
| Estado | **à espera de aprovação visual**; não integrado no jogo |
| Especificação | `design/quick-specs/lusitanian-heavy-lanceiro-2026-12-12.md` (secção V1.3) |
| Base | GLB V1 (`9069f929…`). Malha, pele, rig, morphs e texturas sem alterações. V1, V1.1 e V1.2 ficam intactas |
| Créditos Meshy | **20** (uma pré-visualização de capacete, rejeitada); a personagem não foi regenerada |
| Validação Godot 4.7.2 | **193/193**, 0 avisos (`validate.gd --helmet`, com o teste novo do pulso). A V1.2 no mesmo validador fica em 184/193 |
| Paridade three.js–Godot | 1704 poses de osso, erro ≤ 0,001 mm e ≤ 0,10° (`pose_parity.mjs`) |
| Recursos | repositório privado `sentinel-assets`, pasta `lusitanian_heavy_v1_3/`; manifesto público `data/lusitanian-heavy-v1.3-manifest.json` |

## 1. Diagnóstico

A única gravação anexada é a de 01:42 (V1.1-R1, ainda com falcata), já tratada na V1.1-R2 e na V1.2. A V1.2 foi
diagnosticada com medições próprias: o pulso decomposto em flexão/extensão, desvio radial/ulnar e
pronação/supinação, em cada fotograma de cada clip armado, com os dois lados.

| Problema na V1.2 | Medida | Origem |
|---|---|---|
| Pulso direito torcido na guarda, no bloqueio e nas duas estocadas | pronação 82–96° (limite anatómico 75°), desvio 40° | lança nivelada com a mão à altura do cinto: com a pega em martelo a haste sai do punho a cerca de 65° do antebraço, por isso o antebraço tem de rodar até ao fim do curso |
| Mão direita "partida" no repouso | desvio radial 40° (limite 15°) | lança vertical com a mão na anca |
| Antebraço a saltar na corrida defensiva | 43,5°/fotograma (limite 12°) | o solver da V1.2 (cone livre de 40° depois de 80° de rotação) escolhia soluções em lados opostos entre fotogramas |
| Pulso esquerdo no bloqueio | desvio ulnar 45°, 21,7°/fotograma | caetra resolvida sem custo de conforto |
| Pulso esquerdo 77–92° (pedido no brief) | já não existe | corrigido na V1.1-R2; confirmado: a guarda esquerda fica em 2,5° de torção |
| Estocada alta | a mesma pega por cima, só mais alta | sem distinção mecânica entre alta e baixa |

O teste da V1.2 ("pulso da arma ≤ 60°") passava com tudo isto: media um ângulo único, que esconde a pronação
e o desvio radial. Comparação com soluções anteriores do projeto:
- M4.2E.2-HOTFIX: só o ângulo entre o antebraço e a haste alivia o pulso; rodar a mão sobre a haste não alivia;
- Roman Light V1.1: braço transportado a partir da primeira pose da guarda (`carry_right`).

## 2. Correções da animação

**Solver anatómico (`cook_v13.gd`, `_anat_hand`).**
- Procura em grelha a rotação, a flexão e o desvio da mão, primeiro grossa e depois fina.
- Custo = erro de pontaria² + conforto por eixo + continuidade com o fotograma anterior.
- Limites de trabalho:

  | Eixo | Limite |
  |---|---|
  | Rotação | 70° |
  | Flexão | 40° |
  | Desvio ulnar | 28° |
  | Desvio radial | 12° |

- O cotovelo é escolhido entre 48 candidatos, pela direção desejada e pelo cotovelo anterior.
- Os loops são resolvidos em duas passagens: as costuras eram de 17° e 23°.

**Posições novas**, cada uma medida com o modo `EXPLORE` (a mão numa grelha, menor custo do pulso):

| Clip | Antes | V1.3 |
|---|---|---|
| Repouso | mão na anca, lança vertical | mão na barriga, lança 17° à frente |
| Marcha | mão no cinto | braço quase pendente, lança arrastada à anca, ponta 15° acima |
| Guarda | mão no cinto, ponta nivelada, braço quase esticado (V1.3-A: cotovelo 16–25°) | **guarda baixa clássica**: mão ao lado da anca, cotovelo dobrado, ponta 30° acima e 3° para fora, à cara do adversário |
| Estocada baixa | pega por cima, pronação 93° | puxa 16 cm atrás com o peito 15° para trás, depois anca 12 cm à frente, tronco 18°, braço a esticar (cotovelo até 16°), ponta de 30° para 12° |
| Estocada alta | a baixa mais alta | **estocada ascendente**: a mão desce e recua, depois sobe 42 cm à frente até ao cinto com a ponta a 22°, passo de 10 cm (cotovelo até 30°). Uma estocada nivelada a partir do peito exige 70° de rotação; acima do ombro exige trocar de pega |

O ataque começa e acaba na pose local da guarda, retirada da primeira imagem do próprio clip da guarda.

**Pulsos na V1.3 (cozinhado):**

| Clip | Lado | Rotação | Desvio | Erro de pontaria |
|---|---|---|---|---|
| Guarda | direito | 2° | 12° | ≤ 2,2° |
| Estocada baixa | direito | −18..2° | 2..21° | ≤ 2,9° |
| Estocada alta | direito | −10..2° | 0..28° | ≤ 3,6° |
| Corrida defensiva | direito | −8..2° | −5..28° | ≤ 10,5° |
| Bloqueio | esquerdo | −2..2° | 21..28° | ≤ 3,8° |

A corrida defensiva cede até 10,5° de pontaria à lança, em vez de forçar o pulso.

**Revisões que mudaram o resultado:**
- technical-artist (renders, antes da V1.3-B), três pontos:
  - "a guarda lê-se como transporte" — braço esticado, medido: cotovelo 16–25°;
  - preparação das estocadas pequena demais;
  - estocadas sem extensão do braço.

  A V1.3-A ficou guardada como ponto de restauro. A V1.3-B dobra o cotovelo, sobe a ponta para 30° e alonga as
  estocadas.
- O modo `EXPLORE` mostrou porque é que a primeira tentativa falhou: uma estocada com a ponta nivelada só é
  confortável com a mão à altura da anca e o braço esticado. À altura do peito o antebraço roda até ao fim do curso.

## 3. Capacete

**Escolha: bronze da família Montefortino, despojado.** Calote batida, botão fundido no topo, rebordo em corda e
guarda-nuca curta, sem penacho nem paragnátides.

**Justificação histórica.**
- Estrabão III, 3, 6 (Loeb): "a maioria usa couraças de linho; alguns cotas de malha e capacetes de três cristas,
  os outros capacetes de nervos". Por isso o capacete de nervo da V1.2 era o capacete comum. Um guerreiro de elite
  tem um capacete metálico.
- Capacete Montefortino de Tomar, em território lusitano (Museu de Angra do Heroísmo, MAHR9279, c. 22 × 19,3 ×
  18,7 cm).
- Capacete de ferro de Calaceite, tipo Montefortino sem paragnátides, séculos III–II a.C.
- García-Mauriño 1993 (*Complutum* 4) e Quesada 2002–03: o Montefortino é o capacete metálico mais comum na
  Hispânia dos séculos III–II a.C., muitas vezes encontrado sem paragnátides.
- Alternativas rejeitadas:
  - hispano-calcídico (Graells, Lorrio e Quesada 2014): sobretudo celtibérico;
  - capacetes de crista e espigão de Castelo de Neiva e Lanhoso: galaicos;
  - imperial ou gálea: romanos e posteriores.

  As "três cristas" de Estrabão ficam como variante possível, sem modelo arqueológico seguro.
- Correção de um erro anterior: Lesenho tem estátuas de guerreiros, não capacetes. Polibio 6.23 não foi verificado
  e não sustenta nada aqui.

**Meshy (20 créditos).**
- Uma pré-visualização texto-para-3D, tarefa `01a26b79-…`; saldo 1041 → 1021.
- Resultado: calote em ovo, com botão e rebites, mas com busto modelado por baixo, maciça e sem guarda-nuca.
- O refinamento (≥ 10 créditos) não foi feito. A pré-visualização fica guardada no repositório privado como
  registo (`rejected/`).

**Modelo final, procedural (`build_helmet_v13.gd`, determinista, 0 créditos).**
- Encaixe: o elipsoide mais pequeno que contém os vértices da cabeça e do cabelo 6 mm por dentro (o forro), com
  um ápice mínimo.
- Material: bronze martelado com oxidação e pátina, de sementes fixas.
- Mudanças pedidas pelo art-director (revisão real, "APPROVE WITH CHANGES"):

  | Pedido | Feito |
  |---|---|
  | Guarda-nuca horizontal "como uma aba" | 1,8 cm, a descer cerca de 30°, só nos 120° de trás |
  | Botão pequeno | botão fundido de 2 × 2,5 cm sobre colar |
  | Bronze "dourado" | mais escuro e baço, com pátina nas cavidades |
  | 15% largo demais | forro de 8 para 6 mm |

- Dimensões finais: 24,1 × 21,0 × 20,1 cm. Altura/largura 0,96 (Tomar 0,97). 32 544 triângulos.
- Não foi feito:
  - **inclinar a calote 8° para trás** (o rebordo já desce 4,3 cm da testa à nuca);
  - **subir o ápice para 13,5–14 cm**: o teste de folga da coroa (≤ 25 mm) não deixa, e não foi enfraquecido;
  - **ogiva**: só é possível subindo o ápice.
- Integração:
  - nenhum vértice da cabeça atravessa o capacete em nenhum fotograma de nenhum clip: o mais próximo fica 6,9 mm
    por dentro (404 fotogramas);
  - coroa 23,9 mm;
  - pele em repouso 0,07 mm;
  - visto em repouso, marcha, corrida, corrida defensiva, guarda, bloqueio e nas duas estocadas
    (`review/helmet/helmet_in_clips.jpg`);
  - a barba fica livre e o cabelo da nuca aparece por baixo do rebordo, como deve.
- Asset modular: GLB próprio, preso ao osso `Head` com `sockets.gd helmet()` (identidade), como o da V1.2. O
  capacete de nervo continua disponível.

## 4. Validação

`validate.gd`, modo V1.2/V1.3. Os testes anteriores mantêm os mesmos limites. Mudanças:
- **novo, pulsos anatómicos.** Os limites foram fixados antes de cozinhar e não foram alterados depois:

  | Movimento | Limite |
  |---|---|
  | Flexão | 50° |
  | Extensão | 45° |
  | Desvio ulnar | 32° |
  | Desvio radial | 15° |
  | Pronação | 75° |
  | Supinação | 80° |
  | Variação por fotograma | 12° |

  Cobre os dois pulsos em todos os clips armados, a 30 fps.
- **corrigido, capacete.** O `TriangleMesh` do Godot descarta triângulos com determinante < 1e-5. Os triângulos
  pequenos perto do topo da calote deixavam um cone cego de cerca de 13°, e a folga da coroa lia-se como 10¹² mm.
  Há agora uma interseção exata (Möller–Trumbore) na região do topo como reserva. O capacete da V1.2 passa a ser
  testado em 145 de 147 vértices (antes 140) e continua a passar, com coroa 15,7 mm.

Resultados:
- V1.3: **193/193**, 0 avisos.
- V1.2 no mesmo validador: 184/193. Falham os 9 pulsos descritos na secção 1, o que confirma que o teste deteta o
  defeito.
- V1.3-A (ponto de restauro): também 193/193, mas reprovada visualmente (guarda de braço esticado). **Passar nos
  testes não aprovou nada.**
- Cozinhado e capacete deterministas: duas execuções dão o mesmo SHA-256 (clips, GLB e capacete).
- **Paridade three.js–Godot.**
  - `dump_pose.gd` guarda a posição e a rotação de 12 ossos a cada 0,1 s de cada clip.
  - `pose_parity.mjs` reproduz o mesmo GLB com o three.js r160 e o `AnimationMixer` do visualizador.
  - Resultado: 11/11 clips, ≤ 0,001 mm e ≤ 0,10°.
  - Visto a falhar: uma primeira versão do dump corria antes de a árvore arrancar e gravava a pose de repouso. O
    teste apanhou-o (erros até 1 m), e o dump verifica agora que as poses mudam.
- Revisão visual:
  - 23 GIF e 48 grandes planos, aos 1,1 m das mãos, nos dois lados, em todos os momentos-chave das duas versões;
  - comparações V1.2 | V1.3 das duas estocadas, da marcha armada, da corrida defensiva e da corrida;
  - capacete antigo e novo em frente, perfil, costas, três quartos e numa volta completa (`review/`, repositório
    privado).

## 5. O que não foi validado ou continua limitado

- **Integração no jogo:** não feita, por regra, antes da aprovação.
- **Dedos:** amarrotam-se um pouco nas estocadas. O morph `Grip_Right` é da V1 e não foi tocado (a malha está
  fora do âmbito).
- **Ombros e peito:** quase parados nas estocadas, para além da rotação do tronco. O ombro esquerdo mantém um
  ângulo fixo na guarda e no ataque.
- **Bloqueio:** o braço da lança fica parado. A preparação das estocadas continua curta, 12–16 cm (P1 do
  technical-artist).
- **Pés:** deslizam nos clips V1 no lugar (`LH_walk`/`LH_run`, mediana 1,5 e 5,2 m/s). É esperado em locomoção
  sem deslocação da raiz. O jogo move a raiz, e só a integração o resolve.
- **Capacete:** ápice e inclinação conforme a secção 3. Ainda cerca de 1–2 cm maior do que o de Tomar, por causa
  do volume do cabelo. Sem francalete (não modelado). Ajustado só a esta cabeça.
- **Visualizador:** o 3D não pôde ser verificado no emulador (WebGL desligado). A paridade de poses foi
  verificada em Node.
- Troca do encaixe da caetra entre transporte e combate: só na integração, como na V1.2.

## 6. Ficheiros, restauro e reconstrução

| Ficheiro | Papel |
|---|---|
| `tools/lusitanian_heavy/godot/cook_v13.gd` | clips V1.3. `cook_v12.gd` fica intacto. `EXPLORE=<clip>:<posição>[:dir]` (com `EXPLORE_C`, `EXPLORE_ALL`) mede a grelha da mão |
| `tools/lusitanian_heavy/godot/build_helmet_v13.gd` | capacete Montefortino. `build_helmet.gd` (nervo, V1.2) fica intacto |
| `tools/lusitanian_heavy/godot/validate.gd` | teste dos pulsos, reserva exata no topo do capacete; `ARM_TRACE` imprime `wrist [flex, ulnar, pron]` |
| `tools/lusitanian_heavy/godot/dump_pose.gd`, `tools/lusitanian_heavy/pose_parity.mjs` | paridade three.js–Godot |
| `tools/lusitanian_heavy/review_v13.py` | GIF, comparações, grandes planos e vistas do capacete |
| `tools/lusitanian_heavy/package_assets.py --v13`, `restore_assets.py` | repositório privado e verificação (V1 a V1.3) |
| `.claude/agents/character-animation-specialist.md` | conhecimento reutilizável desta série (agente novo) |

```sh
python tools/lusitanian_heavy/restore_assets.py   # V1, V1.1, V1.2 e V1.3: tamanho e SHA-256 de cada ficheiro
V1=$PWD/local/sentinel-assets/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
G="godot --headless --path $PWD/tools/lusitanian_heavy/godot"
$G -s cook_v13.gd -- --glb $V1 --out $PWD/clips_v13.json
python tools/lusitanian_heavy/inject_clips.py $V1 clips_v13.json lusitanian_heavy_v1_3.glb --keep LH_walk LH_run
$G -s build_helmet_v13.gd -- --glb $V1 --out $PWD/lusitanian_helmet_v1_3.glb
$G -s validate.gd -- --glb $PWD/lusitanian_heavy_v1_3.glb --kit $PWD/../assets/kit/models --ref $V1 \
  --helmet $PWD/lusitanian_helmet_v1_3.glb --report $PWD/report.json   # 193/193
$G -s dump_pose.gd -- --glb $PWD/lusitanian_heavy_v1_3.glb --out $PWD/poses.json
node tools/lusitanian_heavy/pose_parity.mjs lusitanian_heavy_v1_3.glb poses.json <pasta com three.module.js e GLTFLoader.js>
GODOT=godot python tools/lusitanian_heavy/review_v13.py <v1.2 glb> <capacete v1.2> lusitanian_heavy_v1_3.glb lusitanian_helmet_v1_3.glb review/
```

Os caminhos passados ao Godot com `--path` têm de ser absolutos, incluindo `--report` (um caminho relativo é lido a
partir de `--path`; o validador agora sai com erro em vez de ficar parado).

Recursos: `AntonioSCosta/sentinel-assets` (privado, LFS), commit `15424cb`, pasta `lusitanian_heavy_v1_3/` (81
ficheiros, 44,5 MB, SHA-256 em `MANIFEST.json` e em `data/lusitanian-heavy-v1.3-manifest.json`).

**Pontos de restauro.**
- V1.2: os ficheiros e a pasta privada `lusitanian_heavy_v1_2/` não mudam.
- V1.3-A: guarda de braço esticado e capacete de forro de 8 mm. Está nos valores documentados nos comentários de
  `cook_v13.gd` e `build_helmet_v13.gd` ("V1.3-A"), e não foi publicada como recurso.

**Na integração, depois da aprovação:** as regras da V1.2 (repor o esqueleto ao trocar de clip, kit por clip,
encaixes de `sockets.gd`, morphs de pega só na mão que segura), com o capacete `lusitanian_helmet_v1_3.glb` no osso
`Head`.
