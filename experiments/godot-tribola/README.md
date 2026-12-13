# Tribola (protótipo Godot, experimental)

> **Playtest integrado no PC** · [Jogar a emboscada com CP5.1 e os modelos aprovados](PLAYTEST.md). As instruções das versões anteriores ficam abaixo.

Protótipo nativo em Godot 4.7.2 e GDScript do conceito Tribola (ver `DESIGN.md`). É independente do jogo no browser,
do simulador JS e de `experiments/godot-vau/`. Não é produção.

## Jogar a build Windows (T2.2)
Abre `builds/Tribola-T2.2.exe` com duplo clique. Não precisa de instalação. As builds anteriores ficam ao lado, como
checkpoints: `Tribola-T0.exe`, `Tribola-T0.1.exe`, `Tribola-T1.exe`, `Tribola-T1.1.exe`, `Tribola-T2.0.exe`,
`Tribola-T2V.exe`, `Tribola-T2V.1.exe` e `Tribola-T2.1a.exe`.
O T2V é o T2.0 mais **Viriato em terceira pessoa** (tecla V, ver «Estado T2V» no fim).

1. **Preparação:** arrasta cada bando (clica num soldado e arrasta) para o mato, a urze ou o granito. O nome do bando
   aparece esbatido enquanto está escondido. Enter põe a coluna em marcha.
2. **Emboscada:** a coluna romana desce a estrada com batedores à frente e a carroça. Escolhe um bando (1–3 ou clique)
   e dá ordens com o botão direito: no chão para mover (Shift a correr), num romano para atacar, numa **pedra solta**
   da encosta (anel dourado a pulsar; um clique também serve) para a soltar, na **carroça** para levar a carga. Espaço dá o sinal: todos atacam e os
   romanos apanhados de surpresa ficam desordenados.
3. **Carga:** por cima da carroça aparece o que ela leva e porque se pode ou não levar (em marcha, guardada por N
   romanos a menos de 5 m, livre, a carregar). Um fardo leva 2,5 s a tirar, sem romanos ao lado.
4. **Retirada:** R retira o bando escolhido por uma orla do campo. Os fardos só contam se saírem às costas.
5. T acelera (×1, ×2, ×3), P pausa, Enter repete, N nova semente.

Os romanos detetam bandos escondidos só muito perto, ouvem quem corre ou trabalha numa pedra, tocam a corneta,
param, cerram fileiras e atacam o que veem a menos de 32 m da estrada. Fogem quando perdem mais de metade dos homens
ou o centurião.

| Ação | Controlo |
|---|---|
| Escolher bando | 1–3 ou clique num soldado |
| Mover / atacar / soltar pedra / levar carga | botão direito no chão / num romano / numa pedra / na carroça |
| Sinal da emboscada | Espaço |
| Retirar o bando | R |
| Viriato em terceira pessoa / voltar à câmara tática | V (só na emboscada) |
| Preparar uma ordem para o sinal | Ctrl + botão direito (num romano, numa pedra, na carroça, no chão ou no próprio bando = ficar escondido); na preparação, basta o botão direito num romano, numa pedra ou na carroça |
| Cumprir já a ordem preparada do bando escolhido | G |
| Como Viriato: um bando cumpre a ordem preparada, ou ataca/vai para onde olhas | 1, 2, 3 |
| Andar / correr do bando escolhido | X |
| Como Viriato: bando cumpre a ordem a correr | Shift + 1, 2, 3 |
| Como Viriato: dardo (pontaria) / lançar / voltar à espada | Q / botão esquerdo / Q ou botão direito |
| Inclinar a câmara tática | C (antes Z/X) |
| Velocidade / pausa | T / P |
| Mover a câmara | arrastar com o botão esquerdo, ou WASD / setas (Shift mais depressa) |
| Câmara | arrastar com o botão esquerdo no chão, WASD; roda = zoom |
| Rodar e inclinar | arrastar com o botão direito, ou Q/E (rodar) e Z/X (inclinar), com inércia |
| Zoom (até ao nível do chão) | roda do rato |
| Comparar ambiente original / refinamento A1 | O |
| Comparar A1 / vegetação B1 | B |
| Variante de geometria da erva (A1) | F4 |
| Qualidade (baixa / média / alta) | F2 |
| Desempenho | F3 |
| Captura de ecrã (para a pasta de dados do utilizador) | F12 |
| Ajuda (controlos) / sair | H / Esc |

## Shell do jogo (Fase 1 — menu principal e pausa)

`scripts/game_shell.gd` é a camada de interface da demo comercial planejada (`feature/tribola-game-shell`): um `CanvasLayer`
com o menu principal e o menu de pausa.

- O jogo (`scripts/main.gd`) cria o shell no `_ready` e expõe a API que o shell usa: `start_ambush(p_seed)`,
  `set_paused(p)`, `is_paused()`.
