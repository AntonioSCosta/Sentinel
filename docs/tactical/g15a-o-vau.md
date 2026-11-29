# G1.5a — «O Vau» jogável

Primeiro mapa desenhado à mão do tático (240 × 180 m): uma coluna romana de cerca de 66 homens desce uma garganta de granito,
atravessa um ribeiro num vau e sobe para leste. O bando tem 35 homens em 7 grupos. É o mesmo simulador determinista do M1.2,
com terreno, caminhos, visão por linha de vista e uma reação romana local. A patrulha M1.2, a campanha e o comboio do G1 não mudam.

## Como jogar

- Servir a raiz (`python -m http.server 8000`) e abrir `http://localhost:8000/tactical-proto.html?map=vau`.
- Parâmetros: `&seed=N` (a batalha), `&q=baixa|media|alta` (qualidade, `media` por omissão). Sem `?map`, abre a patrulha M1.2.
- **Preparação:** arrastar os 7 grupos (não se pode pôr nenhum na estrada, na água nem na zona da entrada). Os que ficam em mato, urze ou rocha começam escondidos. Os círculos tracejados mostram até onde um batedor romano vê cada grupo.
- **Durante a aproximação (antes do sinal):**
  - botão direito no terreno: mover. Um grupo escondido avança **em silêncio** (devagar) e continua escondido enquanto houver cobertura; ao sair dela, mostra-se;
  - botão direito num romano visível: atacar quando houver sinal;
  - Tab, 1–9: escolher o grupo; **C** centra a câmara no grupo; **Home**: vista geral; roda do rato: zoom; botão direito ou do meio a arrastar: rodar e inclinar.
- **Sinal (Espaço):** os escondidos aparecem e os romanos ao alcance do grito (110 m) são apanhados de surpresa. Os que estão mais longe só se alertam pela corneta.
- Outros comandos: **H** manter, **B** recuar para o bosque mais perto, **R** sair do campo, **P** pausa (as figuras ficam na pose em que estavam), **F** velocidade. «Mesma batalha, novo plano» repete a semente; «Nova batalha» passa à seguinte.

## O que a simulação decide (e o ecrã só mostra)

- **Terreno** (`src/tactical/terrain.js`, `maps/vau.js`): uma só grelha pré-calculada de alturas e de 12 tipos de terreno, lida pela simulação e pela paisagem. Só aritmética exata: o mesmo terreno em qualquer motor de JavaScript.
- **Movimento** (`src/tactical/nav.js`): caminhos A* de custo mínimo (tipo de terreno e declive), desempates fixos; um grupo nunca entra em obstáculos nem sobre outro do mesmo lado, contorna-o ou espera; passagens estreitas abrandam; se ficar parado 4 s refaz o caminho e, se preciso, deixa passar. O vau congestiona a coluna sem nenhum guião: o terreno abranda a cabeça e a cauda junta-se.
- **Visão** (`src/tactical/vision.js`): um grupo vê outro se estiver ao alcance (90 m; batedores 121 m; névoa em algumas sementes), com a ocultação do terreno de quem é visto (souto: só de cerca de 15 m) e linha de vista sobre o relevo (crista, granito). **O ecrã só desenha os romanos que o bando vê; rodar, aproximar ou inclinar a câmara nada revela.** Anéis, etiquetas, estados, avisos de ameaça, sons e acontecimentos seguem a mesma regra. Atacar um romano que não se vê é recusado.
- **Silhuetas** do bando: desenhadas pela profundidade, só onde copas, penedos ou relevo o tapam; nunca para os romanos.
- **Romanos** (`proto/roman-vau.js`): batedores vão à frente; quem vê o inimigo toca a corneta (ouve-se); quem a ouve fica alerta depois de um atraso que cresce com a distância e pára em linha; os agressivos vão ver de onde veio o aviso, os cautelosos seguram a estrada; os vélites param a atirar; os legionários atacam o que veem a 38 m ou apoiam um aliado em combate ao lado; sem novidade, retomam a marcha (e passado algum tempo a olhar para quem não podem atacar, seguem caminho). Ninguém lê o plano do jogador nem os escondidos que não encontrou.
- **Variações por semente:** a ordem de marcha (3 colunas) e a névoa (visão 70 %) numa delas.

## Compatibilidade

- Sem `terrain` em `createBattle`, o simulador é o de sempre: o fingerprint de `ambush` e da patrulha M1.2 (sementes 1, 2, 3, 7, 42) e os robôs da patrulha dão exatamente o mesmo (`tests/tactical-cargo.test.mjs`, `tools/tactical-bots.mjs`).
- Todos os campos novos (`nav`, `vision`, `tag`) só existem em batalhas com mapa.

## Medições

Triângulos por passagem (principal + sombras) no jogo real, pior caso (todos os 101 romanos e bandos visíveis), escala 240, qualidade média: distante 629k + 44k, intermédia 553k + 12k, próxima 256k + 211k, sempre abaixo de 700k. Baixa: 664k / 562k / 254k. Alta: 680k / 623k / 528k.
Ambiente: Chromium 158 headless com SwiftShader, Xeon 2,1 GHz × 4. **O tempo de imagem aí (0,4–1,1 s) não é representativo e o desempenho em GPU integrada continua por verificar** (a maqueta tem `?perf`/Shift+P e as qualidades `?q=`).

## Limitações conhecidas (para os incrementos seguintes)

- A reação romana é local e simples (não é a IA do G2): sem formações complexas, sem cavalaria, sem reforços, sem retirada ordenada.
- Não há comboio no Vau (volta antes do próximo playtest completo), nem cavalos, nem variantes romanas novas.
- Sem seleção múltipla nem ordens coletivas: cada grupo é comandado à parte (a escala já pede isto).
- O equilíbrio é só um indicador: nos robôs, as emboscadas totais perdem (o bando aguenta uma coluna maior, mas não a destrói); golpe e fuga rende «retirada» com poucas baixas. O Vau não tem fim de batalha por objetivo nem graus de sucesso.
- Um grupo que se mostra (saiu da cobertura, atacou) não volta a esconder-se.
- O chão mostra degraus nos limites do mato (grelha de 1 m); a arte dos romanos e dos lusitanos é uma adaptação dos guerreiros do mapa (sem Blender).

## Ficheiros

Simulação: `src/tactical/nav.js`, `vision.js`, `terrain.js`, `maps/vau.js`, `maps/vau-field.js`, `sim.js` (ganchos opcionais), `data.js` (`NAV`, `VISION`, `HORN`).
Protótipo: `proto/session-vau.js`, `roman-vau.js`, `view-vau.js`, `troops.js`, `flora.js`, `main.js` e `tactical-proto.html`.
Testes e ferramentas: `tests/tactical-terrain.test.mjs`, `tests/tactical-vau.test.mjs`, `tools/e2e-tactical-vau.mjs`, `tools/tactical-bots.mjs`; capturas em `production/qa/evidence/guerrilla-g15a/`.
