# Plano t├®cnico ÔÇö B3 (ritmo da campanha) + M2 (movimento cont├¡nuo)

Reposit├│rio: AntonioSCosta/Sentinel ┬À Branch: `docs/b3-m2-continuous-campaign-plan` (a partir de `main`)

Documento de diagn├│stico e plano. **N├úo altera c├│digo de produ├º├úo.**

---

## 1. Diagn├│stico da implementa├º├úo atual

### 1.1 Onde o tempo avan├ºa

| Fun├º├úo | Ficheiro | Comportamento |
|---|---|---|
| `stepDay` | `src/campaign/simulation.js` | Avan├ºa `state.day += 1` ap├│s a ordem e os passos do dia (patrulhas, pretor, doutrina, fome). |
| `flow.order` | `src/campaign/flow.js` | Chama `stepDay`; se houver encontro, entra em batalha; sen├úo `yearEnd`. |
| `play` / `pause` / `schedule` | `src/campaign/ui.js` | O rel├│gio do UI corre por `setTimeout` (`DAY_MS / speed`); cada tick chama `step()`, que chama `flow.order(standingOrder)`. |
| `detectInterruptions` | `src/campaign/issues.js` | Devolve motivos que param o rel├│gio (`running = false`). |

### 1.2 Comportamento atual do ritmo
- **Viriato parado**: o tempo **n├úo** avan├ºa por si (o rob├┤ d├í ordem `esperar`/`acampar`; o jogador pode dar `esperar`).
- **Viriato em marcha**: o tempo avan├ºa automaticamente (cada dia = uma ordem `marchar`).
- **Esperar**: avan├ºa o dia mesmo parado.
- **Interrup├º├Áes**: param o rel├│gio (`running = false`) e mostram a faixa `m-int`.

### 1.3 Movimento visual atual
- `MARCH_SPEED = 45` unidades/dia; `moveToward` move o bando num salto de 45 por dia.
- A anima├º├úo de marcha dura ~300 ms (`DAY_MS`), mas o deslocamento l├│gico ├® instant├óneo no in├¡cio do dia.
- Resultado: **salto visual** de 45 unidades em 300 ms.
- O mapa 3D (`campaign-map-3d`) usa `setPartyPose` para atualizar a posi├º├úo do pe├úo sem reconstru├º├úo de geometria (M0).

### 1.4 Interrup├º├Áes atuais
- `detectInterruptions` retorna motivos: `pedido` (tributo), `postura`, `colheita`, `comida`, `forca`, `batalha`.
- `memory` evita repetir o mesmo aviso.
- A faixa `m-int` mostra os motivos e o bot├úo "Continuar".
- `play()` limpa `interrupt` e `tributeNotice`.

---

## 2. Mapa dos m├│dulos e fun├º├Áes afetados

| M├│dulo | Fun├º├úo | Impacto |
|---|---|---|
| `src/campaign/simulation.js` | `stepDay`, `applyOrder`, `moveToward`, `marchDays` | Avan├ºo l├│gico do dia e da posi├º├úo. |
| `src/campaign/flow.js` | `order`, `finishBattle`, `finishTactical`, `withdraw` | Orquestra├º├úo do dia e das batalhas. |
| `src/campaign/ui.js` | `play`, `pause`, `schedule`, `step`, `detectInterruptions`, `renderStateStrip` | Rel├│gio do UI e interrup├º├Áes. |
| `src/campaign/issues.js` | `detectInterruptions`, `interruptionText`, `buildIssues` | Motivos de pausa e faixa de estado. |
| `src/campaign/pace.js` | `SPEEDS`, `DAY_MS`, `loadSpeed`, `saveSpeed`, `standingOrder` | Velocidade do rel├│gio. |
| `src/campaign/map-view.js` | `makeView`, `toWorld`, `toScreen` | Convers├úo de coordenadas. |
| `src/campaign-map-3d/scene.js` | `present`, `setPartyPose`, `layoutLabels` | Renderiza├º├úo 3D e posi├º├úo do pe├úo. |
| `src/campaign-map-3d/overlays.js` | `makeParty`, `makePlanning`, `mutableStroke` | Pe├úo, anel, rota, rasto. |
| `src/campaign-map-3d/interaction.js` | `positionLabels`, `labelLeader` | Etiquetas. |
| `src/campaign/state.js` | `serialize`, `deserialize` | Grava├º├úo da posi├º├úo. |
| `src/campaign/intel.js` | `updateIntel` | Informa├º├úo e visibilidade. |