- Menu principal: **Play** / **Quit**. **Play** arranca a emboscada com uma semente nova; **Quit** termina o jogo.
- Pause: **Escape** ou **P** abre/fecha. Botões: **Resume**, **Restart**, **Return to Main Menu**, **Quit**.
- **Restart**, **Return to Main Menu** e **Quit** pedem confirmação antes de abandonar uma partida em curso
  («Abandon the ambush?» / **Abandon** / **Cancel**). No fim da partida, o menu de pausa permite regressar sem confirmação.
- O shell não toca em combate, IA, navegação, terreno, câmara ou armadilhas: só lê o estado da shell e chama a API do jogo.
- Modos automatizados (`--autoplay`, `--kitview`, `--film`, `--headview`, `--t2v`, `--camtest`, `--telecheck`, `--t22check`,
  `--bench-only`, `--lodseq`, `--lod-hard`) arrancam direto no jogo (`set_automated(true)`); `--shots` também
  ignora o shell. O menu e a pausa não aparecem.
- Teste funcional: `Godot --headless --path experiments/godot-tribola --script res://tools/test_game_shell.gd`.
  Para capturas reais, omitir `--headless` e passar `-- --evidence=<pasta absoluta>`.

Fase 2 (não implementada): definições gráficas, resolução, modo de ecrã, volumes de master/ambiente/sons, sensibilidade
do rato, controlos e persistência de preferências.

## Desenvolvimento
- Abrir o projeto: `Godot_v4.7.2-stable_win64.exe --path experiments/godot-tribola`. Renderer Forward+.
- Capturas e benchmark: `Godot --path experiments/godot-tribola -- --shots=<pasta absoluta>`. Guarda as 6 vistas e
  um `perf.json` com p50, p95 e máximo por preset. Opções de perfil: `--bench-only` e `--hide=terrain,trees,…`.
- Comparação A1: `Godot --path experiments/godot-tribola -- --a1=<pasta absoluta>`. Guarda as seis vistas no
  ambiente original e na A1, as quatro variantes de erva e `a1.json` com frame times, draw calls, triângulos e
  objetos dos dois modos (vsync desligado, 1600x900, preset medium). Em jogo, `O` alterna os dois ambientes.
- Comparação B1: `Godot --path experiments/godot-tribola -- --b1=<pasta absoluta>`. Guarda as seis vistas na A1 e
  na B1 (vegetação refinada) e `b1.json` com frame times, draw calls, triângulos e objetos dos dois modos. Em jogo,
  `B` alterna A1↔B1 (B1 implica A1).
- Partida automática (evidência, objetivo e desempenho): `-- --autoplay=<pasta> [--seed=N]` joga uma emboscada só com
  as ordens do jogador (colocação, pedra, ataque à escolta, levar a carga, retirar), guarda capturas e
  `autoplay.json` (tempos por frame com tudo ativo, ordens dadas e resultado). Em `--headless` corre ×3 e imprime o
  estado de 5 em 5 s.
- Câmara tática nas encostas: `-- --camtest=<pasta>` (panorâmica, arrasto, zoom e rotação sobre as encostas e a
  falésia, a 10, 30 e 80 m; grava `camtest.json` com o maior salto por fotograma e a folga mínima sobre o terreno).
- Viriato com um bot (mesma entrada do rato e do teclado): `-- --t2v=<pasta> --t2v-mode=third|mixed [--until=<s>]`.
- Comportamento dos soldados: acrescentar `--aidiag` à partida automática ou ao bot conta, a cada 0,1 s de jogo,
  inversões bruscas, soldados parados a querer andar, trocas de alvo, aglomeração e ordens que oscilam (em `diag` no
  JSON, com os primeiros episódios e onde aconteceram).
- Antecipação e feedback do combate encenados: `-- --telecheck=<pasta>` (aviso, bloqueio, golpe).
- Elmos de perto: `-- --headview=<pasta>` (legionário, centurião, vélite e Viriato; de lado, de frente, a três
  quartos e de cima; em repouso, a andar e a golpear).
- Kit militar de perto: `-- --kitview=<pasta>` (os oito trajes em idle, walk, ataque e corrida, mais a coluna em marcha).
- Vídeos: `Godot --path . --write-movie <ficheiro.avi> --fixed-fps 30 -- --film=march` (ou `--film=melee`), sem HUD
  nem indicadores.
- Tropas e sons: `node tools/export-troops.mjs`, `node tools/gen-sfx.mjs` (precisa de `npm ci` na raiz).
- Teste das transições de LOD: `-- --shots=<pasta> --lodseq` (e `--lod-hard` para reproduzir a troca brusca do T0).
- Build Windows: `Godot --headless --path experiments/godot-tribola --export-release "Windows Desktop" builds/Tribola-T2.1a.exe`.
  Usa os modelos de exportação 4.7.2 na pasta normal do Godot (`%APPDATA%\Godot\export_templates\4.7.2.stable`).
  `builds/` não entra no Git.
