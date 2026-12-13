# Tribola · estado da integração experimental

[Jogar no PC](PLAYTEST.md) · `integration/tribola-vertical-slice` · aprovação visual pendente

O merge `0a98e49` mantém os dois pais, `02e9e9f` (campo de batalha completo) e `8fb28d2` (ambiente). A base comum é `aa81338`. O único ficheiro modificado nos dois ramos era `scripts/main.gd`. As alterações afetavam blocos distintos. O simulador CP5.1, a lógica da carroça, a integração V1.5, os perfis e o gerador de terreno permanecem os da candidata. Para comparar, usa uma pasta separada para cada commit. O guia histórico em `character_integration/PLAYTEST-LOCAL.md` descreve o checkpoint do Claude.

## PRs abertos na auditoria

A inclusão foi verificada por ancestralidade Git e pela leitura das alterações. Nenhum PR foi fechado.

| PR e revisão | Situação em `02e9e9f` | Decisão |
|---|---|---|
| [#71](https://github.com/AntonioSCosta/Sentinel/pull/71) · `44bf8e2` | Ensaio móvel e auditoria de equilíbrio em separado | Preservar os dados de playtest. Rever o equilíbrio depois da primeira sessão com os modelos reais. |
| [#70](https://github.com/AntonioSCosta/Sentinel/pull/70) · `56677df` | CP0–CP4 e UnitFactory incluídos | Usar a fábrica existente. Os ficheiros privados são instalados à parte. |
| [#67](https://github.com/AntonioSCosta/Sentinel/pull/67) · `043fa89` | Combat Lab 1v1 incluído | Manter a entrada existente para regressões. |
| [#66](https://github.com/AntonioSCosta/Sentinel/pull/66) · `2a9be86` | Protótipo JS separado | Preservar os casos de teste como referência. O combate Godot segue em CP5.1. |
| [#65](https://github.com/AntonioSCosta/Sentinel/pull/65) · `c5d22b8` | M4.0–M4.1F e postura do Roman Heavy V2 incluídos | Conservar a implementação aprovada. |
| [#61](https://github.com/AntonioSCosta/Sentinel/pull/61) · `cba9d7b` | Planeamento e reprodução de O Vau em JS, sobre #59 | Reter os testes de reprodução e a ordem de dependência. |
| [#59](https://github.com/AntonioSCosta/Sentinel/pull/59) · `cf8d851` | Contratos de planeamento e âncoras de O Vau em separado | Rever os contratos antes de ligar a campanha. Manter as coordenadas próprias de Tribola. |

## Entrega ao Antigravity

Os três componentes originais não estavam disponíveis nas branches consultadas. Estes sinais opcionais de `scripts/main.gd` permitem ligar os bundles recuperados e comparar as respetivas assinaturas.

| Componente | Ponto de ligação | Limite |
|---|---|---|
| Visual Experience V2 | `battlefield_ready()` por montagem, incluindo Play e reinício | Câmara, vegetação e atores já existem. Para ler o primeiro enquadramento, aguardar um fotograma. Evitar duplicar efeitos em cada reinício. |
| CombatFeel | `presentation_events(Array[Dictionary])` após `PresentationBridge.consume_events` | Cópias de `CombatEvent.to_dict()` por ordem de emissão. Só há cópia com subscritores. Para campos adicionais comparar o contrato original com `Match.combat_events_emitted`. |
| BattleOutcomeContract e recompensas | `battle_finished(stats, match_seed, mode)` após HUD e registo | Cópia profunda do resultado de `Match.ended`. Preservar `outcome`, `outcome_reason`, `secured`, `men_out`, `cart_bundles_left` e perdas. |

A emboscada conta os fardos retirados. O fluxo web em `src/campaign/bridge.js` e `src/campaign/flow.js` usa carroças capturadas. A conversão e a gravação única de recompensas dependem do contrato original. A cena não escreve na campanha, não altera os saves e ainda não regressa ao castro.

## Verificação técnica

- Godot 4.7.2, execução pública. Passaram 58 verificações do núcleo, 49 de CP5.1, 14 do laboratório, 36 + 36 da regressão T2.2 e 24 do menu. Os testes automáticos de arranque cobrem a rejeição de substituições, a separação de eventos e resultados, uma derrota simulada e as transições de animação dos bois de referência.
- A repetição CP5 com a semente 3 manteve as mesmas sete ordens, 46 agentes e estatísticas do início ao fim. Vitória com dois fardos, 18 retiradas e 241,75 segundos simulados. A altura do terreno, os 469 obstáculos, os custos e a acessibilidade coincidiram nos três níveis de qualidade. SHA-256 conjunto `560fa3e98b5dfed2288a193cbed30324171ffe96e227bda0a174d7d4471af335`.
- Em terceira pessoa, o segmento entre o pivô e a câmara intercetou superfícies em 178 de 318 posições dirigidas a troncos e granito. Após a correção, zero nas mesmas 318. Na vista tática, os fragmentos muito próximos da objetiva desvanecem-se sem mover a projeção.
- A renderização Vulkan por software confirmou as três vistas. Alguns testes sem janela emitem avisos de recursos ainda em uso ao sair, também presentes na candidata. O ensaio com ficheiros reais, os FPS da GTX 1060 e a aprovação visual continuam pendentes. O acesso privado da sessão remota falhou. O launcher verifica a instalação local contra os manifestos públicos.