---

## 3. Proposta de arquitetura

### 3.1 B3 ÔÇö Ritmo da campanha

**Princ├¡pio**: o tempo avan├ºa apenas quando o jogador d├í uma ordem de movimento ou "Esperar". Decis├Áes obrigat├│rias podem interromper. Informa├º├Áes normais n├úo interrompem.

**Mudan├ºas propostas**:
1. **Viriato parado**: o rel├│gio n├úo avan├ºa. A ordem `acampar`/`esconder` j├í n├úo avan├ºa o dia (j├í ├® o caso para `acampar`/`esperar`/`esconder` em `applyOrder`). **Verificar**: `esperar` avan├ºa o dia em `stepDay` (sim, porque n├úo ├® recusado). **A├º├úo**: tornar `esperar` uma ordem que avan├ºa o dia (como hoje) mas sem marcha.
2. **Viriato em marcha**: o tempo avan├ºa automaticamente (como hoje).
3. **Jogador interrompe a marcha**: o tempo para (j├í ├® o caso quando `dest` ├® cancelado).
4. **Decis├Áes obrigat├│rias**: `detectInterruptions` continua a retornar motivos, mas apenas `pedido` (tributo) e `batalha` param o rel├│gio. Os outros (`postura`, `colheita`, `comida`, `forca`) v├úo para o log/faixa sem parar.
5. **Informa├º├Áes normais**: v├úo para o log e para a faixa de estado, sem parar o rel├│gio.

**Riscos**:
- Acontecimentos aleat├│rios (`rollEvent`) podem alterar o estado (comida, homens) sem pausa. **Mitiga├º├úo**: mostrar no log, n├úo parar.
- Patrulhas podem aparecer sem pausa. **Mitiga├º├úo**: mostrar no log, n├úo parar.
- Grava├º├Áes: a posi├º├úo do bando ├® gravada no fim do dia. Se o jogador parar a meio, a posi├º├úo n├úo ├® gravada at├® ao fim do dia. **Mitiga├º├úo**: gravar a posi├º├úo visual separadamente (ver M2).
- Decis├Áes: se um tributo expirar enquanto o tempo corre, a interrup├º├úo deve parar o rel├│gio. **Mitiga├º├úo**: `detectInterruptions` j├í retorna `pedido`.

### 3.2 M2 ÔÇö Movimento cont├¡nuo

**Princ├¡pio**: a simula├º├úo ├® autoridade (posi├º├úo l├│gica por dia). O renderer interpola visualmente entre a posi├º├úo do dia anterior e a do dia atual, sem alterar o estado.

**Proposta: interpola├º├úo com previs├úo do pr├│ximo passo l├│gico**:
1. **Posi├º├úo l├│gica**: `state.party` ├® a posi├º├úo no fim do dia anterior (ou no in├¡cio do dia atual).
2. **Posi├º├úo visual**: `visualParty` interpola de `prevParty` para `state.party` durante o dia (300 ms a 1├ù).
3. **Previs├úo do pr├│ximo passo**: quando o dia avan├ºa, calcular a posi├º├úo do pr├│ximo dia (`nextParty`) sem modificar `state.party`. Usar `marchDays`/`moveToward` em c├│pia.
4. **Interpola├º├úo**: `visualParty = lerp(prevParty, nextParty, t)` onde `t = elapsed / DAY_MS`.
5. **Grava├º├úo**: gravar `state.party` (posi├º├úo l├│gica), n├úo `visualParty`. Ao carregar, `visualParty = state.party`.
6. **Interrup├º├Áes**: se o dia for interrompido, `visualParty` salta para `state.party` (sem teleporte vis├¡vel, porque o dia n├úo avan├ºou).
7. **Mudan├ºa de destino**: `visualParty` salta para `state.party` (o bando j├í estava l├í logicamente).
8. **Encontros**: a batalha come├ºa na posi├º├úo l├│gica; `visualParty` salta para `state.party`.

**Riscos**:
- Dessincroniza├º├úo se o FPS for baixo (40 FPS no Steam Deck). **Mitiga├º├úo**: usar `deltaTime` acumulado, n├úo frames.
- Teleportes em interrup├º├Áes: se `visualParty` n├úo for resetado, pode haver um salto. **Mitiga├º├úo**: resetar `visualParty = state.party` em interrup├º├Áes.
- Reconstru├º├úo de geometria: o pe├úo j├í ├® persistente (M0). Apenas a posi├º├úo muda. **Mitiga├º├úo**: usar `setPartyPose` (j├í existe).