- Recursos copiados de outras branches: `tools/import-assets.sh`. Som ambiente: `node tools/gen-ambience.mjs`.
  Origem e licenças: `ASSETS.md`.

## Estado T0.1 (revisão do ambiente)
Mudanças em relação ao T0, sem sistemas novos:
- **LOD das árvores:** as árvores e o mato trocam de LOD com um dithering opaco, por instância, dentro de uma banda
  (médio: 110–140 m para as árvores, 50–65 m para o mato). Os ramos já não aparecem de repente. O granito troca de
  forma brusca, com histerese de 8 m, porque os dois LOD têm a mesma silhueta.
- **Relevo:** a base da encosta é irregular, com domos e dorsos de granito (na encosta e no lado da urze, onde dão
  cobertura). O granito pintado fica só nas faces muito íngremes, com escorrências. Os blocos juntam-se em tors meio
  enterrados e assentes no declive, com blocos no sopé e calhaus na berma, e têm a cor do granito do terreno.
- **De perto:** grão e calhaus finos no chão até 30 m, e erva mais densa.
- **Câmara:** inércia na rotação, inclinação e deslocamento por teclado, zoom mais suave e inclinação em Z/X (o R fica
  livre para o T1).

Medido numa NVIDIA GTX 1060 6GB a 1600 × 900, sem vsync, na mesma órbita de 8 s:

| Preset | T0 p50 / p95 | T0.1 p50 / p95 |
|---|---|---|
| baixa | 8,3 / 8,7 ms | 9,3 / 10,0 ms |
| média | 11,9 / 13,4 ms | 14,3 / 15,3 ms |
| alta | 15,3 / 16,7 ms | 20,0 / 22,2 ms |

Transição de LOD com a vista fixa sobre um souto e só a distância do LOD a variar, em passos de 1 m (diferença média
entre frames, relativa à mediana): T0 com salto de 5,4× aos 70 m; T0.1 com máximo de 1,5×, igual ao ruído de fundo.

Nota: o bot de teste não é determinístico; a semente 2 deu 2 a 10 baixas lusitanas em cinco corridas, sempre com vitória e 2 fardos (variação do bot, não defeito da IA). Textos novos do jogo em inglês.

Evidência em `production/qa/evidence/godot-tribola/`: `t0/`, `t0.1/` (mesmas vistas), `t0.1/compare/` (T0 à
esquerda e T0.1 à direita) e `t0.1/lod-hard/` e `t0.1/lod-dither/` (`lodseq.json`). A build do T0 continua disponível
localmente em `builds/Tribola-T0.exe`, para comparação.

## Estado T1 (primeira emboscada)
Na partida automática, numa GTX 1060 a 1600 × 900, no preset médio, com 46 soldados animados, a pedra com física e o
som ativos: p50 de 13,0 ms e p95 de 17,2 ms. Resultado dessa partida, apenas como diagnóstico: 14 romanos mortos, 7
lusitanos mortos e 9 homens saídos. O bot não levou carga. Capturas em
`production/qa/evidence/godot-tribola/t1/`.

## Estado T1.1 (credibilidade visual e objetivo)
- **Orientação:** os modelos exportados olham para +Z (dedos dos pés à frente dos calcanhares, mão esquerda em +X),
  que já é a frente do agente. A meia volta `body.rotation.y = PI` do T1 punha-os a andar de costas; saiu.
- **Kit militar do Freebuff** (`art/tribola-military-kit` @ `6adc7db`, copiado para `assets/kit/`): falcata, lança e
  caetra nos lusitanos; gladius, pilum, scutum e montefortino nos romanos; o vélite mantém a parma e a pele de lobo do
  jogo tático e usa o pilum como dardo. As armas vão no `hand_r` (identidade; as espadas com os 28° da demo), os escudos
  no `hand_l` com a calibração `Idle_Shield` e o braço do escudo fica parado nessa pose (como na demo). O elmo foi
  recalibrado para a cabeça destas figuras (escala 1,1 e +0,03 m em vez de +0,02 m), porque a da demo é maior. O
  penacho do centurião passou para cima do elmo do kit. As peças de cada GLB juntam-se numa malha por material (até 14
  nós por peça) e as normais planas são calculadas (os GLB não as trazem); escudos e elmo trocam para LOD1 aos 26 m
  com 3 m de histerese.
- **Lança e pilum:** não há clip de ataque com haste. Quem leva lança ou pilum marcha com ela e deixa-a cair no chão
  ao chegar a 8 m do inimigo; luta com a falcata ou o gladius e os clips de espada. Nenhuma haste golpeia com um clip
  de espada. O vélite arremessa o pilum com o `OverhandThrow`.
