# Tribola (protótipo Godot, experimental)

Protótipo nativo em Godot 4.7.2 e GDScript do conceito Tribola (ver `DESIGN.md`). É independente do jogo no browser,
do simulador JS e de `experiments/godot-vau/`. Não é produção.

## Jogar a build Windows (T1.1)
Abre `builds/Tribola-T1.1.exe` com duplo clique. Não precisa de instalação. As builds anteriores ficam ao lado, como
checkpoints: `Tribola-T0.exe`, `Tribola-T0.1.exe` e `Tribola-T1.exe`.

1. **Preparação:** arrasta cada bando (clica num soldado e arrasta) para o mato, a urze ou o granito. O nome do bando
   aparece esbatido enquanto está escondido. Enter põe a coluna em marcha.
2. **Emboscada:** a coluna romana desce a estrada com batedores à frente e a carroça. Escolhe um bando (1–3 ou clique)
   e dá ordens com o botão direito: no chão para mover (Shift a correr), num romano para atacar, numa **pedra solta**
   da encosta (guerreiros) para a soltar, na **carroça** para levar a carga. Espaço dá o sinal: todos atacam e os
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
| Velocidade / pausa | T / P |
| Mover a câmara | arrastar com o botão esquerdo, ou WASD / setas (Shift mais depressa) |
| Câmara | arrastar com o botão esquerdo no chão, WASD; roda = zoom |
| Rodar e inclinar | arrastar com o botão direito, ou Q/E (rodar) e Z/X (inclinar), com inércia |
| Zoom (até ao nível do chão) | roda do rato |
| Qualidade (baixa / média / alta) | F2 |
| Desempenho | F3 |
| Captura de ecrã (para a pasta de dados do utilizador) | F12 |
| Esconder a ajuda / sair | H / Esc |

## Desenvolvimento
- Abrir o projeto: `Godot_v4.7.2-stable_win64.exe --path experiments/godot-tribola`. Renderer Forward+.
- Capturas e benchmark: `Godot --path experiments/godot-tribola -- --shots=<pasta absoluta>`. Guarda as 6 vistas e
  um `perf.json` com p50, p95 e máximo por preset. Opções de perfil: `--bench-only` e `--hide=terrain,trees,…`.
- Partida automática (evidência, objetivo e desempenho): `-- --autoplay=<pasta> [--seed=N]` joga uma emboscada só com
  as ordens do jogador (colocação, pedra, ataque à escolta, levar a carga, retirar), guarda capturas e
  `autoplay.json` (tempos por frame com tudo ativo, ordens dadas e resultado). Em `--headless` corre ×3 e imprime o
  estado de 5 em 5 s.
- Kit militar de perto: `-- --kitview=<pasta>` (os oito trajes em idle, walk, ataque e corrida, mais a coluna em marcha).
- Vídeos: `Godot --path . --write-movie <ficheiro.avi> --fixed-fps 30 -- --film=march` (ou `--film=melee`), sem HUD
  nem indicadores.
- Tropas e sons: `node tools/export-troops.mjs`, `node tools/gen-sfx.mjs` (precisa de `npm ci` na raiz).
- Teste das transições de LOD: `-- --shots=<pasta> --lodseq` (e `--lod-hard` para reproduzir a troca brusca do T0).
- Build Windows: `Godot --headless --path experiments/godot-tribola --export-release "Windows Desktop" builds/Tribola-T1.1.exe`.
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