### 3.3 Informa├º├úo e interrup├º├Áes

**Princ├¡pio**: relat├│rios discretos em vez de notifica├º├Áes intrusivas.

**Proposta**:
1. **Patrulha avistada**: relat├│rio no log (j├í ├® o caso via `intelView`).
2. **Informa├º├úo sobre aldeias**: relat├│rio no log (j├í ├® o caso via `buildIssues`).
3. **Provis├Áes a diminuir**: aviso no log (j├í ├® o caso via `foodDays < LOW_FOOD_DAYS`).
4. **Falta de comida**: aviso vermelho no log, sem pausa autom├ítica (remover `detectInterruptions` para `comida`).
5. **Emboscada inevit├ível**: interrup├º├úo com decis├úo (manter).

**Riscos**:
- O jogador pode n├úo ver avisos no log se estiver focado no mapa. **Mitiga├º├úo**: faixa de estado (state strip) mostra os avisos.
- Informa├º├úo n├úo deve revelar automaticamente toda a informa├º├úo. **Mitiga├º├úo**: `intelView` j├í filtra por conhecimento.

### 3.4 Qualidade e desempenho

**Proposta**:
1. **Atualiza├º├úo por frame**: usar `requestAnimationFrame` com `deltaTime` acumulado. A posi├º├úo visual ├® calculada a cada frame, n├úo a cada dia.
2. **Custo de anima├º├úo e c├ómara**: a c├ómera segue `visualParty` com suaviza├º├úo (`lerp`). O custo ├® m├¡nimo (j├í existe `placeCamera`).
3. **FPS vari├ível**: usar `deltaTime` acumulado, n├úo frames. Se o FPS for baixo, a interpola├º├úo pode saltar, mas a posi├º├úo l├│gica ├® preservada.
4. **Separa├º├úo simula├º├úo/renderiza├º├úo**: a simula├º├úo corre em `stepDay` (por dia); a renderiza├º├úo corre em `requestAnimationFrame` (por frame). A posi├º├úo visual ├® calculada no render, n├úo na simula├º├úo.
5. **Separador em segundo plano**: `visibilitychange` j├í pausa o rel├│gio. A posi├º├úo visual n├úo ├® atualizada em segundo plano.
6. **Velocidades 1├ù, 2├ù, 4├ù**: `DAY_MS / speed` ajusta a dura├º├úo do dia. A interpola├º├úo usa `elapsed / (DAY_MS / speed)`.
7. **Dessincroniza├º├úo**: o estado l├│gico ├® sempre a verdade. A posi├º├úo visual ├® descart├ível. Ao carregar, `visualParty = state.party`.

---

## 4. Sequ├¬ncia de pequenos PRs independentes

### PR 1 ÔÇö B3.1: Ritmo da campanha (pausas)
- **Objetivo**: tornar `comida` um aviso, n├úo uma interrup├º├úo.
- **Ficheiros**: `src/campaign/issues.js` (`detectInterruptions`), `src/campaign/ui.js` (`play`, `renderStateStrip`).
- **Risco**: baixo.
- **Testes**: smoke + E2E.

### PR 2 ÔÇö B3.2: Decis├Áes obrigat├│rias
- **Objetivo**: garantir que `pedido` e `batalha` param o rel├│gio; os outros n├úo.
- **Ficheiros**: `src/campaign/issues.js`, `src/campaign/ui.js`.
- **Risco**: baixo.
- **Testes**: smoke + E2E.

### PR 3 ÔÇö M2.1: Posi├º├úo visual (interpola├º├úo)
- **Objetivo**: adicionar `visualParty` e interpola├º├úo, sem alterar `state.party`.
- **Ficheiros**: `src/campaign/ui.js`, `src/campaign-map-3d/scene.js` (`setPartyPose`).
- **Risco**: m├®dio (dessincroniza├º├úo).
- **Testes**: E2E de movimento cont├¡nuo.

### PR 4 ÔÇö M2.2: Previs├úo do pr├│ximo passo
- **Objetivo**: calcular `nextParty` sem modificar `state.party`.
- **Ficheiros**: `src/campaign/simulation.js` (`marchDays`), `src/campaign/ui.js`.
- **Risco**: m├®dio.
- **Testes**: testes deterministas de previs├úo.