- **Legibilidade:** nomes dos bandos em 2D, pequenos e de tamanho constante no ecrã; anéis de seleção visíveis por
  cima da erva; silhueta dos soldados vivos através das copas e do mato (dourada para os lusitanos, vermelha para os
  romanos), desligada nos vídeos.
- **Objetivo:** estado da carroça por cima dela e na linha de ajuda. Corrigidos três defeitos que impediam a vitória:
  os bandos atacavam em linha reta mesmo com a falésia no meio (agora seguem o caminho do mapa de navegação, em fila),
  quem pisava rocha bloqueada só se mexia de 2 em 2 s, e a retirada podia escolher uma orla sem caminho.

Resultado da partida automática, sem mudar regras (sementes 1–3, ver `production/qa/evidence/godot-tribola/t1.1/`):

| Semente | Fim | Fardos | Saíram | Baixas lusitanas | Romanos mortos | Duração |
|---|---|---|---|---|---|---|
| 1 | vitória | 2 | 17 de 18 | 1 | 10 de 28 | 4:06 |
| 2 | derrota | 0 | 5 de 18 | 13 | 22 de 28 | 4:59 |
| 3 | vitória | 2 | 17 de 18 | 1 | 10 de 28 | 4:10 |

Desempenho na GTX 1060, 1600 × 900, preset médio, 46 soldados com o kit, silhuetas, física e som: p50 de 15,2 ms e
p95 de 16,7 ms (duas medições iguais; uma terceira deu 20,4 / 26,7 ms com a máquina ocupada). O T1 media 13,0 / 17,2 ms.

## Estado T2.0 (polimento da experiência atual)
- **Pedras soltas que se explicam:** cada pedra tem um anel dourado a pulsar à volta (visível através do mato) e o
  nome «Pedra solta» por cima, mais forte quando a câmara se aproxima. Com o cursor por cima aparecem o percurso que
  vai fazer a rolar, tracejado no chão, e uma nota: quem a vai soltar e em quantos segundos, ou porque não se pode
  agora (preparação, nenhum bando, bando em retirada, só fundibulários livres). Um clique ou o botão direito na pedra
  chegam: se o bando escolhido não a pode mover (fundibulários), vai o bando de guerreiros mais próximo e a linha de
  aviso diz quem. Durante o esforço há uma barra por cima da pedra e o anel aperta-se; ao soltar, o percurso fica no
  chão enquanto ela rola.
- **Interface em três zonas:** o objetivo do momento numa linha no topo; os três bandos em cartões em baixo à esquerda
  (o escolhido maior, com contorno dourado, efetivo e estado); por cima deles, só as ordens que esse bando pode dar
  agora. A ajuda com os controlos passou para o H. O relógio ficou pequeno e o título saiu. Os textos sobre o cenário
  têm uma placa escura suave. A carroça mostra só a carga ao longe e o motivo completo com o cursor por cima ou quando
  um bando a vai buscar.
- **Elmos:** visto de perto, o montefortino tinha três defeitos: a cúpula era desenhada do avesso (via-se a cara
  através dela), o «botão» do kit ficava 0,19 m à frente da cara, à altura dos olhos (eixo trocado na exportação), e a
  aba cortava os olhos. Agora a cúpula é desenhada dos dois lados, o botão saiu (o remate do topo fica), a cúpula é 15 %
  mais baixa e assenta na testa, inclinada 6° para trás sobre a nuca, e a aba é um rebordo. O penacho do centurião é um
  arco que segue a cúpula de orelha a orelha, em vez de uma caixa a flutuar. Evidência em
  `production/qa/evidence/godot-tribola/t2.0/head0` (antes) e `head/` (depois).
- **Combate mais legível:** inimigos em contacto ficam a um comprimento de espada (1,2 m em vez de 1,0 m); cada homem
  toma um lado do adversário (esquerda, frente, direita) e, quando dois companheiros já estão sobre um romano, o
  terceiro procura outro a menos de 5 m. Dano, tempos e animações não mudaram.
- **Pequenos ajustes:** quando o bando escolhido cai todo ou sai do campo, passa a estar escolhido o seguinte. Depois
  de uma pedra cair, o objetivo passa a pedir o sinal.

Validação visual com partidas reais gravadas (Movie Maker, 30 fps, bot que só usa as ordens do jogador, incluindo o
cursor sobre a pedra e o clique com os fundibulários escolhidos), em `production/qa/evidence/godot-tribola/t2.0/`:
`frames-partida-1s/` (um fotograma por segundo da partida, nomes em segundos de vídeo), `frames-pedra-0.2s/` (a pedra a
descer a falésia pelo percurso tracejado), `pedra/` (cursor, esforço, queda), `autoplay-x1/` e `autoplay/` (duas
partidas gravadas em que os batedores encontraram os Lobos logo aos 24 s: derrota, ver nota abaixo), `head0/` e
`head/` (elmos antes e depois), `perf/`.

Resultado da partida automática headless, sem mudar regras:

| Semente | Fim | Fardos | Saíram | Baixas lusitanas | Romanos mortos | Duração |
|---|---|---|---|---|---|---|
| 1 | vitória | 2 | 17 de 18 | 1 | 11 de 28 | 4:10 |
| 2 | vitória | 2 | 15 de 18 | 3 | 11 de 28 | 4:02 |
| 3 | vitória | 2 | 18 de 18 | 0 | 11 de 28 | 4:09 |

Nas duas partidas gravadas em janela (semente 1), os batedores descobriram os Lobos escondidos aos 24 s, antes da pedra;
o bot deu o sinal cedo e perdeu os Lobos. É a deteção romana a variar com o passo de tempo, não o corpo a corpo: a
mesma semente em janela, sem gravar (semente 3, `perf/`), deu vitória com 2 fardos e 1 baixa.

Desempenho na GTX 1060, 1600 × 900, preset médio, partida inteira: p50 de 15,0 ms e p95 de 16,7 ms (T1.1: 15,2 /
16,7 ms).

## Estado T2V (Viriato na emboscada)
Protótipo pequeno para responder a uma pergunta: **é mais divertido viver a emboscada como Viriato do que comandá-la só
pela câmara tática?** Não é um sistema de combate definitivo: um golpe, uma guarda, sem combos.

**Como se joga.** Carrega em **V** durante a emboscada: a câmara passa para cima do ombro de Viriato e o rato fica
preso à vista. A simulação não pára nem muda: os Lobos acompanham-no um pouco à frente (para lutarem diante da câmara),
os outros bandos e os romanos continuam como no T2.0. V volta à câmara tática.

| Em terceira pessoa | |
|---|---|
| Andar / correr | WASD / Shift (os romanos ouvem quem corre) |
| Olhar | rato |
| Golpe | botão esquerdo; segurar carrega o golpe (×0,8 a ×1,6) e largar desfere-o; carga cheia dá o golpe por cima |
| Escudo | botão direito, segurado (bloqueia golpes de frente, ±75°) |
| Sinal da emboscada | Espaço |
| Outro bando ataca | 2 ou 3 para o escolher, C para o mandar atacar a unidade romana mais perto de Viriato |
| Câmara tática | V |

**Regras, em poucas linhas.**
- Os golpes têm preparação, golpe e recuperação, lidos dos clips de espada do jogo (`Sword_Regular_A/B`, `Sword_Attack`);
  acerta quem estiver a menos de 2,15 m e a ±70° da frente, e o golpe vira-se para o romano mais perto dentro dessa
  abertura. Cada acerto dá um recuo, um atordoamento ao romano, uma micro-pausa e um abanão da câmara.
- O escudo bloqueia golpes e dardos de frente e gasta fôlego (a barra clara). Levantá-lo mesmo antes do golpe (0,28 s) é
  uma defesa perfeita: o romano fica atordoado e o fôlego quase não custa. Sem fôlego, a guarda cede e metade do golpe passa.
- Um golpe romano que acerta Viriato tira-lhe 50 % do dano normal; sem escudo levanta-o do chão e interrompe o que
  fazia. Afastar-se para lá de 2,2 m durante a preparação do romano é a esquiva. Uma pedra a rolar mata-o como a qualquer
  outro: não fiques no percurso.
- **Nunca mais de dois romanos a atacá-lo ao mesmo tempo**: os restantes rodeiam-no a 3 m e entram quando um cai ou
  recua (regra do jogo anterior, `src/ai.js`).
- Se Viriato cai, volta a câmara tática, os Lobos ficam desordenados e a emboscada continua.

**De onde vem.** `PlayerController` (`scripts/player_controller.gd`) é um controlador que troca o `AIController` de
Viriato no mesmo `Agent`; `ThirdPerson` (`scripts/third_person.gd`) é a câmara e a leitura do teclado e do rato.
Reaproveitado do jogo anterior (`src/combat.js`, `src/ai.js`, `src/rig.js`, `src/swing.js`): os tempos de golpe, a carga
até ×1,6, o bloqueio por ângulo, a janela de defesa, o fôlego, a regra de dois atacantes e as janelas dos clips. Do
laboratório `experiment/godot-combat`: a entrada como «intenção» (campos que o jogador, um bot ou um teste escrevem da
mesma maneira) e a câmara com braço que encurta junto ao chão. Não vieram a pose procedural nem o IK desse laboratório
(presos a outro esqueleto). Viriato leva agora a caetra. As colisões com o terreno e o cenário são as da grelha de
navegação que já travava os soldados.

**Correções do T2.0 incluídas.**
- *Deteção romana igual em janela e em headless:* a simulação passa a correr em passos fixos de 1/60 s e com o
  gerador aleatório da semente (antes cada passo usava o tempo do fotograma e `randf()` global). A mesma semente dá a
  mesma marcha, os mesmos avistamentos e a mesma pedra a 1 s de diferença na janela e em headless (semente 1:
  pedra aos 80 e 79 s, sinal aos 153 e 153 s, carga aos 165 e 166 s). O resultado final ainda varia um pouco, porque o
  bot decide por fotograma.