### PR 5 ÔÇö M2.3: C├ómara suave
- **Objetivo**: suavizar a c├ómara durante a marcha (`lerp`).
- **Ficheiros**: `src/campaign-map-3d/scene.js` (`placeCamera`).
- **Risco**: baixo.
- **Testes**: E2E visual.

### PR 6 ÔÇö B3.3: Relat├│rios discretos
- **Objetivo**: mover avisos de `detectInterruptions` para o log/faixa.
- **Ficheiros**: `src/campaign/issues.js`, `src/campaign/ui.js`.
- **Risco**: baixo.
- **Testes**: smoke + E2E.

---

## 5. Riscos e mitiga├º├úo

| Risco | Mitiga├º├úo |
|---|---|
| Dessincroniza├º├úo entre posi├º├úo visual e l├│gica | `visualParty` ├® descart├ível; ao carregar, `visualParty = state.party`. |
| Teleportes em interrup├º├Áes | Resetar `visualParty = state.party` em interrup├º├Áes. |
| Baixo FPS no Steam Deck | Usar `deltaTime` acumulado, n├úo frames. |
| Reconstru├º├úo de geometria por frame | O pe├úo j├í ├® persistente (M0); apenas a posi├º├úo muda. |
| Grava├º├Áes v1 | Gravar `state.party` (posi├º├úo l├│gica), n├úo `visualParty`. |
| Mudan├ºa de destino | `visualParty` salta para `state.party`. |
| Encontros | A batalha come├ºa na posi├º├úo l├│gica; `visualParty` salta. |

---

## 6. Crit├®rios de aceita├º├úo test├íveis

1. **B3.1**: com comida para < 5 dias, o rel├│gio n├úo para; o aviso aparece no log e na faixa.
2. **B3.2**: um tributo pendente para o rel├│gio; um aviso de comida n├úo.
3. **M2.1**: durante a marcha, o pe├úo move-se suavemente (sem saltos de 45 unidades).
4. **M2.2**: a posi├º├úo visual no fim do dia coincide com `state.party`.
5. **M2.3**: a c├ómara segue o pe├úo com suaviza├º├úo (sem saltos).
6. **Grava├º├Áes**: ao carregar, `visualParty = state.party`.
7. **Interrup├º├Áes**: ao interromper, `visualParty = state.party` (sem teleporte vis├¡vel).
8. **FPS**: a interpola├º├úo funciona a 40 FPS e 60 FPS.

---

## 7. Testes necess├írios

- **Testes deterministas**: previs├úo de `nextParty` sem modificar `state.party`.
- **Testes de grava├º├úo**: `visualParty` n├úo ├® gravado; ao carregar, `visualParty = state.party`.
- **Testes E2E**: movimento cont├¡nuo, c├ómara suave, interrup├º├Áes.
- **Testes de desempenho**: 40 FPS e 60 FPS no Steam Deck.

---

---

## 9. Corre├º├Áes ao plano M2 (sem implementa├º├úo)

Registadas a pedido, sem alterar o c├│digo:

1. **A marcha visual deve ocupar continuamente o intervalo de tempo de cada dia**, n├úo apenas 300 ms. A interpola├º├úo deve cobrir todo o `DAY_MS / speed`, n├úo um sub-intervalo fixo.
2. **A previs├úo determin├¡stica da posi├º├úo seguinte deve preceder a interpola├º├úo definitiva.** Calcular `nextParty` em c├│pia antes de animar.
3. **Mudan├ºas de destino, pausas, carregamentos e interrup├º├Áes n├úo podem provocar teletransportes vis├¡veis desnecess├írios.** Resetar `visualParty = state.party` nestes casos.
4. **A posi├º├úo visual n├úo pode antecipar consequ├¬ncias l├│gicas da simula├º├úo.** Apenas interpola entre posi├º├Áes j├í decididas.
5. **A solu├º├úo deve funcionar com velocidades 1├ù, 2├ù e 4├ù e diferentes frequ├¬ncias de renderiza├º├úo.** Usar `deltaTime` acumulado.<|end|><|start|>write to=assistant<|channel|>analysis<|message|>Created file successfully: C:/Users/joseb/OneDrive/Desktop/viriato-fps/docs/b3-m2-continuous-campaign-plan.md