- *Nenhum bando se mobiliza sem confirmação:* com fundibulários escolhidos, um clique na pedra só **propõe** os
  guerreiros mais próximos e diz em quantos segundos a soltam; só um segundo clique (nos 6 s seguintes) os envia.
- Um homem em retirada encostado de frente a um rochedo ficava parado para sempre (a regra de deslizar tomava «mesma
  linha» por «eixo livre»); apareceu ao fixar a semente e foi corrigido, com um novo caminho a partir de onde está.

**Como comparar as três formas de jogar** (mesma semente, `Enter` repete, `N` muda de semente):
1. *Só tática:* nunca carregues V.
2. *Só Viriato:* carrega V logo que a emboscada começa e não voltes.
3. *Alternado:* tática para esconder, soltar a pedra e dar o sinal; V para o choque; V outra vez para levar a carga.

Cada partida acrescenta uma linha a `%APPDATA%/Godot/app_userdata/Tribola (prototype)/t2v-log.jsonl` (fardos, baixas,
segundos em cada câmara, golpes, defesas, defesas perfeitas, dano sofrido, se Viriato sobreviveu).

**Questionário (depois das três partidas):**
1. Qual das três quiseste repetir primeiro, e porquê?
2. Nota de 0 a 10 de diversão em cada uma: só tática, só Viriato, alternada.
3. Em terceira pessoa, o controlo de Viriato (andar, golpe, escudo, recuo) respondeu como esperavas? O que falhou?
4. Ao jogar com Viriato, o que perdeste da tática (visão do conjunto, ordens aos outros bandos) e fez falta?
5. Se só uma coisa pudesse crescer, seria o combate direto, a tática, ou a mistura das duas?

Evidência em `production/qa/evidence/godot-tribola/t2v/`: `third/`, `mixed/` (capturas e `t2v-*.json` das partidas
gravadas com um bot que envia a mesma entrada que o rato e o teclado), `frames-*` (fotogramas a 1 s e a 0,2 s dos
vídeos), `determinismo/` e `regressao/` (resultados por semente).

Desempenho do `Tribola-T2V.exe` na GTX 1060, 1600 × 900, preset médio, partida automática inteira (semente 3):
p50 de 14,6 ms e p95 de 16,7 ms (T2.0: 15,0 / 16,7 ms). Resultado: 2 fardos, 17 de 18 fora, 1 baixa.

## Estado T2V.1 (estabilização)
- **Câmara tática nas encostas.** Três causas em `scripts/camera_rig.gd`:
  - a altura do alvo seguia o relevo cru, fotograma a fotograma;
  - a elevação para ver por cima do relevo multiplicava por 16 um ressalto junto ao alvo (amostra a 1/16 da linha de
    vista);
  - o arrasto e o zoom ao cursor usavam o ponto onde o raio tocava a encosta, que num raio rasante fica a centenas de
    metros.

  Agora:
  - a altura do alvo é a média de cinco pontos, suavizada 0,12 s;
  - a elevação só conta os 70 % exteriores da linha de vista, sobe em 0,12 s e desce em 0,5 s;
  - um chão rígido, aplicado em cada fotograma e sem suavização, mantém a câmara pelo menos 1 m acima do terreno à
    sua volta;
  - o arrasto e o zoom seguem o ponto agarrado num plano horizontal à sua altura, com um passo máximo por evento. Um
    evento acima do horizonte não move nada e o seguinte continua, sem bloquear.
  - A terceira pessoa (`scripts/third_person.gd`) não mudou.

  `--camtest` (24 percursos, 5 760 fotogramas, em `production/qa/evidence/godot-tribola/t2v.1/`):

  | | T2V | T2V.1 |
  |---|---|---|
  | Fotogramas com a câmara no terreno (folga < 0,3 m) | 62 | 0 |
  | Folga mínima sobre o terreno | −1,85 m | 1,21 m |
  | Maior salto vertical numa panorâmica a 80 m | 64,2 m | 4,5 m |
  | Maior salto num arrasto | 150,9 m | 12,0 m |
  | Maior salto num zoom com o cursor junto ao horizonte | 184,6 m | 11,9 m |

- **Seguidores de Viriato.** Os Lobos têm uma ordem própria, «com Viriato», em vez de uma formação fixa:
  - a andar ou parados, abrem-se em leque à frente e aos lados da direção da câmara;
  - a correr, seguem em dois fios nas diagonais de trás;
  - cada lugar sobre rocha, ou com rocha entre ele e Viriato, encolhe para mais perto ou passa para trás dele, para o
    bando passar em gargantas e à volta de penedos;
  - com um romano a menos de 5 m, cada homem luta como em qualquer outro lado;
  - depois do choque, o bando volta para junto dele;
  - ao voltar à câmara tática, o bando fica onde está.

  No bot de 60 s: a média é de 2,9 m de Viriato (máximo de 6,7 m), e só em 1,8 % das amostras há um homem entre a câmara
  e ele.
- **Regressões:** a alternância V foi testada na marcha, no combate e com Viriato morto. As sementes 1 a 3 em headless
  acabam como no T2V (2, 1 e 2 fardos).
- **Desempenho** do `Tribola-T2V.1.exe` na GTX 1060, 1600 × 900, preset médio, numa partida inteira (semente 3): p50 de
  15,2 ms e p95 de 16,7 ms. Na mesma sessão, o `Tribola-T2V.exe` deu 15,3 / 18,1 ms. Uma primeira medição deu
  13,9 / 20,4 ms, com a máquina ocupada.

## Estado T2.1a (comportamento dos soldados, câmara, comando híbrido e combate)
**Soldados (P0).** Medidos com `--aidiag` em partidas automáticas e com Viriato. Problemas reais encontrados e
corrigidos, sem reconstruir a IA:
- **Unidade romana inteira a dar meia-volta** quando a coluna parava: o líder saltava da cabeça para o centro da coluna
  e a metade da frente voltava para trás através da de trás. Agora a coluna para onde está. Um ataque que acaba
  cerra-se em bloco onde os homens estão, e a coluna só se refaz quando a marcha recomeça.
- **Perseguições de ida e volta.** Os romanos subiam à falésia atrás dos Ursos pelo desvio longo, perdiam-nos e
  voltavam. Agora só atacam um bando a que chegam por um caminho razoável (até 1,8 vezes a linha reta, ou mais 25 m).
  Um bando que desaparece atrás de uma crista continua a ser procurado durante 3 s antes de desistirem.
- **Trocas de alvo constantes** (até 285 em 85 s à volta de Viriato): cada soldado mantém o adversário com quem já
  luta, a não ser que outro esteja muito mais perto.
- **Corpos uns dentro dos outros:** a separação é muito mais forte a menos de 0,6 m.
- **Lugares de formação em rocha** (num ressalto estreito, todos iam para o mesmo ponto e empurravam-se durante
  minutos): passam para o ponto livre mais próximo.
- **Lobos a virar todos ao mesmo tempo** quando Viriato passava de andar a correr: uma só formação (em ponta, à
  frente dele, de 25° a 65°), orientada pelo caminho dele e não pela câmara.
- **Vélites sem dardos a "golpear" com a espada a 25 m:** agora sacam da espada e aproximam-se.
- **Homens encravados:** um contador de "lento há muito tempo", que os empurrões não repõem, dá um caminho novo na
  retirada e muda o lado de aproximação no ataque.

**Câmara tática (P1).** Tremor medido com `--camtest`:

| | T2V.1 | T2.1a |
|---|---|---|
| Inversões de altura | 64 | 24 |
| Tremor acumulado | 511 | 321 |
| Câmara no terreno | 0 | 0 (folga mínima 1,05 m) |

  - O chão que a câmara segue olha 0,25 s e 0,5 s à frente e é suavizado; o limite rígido de 0,4 m mantém-se em cada
    fotograma.
  - A altura do alvo é a média de nove pontos com 0,05 s de suavização (com 0,12 s, o zoom subia e descia a cada passo
    da roda).
  - A correção do ponto sob o cursor no zoom é amortecida.
  - A resposta aos controlos não mudou e a câmara em terceira pessoa não foi tocada.

**Comando híbrido (P1, mecânica A).**
- **Na vista tática:** Ctrl + botão direito guarda uma ordem para o sinal (atacar uma unidade, ir para um ponto, soltar
  uma pedra, levar a carga, ficar escondido). Na preparação, basta o botão direito num romano, numa pedra ou na carroça.
  - Uma linha tracejada liga o bando ao alvo, com «N · ao sinal» na ponta.
  - O cartão do bando diz o que vai fazer.
- **O sinal** (Espaço, ou o primeiro golpe de Viriato) cumpre as ordens preparadas; os outros bandos atacam como antes.
  G cumpre já a ordem do bando escolhido.
- **Como Viriato:** 1, 2 e 3 fazem o bando cumprir a sua ordem ou, sem ordem, atacar a unidade romana para onde Viriato
  olha, ir à carroça ou correr para esse ponto. Há uma confirmação curta, um marcador no alvo e o cartão acende-se.

**Combate (P1, mecânica B).** Sem combos nem sistema novo:
- **Antecipação:** um triângulo vermelho por cima de quem prepara um golpe contra Viriato, que cresce até ao golpe. A
  preparação desses golpes passou de 0,42 s para 0,58 s, para haver tempo de levantar o escudo ou sair do alcance.
- **Feedback:** poeira onde a lâmina acerta, faíscas no escudo, uma rajada clara e um som mais forte na defesa perfeita.
- **Peso:** Viriato avança meio passo ao golpear (mais com o golpe carregado) e a câmara dá um pequeno impulso.
- **Perigo:** a borda do ecrã fica vermelha quando ele é atingido e pulsa com menos de 35 % de vida.
- **Reações:** quem acabou de golpear e está colado ao adversário recua para a distância de espada.

**Pontos de integração da arte provisória.** Os fardos (às costas e no chão) vêm de `Props.bundle()`
(`scripts/props.gd`): basta pôr um modelo em `assets/props/bundle.glb` para substituir a caixa. A carroça e a carga já
carregam os modelos de `assets/logistics/`. Os soldados V2 continuam a ser trabalho do Freebuff e não foram tocados.

Evidência em `production/qa/evidence/godot-tribola/t2.1a/`: `third/` e `mixed/` (bot com Viriato e bot híbrido, com o
plano na vista tática em `t2v-mixed-plano.jpg`), `combate/` (aviso, bloqueio e golpe encenados), `camtest/`,
`diag/` (diagnóstico antes e depois), `perf/`. Vídeos em `builds/films/T2.1a-viriato.avi` e
`T2.1a-alternado.avi` (fora do Git).

## Estado T2.2 (profundidade de jogo)
Texto novo para o jogador só em inglês; o título da janela passa a «SENTINEL».

**P0 (commit `d17da85`).** A coluna romana parava antes da primeira pedra: o ruído de quem soltava a pedra acionava o
alarme e as secções alertadas sem inimigo à vista passavam de marcha a «manter» durante 22 s. Agora um esquadrão
alertado sem alvo continua a marchar. Selecionar, preparar ou ver a trajetória de uma pedra não alerta os romanos
(primeiro alarme aos 95–98 s nas três sementes, contra 80 s quando se solta mesmo a pedra). Equipamento: escudo
levantado a correr sem atravessar o corpo; defesa com a animação `Shield_OneShot` (o escudo fica à frente);
cada tropa leva o conjunto de armas do seu papel.

**Andar e correr dos bandos.** Cada bando começa a andar. **X** alterna o bando escolhido; o cartão mostra
`WALK`/`RUN`. Shift + 1–3 (como Viriato) faz o bando cumprir a ordem a correr. Correr gasta fôlego do bando
(`BREATH_DRAIN` 4,5/s; andar 3,0 de recuperação/s; parado 6,0/s), mas só enquanto o bando se desloca. Sem fôlego o
bando passa a andar sozinho, mostra «out of breath» e só volta a correr aos 35 %. Correr mantém o ruído (os romanos
ouvem). Uma ordem preparada a correr guarda-se como corrida e cumpre-se assim mais tarde em terceira pessoa.
Uma ordem de ataque dada pelo jogador anda por omissão; o bando carrega sozinho a menos de 14 m.

**Fôlego de Viriato.** 100 pontos. Custos: correr 8/s, golpe 7, golpe carregado 12/s, bloquear 16 por impacto,
lançar 8. Recupera 22/s após 0,8 s. Três níveis:
- **Alto:** normal.
- **Baixo** (< 35): intervalo maior entre golpes (até 0,4 s a zero).
- **Esgotado:** sem correr nem golpes carregados, mas pode golpear simples, defender e andar. Termina com 30 de
  fôlego, depois de 1 s parado.

A guarda continua a partir-se com o fôlego a zero. Não se penaliza velocidade e dano ao mesmo tempo. HUD discreto:
barra por baixo da vida e «out of breath».

**Dardos.** Dois por partida. **Q** saca o dardo e mostra a trajetória; **botão esquerdo** lança; **Q** ou
**botão direito** voltam à espada e ao escudo. A pontaria segue a câmara, sem escolha automática de alvo (balística
com compensação da queda; alcance 46 m). O dardo está na mão até ao fotograma de largada (0,5 s) e some nesse
instante. Dano e acertos passam por `Match.javelin_hit`. Contador «Javelins N» ao lado da vida.

**Validação.** `--t22check=<pasta>` conduz o jogador real (tratador de teclas e campos do controlador, sem o bot): 36
verificações de fôlego, dardos e bandos, mais capturas (janela). Passam todas em janela e em headless. Regressão com
`--autoplay` nas sementes 1–3 e `--t2v`. Evidência em `production/qa/evidence/godot-tribola/t2.2/`.

**Limitações.**
- A distância de ~0,3 m do escudo romano ao corpo durante algumas torções do tronco não foi corrigida.
- As cadeias antigas em português do HUD e os nomes das unidades passaram a inglês nesta branch do Game Shell.
- O equilíbrio por defeito mudou por o bando andar: as ordens de ataque dadas no mapa chegam mais devagar.
- Não foi validado em maquinas sem GPU dedicada nem com comando.
