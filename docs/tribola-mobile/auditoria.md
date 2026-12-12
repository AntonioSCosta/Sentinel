# A · Auditoria de integração

[Índice e jogo](README.md) · [Dados e reprodução](resultados.md) · [Decisão de produto](direcao.md)

**Veredicto.** Há dois percursos de integração reais. A campanha web já consegue abrir e liquidar uma patrulha tática. A emboscada Godot já liga planeamento, ordens, Viriato e saída num mesmo mundo. Nenhum destes percursos demonstra que a experiência completa de Tribola, com combate CP5.1, resultado estratégico e personagens aprovadas, esteja validada. O trabalho decisivo é definir o que termina a missão, demonstrar continuidade entre os modos e tornar percebido o custo de ficar.

## Como foi feita a leitura

Em 12 de dezembro de 2026 enumerei 100 referências remotas iniciais do Sentinel. 49 já eram antepassados de [main · 1ce77ea](https://github.com/AntonioSCosta/Sentinel/tree/1ce77eab248ebef51506a87dd04ff4db039f02e5), com 296 commits alcançáveis nessa base. A contagem exclui a referência simbólica HEAD e a nova branch. Inspecionei árvores, história, diferenças e os ficheiros críticos nos caminhos abaixo. A análise de conteúdo foi dirigida à primeira batalha. Uma referência antiga, por si só, não prova abandono. Os testes de outras branches correram em extrações isoladas dos commits, sem integrar ficheiros no projeto principal.

| Revisão observada | O que demonstra | Decisão |
|---|---|---|
| [#28 · 9a94eb2](https://github.com/AntonioSCosta/Sentinel/commit/9a94eb2), [#24 · c975bc7](https://github.com/AntonioSCosta/Sentinel/commit/c975bc7), [#29 · c5ef4d8](https://github.com/AntonioSCosta/Sentinel/commit/c5ef4d8) | Simulador, protótipo visual e percurso de patrulha chegaram a main. | Usar a sessão como laboratório e a contabilidade como referência de contrato. |
| [#57 · a13acd7](https://github.com/AntonioSCosta/Sentinel/commit/a13acd7), [#52 · 7598658](https://github.com/AntonioSCosta/Sentinel/commit/7598658), [#60 · e487e9b](https://github.com/AntonioSCosta/Sentinel/commit/e487e9b) | O Vau, comboio e instrumentos de medição já coexistem. | Preservar os contratos, corrigir os robôs antes de afinar o comboio. |
| [G4 Stage 2 · 19f051e](https://github.com/AntonioSCosta/Sentinel/commit/19f051e) e [slice · cba9d7b](https://github.com/AntonioSCosta/Sentinel/tree/cba9d7b/src/tactical/preparation) | A primeira referência é um plano sobre Stage 1. A segunda inclui a execução de 9119039, interface, ordens, preparação e replay. 16 testes focados passaram. | Recuperar a edição atómica, a repetição, o reconhecimento e uma saída marcada. Evitar transpor o editor inteiro. |
| [Protótipo JS · 2a9be86](https://github.com/AntonioSCosta/Sentinel/tree/2a9be86/prototype/combat) e [laboratório Godot · 043fa89](https://github.com/AntonioSCosta/Sentinel/commit/043fa89) | Cenários automatizados de contacto em JS e duelo Godot com cena jogável. O segundo entrou em Playground no merge 31fcd12. | Guardar como testes de referência. Separar do estudo anterior [cbe8b03](https://github.com/AntonioSCosta/Sentinel/commit/cbe8b03), cujo próprio commit reporta 37/44, sem reexecução aqui. |
| [O Vau Live · da87861](https://github.com/AntonioSCosta/Sentinel/blob/da87861/experiments/godot-vau/scripts/live.gd) | O cliente Godot recebe estados e envia comandos para um processo Node por entrada e saída padrão. O JS continua a simular a partida. | Útil para estudar interpolação e visibilidade. A dependência de um processo filho impede uma transposição direta para o browser. |
| [Tribola · aa81338](https://github.com/AntonioSCosta/Sentinel/tree/aa81338/experiments/godot-tribola) | O histórico contém terceira pessoa c89964a, comando híbrido 31f3ef2, recursos 9a941a0, Game Shell #64 e ambiente #69. | Ponto de recuperação da experiência de emboscada. |
| [Playground V2 · 56677df](https://github.com/AntonioSCosta/Sentinel/blob/56677df/experiments/godot-tribola/TRIBOLA-PLAYGROUND-V2.md) | O CP4 injeta a construção do corpo e preserva o contrato do Agent. | Preservar a fronteira visual. |
| [CP5.0 · 115642b](https://github.com/AntonioSCosta/Sentinel/commit/115642b) e [CP5.1 · 8833410](https://github.com/AntonioSCosta/Sentinel/tree/8833410/experiments/godot-tribola) | CP5.1 acrescenta cinco commits ao CP5.0. O antepassado comum com main é e487e9b. Há 68 commits exclusivos do lado CP5.1 e 11 do lado main. | Branch candidata para uma integração futura, sujeita a aprovação. As 58 verificações do núcleo foram executadas na ponta CP5.1. |

A árvore comparada desde o antepassado comum até ao CP5.1 contém 1 030 ficheiros alterados. Um merge integral misturaria história de arte, jogo e ferramentas. A [configuração de estúdio](https://github.com/AntonioSCosta/Sentinel/commit/d58f527) prepara uma troca futura. As referências a `integration/godot-battle-1` e `feature/tribola-battle-v3-foundation` não apareceram nas 100 branches remotas. A revisão CP5.1 contém apenas `scenarios/skirmish_3v3.json` nesse diretório. As escalas maiores descritas em SCENARIO-CONFIG.md ficam por verificar.

## Mapa de execução

```text
Campanha web · flow, state, simulation, intel, RNG, journal
  ├─ encontros clássicos → bridge → game.js / Three.js → tallyResult → applyResult
  └─ patrulha elegível → tactical-patrol → tactical-arena (iframe) → página M1.2
        → patrolResult → reconcileRoster → finishTactical → gravação e diário

Sessão web do Ribeiro → sim.step + roman-stub → summary + report
  ├─ tático Three.js / campanha M3.1
  └─ Tribola móvel → ordens do jogador e classificação local
Sessão O Vau → nav, terrain, vision, roman-vau → comboio opcional → convoyResult

Godot · GameShell → main → Match
  ├─ start_new → colocação, coluna, carroça, sinal, terreno, ordens, saída
  ├─ start_scenario → ScenarioConfig → grupos e condições declaradas
  └─ Agent ← AIController ou PlayerController
        → core_cp5 → CombatResolver → CombatEvent → PresentationBridge
        → ou regras legacy_cp4 no percurso de referência
```

Não existe uma chamada da sessão móvel ao Godot, nem sincronização por frame entre as duas simulações. A eventual ponte com a campanha deve transportar o pedido inicial e o resultado final uma única vez.

## Inventário por capacidade

| Capacidade | Estado comprovado e dependências | O que ainda falta para Tribola |
|---|---|---|
| Campanha, reconhecimento, persistência | [state.js](../../src/campaign/state.js), [intel.js](../../src/campaign/intel.js), [flow.js](../../src/campaign/flow.js#L95-L109), capitães, comunidades, alimentação, patrulhas e diário funcionam na web. A informação estratégica envelhece. | Traduzir um relato em informação inicial limitada. Nenhum motivo para introduzir toda a economia no primeiro teste. |
| Encontros clássicos, aldeias e cativos | [bridge.js](../../src/campaign/bridge.js#L6-L11) aceita cinco tipos e dois capítulos. [game.js](../../src/game.js#L1154-L1194) implementa a defesa do castro e a perda por ocupação. [captives.js](../../src/captives.js) e os testes dos cativos existem. | São missões próprias. Não entram no pedido de patrulha nem no CP5.1. Adiar ambos os objetivos. |
| Viriato e companheiros web | [game.js](../../src/game.js#L923-L945), [ally.js](../../src/ally.js), [combat.js](../../src/combat.js), [locomotion.js](../../src/locomotion.js), [rig.js](../../src/rig.js), [swing.js](../../src/swing.js) implementam seguir, manter a bandeira, carregar e combate por indivíduo na experiência Three.js. | A mudança para a página de patrulha troca os combatentes por grupos. Reaproveitar os casos de teste de intenção e fadiga. Não inserir a atualização de game.js na simulação de grupos. |
| Patrulha integrada M3.1 | [patrolOf e createPatrolEncounter](../../src/campaign/tactical-patrol.js#L10-L54) limitam o pedido à patrulha de estrada identificável, excluem caçadas e repartem os efetivos até à capacidade do cenário. [tactical-arena](../../src/campaign/tactical-arena.js) monta o iframe. [finishTactical](../../src/campaign/flow.js#L154-L179) verifica revisão, efetivos, duplicação e grava antes de publicar o novo estado. | O pedido identifica grupos e fontes. O protótipo muda essa composição, logo não deve enviar o seu resultado à campanha. O fluxo clássico escala perdas em [applyResult](../../src/campaign/battles.js#L116-L127), o tático usa a contagem real. Aplicar os dois duplicaria efeitos. |
| Ribeiro e ensaio móvel | [session.js](../../src/tactical/proto/session.js), [field.js](../../src/tactical/proto/field.js), [sim.js](../../src/tactical/sim.js), [roman-stub.js](../../src/tactical/proto/roman-stub.js) e [combat.js](../../src/tactical/combat.js) são executáveis sem renderização. Há deteção, abrigo, surpresa, apoio, perseguição, flanco, quebra e saída. | O curso de água é decorativo. O sinal pode surpreender toda a coluna. O controlador é provisório. Não há declive, gestão de fôlego ou controlo manual dos golpes neste cenário. |
| O Vau e carga | [session-vau.js](../../src/tactical/proto/session-vau.js#L31-L49) liga navegação, relevo, visão, nevoeiro, alcance do sinal e IA local. [cargo.js](../../src/tactical/cargo.js) gere carros inteiros no G1. [convoy.js](../../src/tactical/convoy.js) e [convoy-traffic.js](../../src/tactical/convoy-traffic.js) tratam circulação e volumes no G1.5b. | Há duas semânticas de saque. Recuperar a prova de transporte e passagem por uma saída. Evitar expor ambas ao jogador. |
| Preparação e repetição G4 | [session.js](https://github.com/AntonioSCosta/Sentinel/blob/cba9d7b/src/tactical/preparation/session.js), [live.js](https://github.com/AntonioSCosta/Sentinel/blob/cba9d7b/src/tactical/preparation/live.js) e [testes](https://github.com/AntonioSCosta/Sentinel/blob/cba9d7b/tests/tactical-prepared-vau.test.mjs) verificam substituição da abertura, ocultação de dados, obstrução, retirada marcada e reprodução. | Apenas nessa linha. A obstrução altera temporariamente o andamento do carro no Vau. Não equivale a uma derrocada física em Tribola. |
| Terreno e flora em 3D | [terrain.js](../../src/terrain.js), [chunks.js](../../src/chunks.js) e [flora.js](../../src/tactical/proto/flora.js) servem apresentações JS diferentes. [Valley](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/valley.gd), Terrain, NavGrid, vegetation e [Match._cover](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L928-L942) são o percurso Godot. | Não há correspondência garantida entre «parece coberto», proteção e ocultação em todos os mapas. A sobreposição de teste deve ler a mesma função do sistema de perceção. |
| Emboscada Godot | [Match](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L353-L392) cria 18 lusitanos contra 28 romanos, incluindo batedores e escolta. [prepare, execute_prepared, give_signal](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L481-L658) já permitem guardar a ordem e executá-la mais tarde. A IA propaga alertas e trata perdas. | A derrota da coluna e a extração de carga têm fins diferentes. O percurso legado espera o bando sair e usa `secured`. A configuração genérica ainda não expressa o mesmo resultado. |
| Núcleo e escaramuça Godot | [GameShell](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/game_shell.gd#L55-L65) oferece 3×3. [ScenarioConfig](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/combat/scenario_config.gd#L209) valida os dados antes de criar a partida. [Match._step](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L1118-L1194) coordena agentes, diretor de confrontos, resolução e eventos. | A escaramuça começa em combate, desliga a debandada, não inclui preparação, carroça ou rochedos. A IA segue outro ramo em modo skirmish. A passagem dos testes 3×3 não certifica o ciclo grande. |

## O que se perdeu entre percursos

A história de main consultada não mostrou eliminações de ficheiros em `src/` que expliquem a fragmentação. Há perdas de acesso ou de significado entre percursos. É importante distinguir isso de código apagado.

- **O comandante desaparece na troca de escala.** O M1.2 normal tem Lobos, Javalis, Corvos e fundeiros, sem entidade controlável de Viriato. O legado web e a terceira pessoa do Godot já o têm. A [adaptação móvel](../../prototypes/tribola-mobile/scenario.js) redistribui apenas os três Corvos e mantém 15. Esse expediente termina com o laboratório.
- **A retirada bem-sucedida torna-se uma penalização.** [outcomeOf](../../src/tactical/sim.js#L485-L495) pode dizer retirada depois de um raide excelente ou derrota se uma unidade se dispersou durante a saída. [applyPatrolResult](../../src/campaign/battles.js#L170-L189) cobra a retirada. A solução é manter separados o fim do combate, a evidência do objetivo e a contabilidade dos sobreviventes.
- **A escaramuça deixa de exercitar as escolhas de Tribola.** [start_new](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L131-L143) cria a coluna e a carroça. [start_scenario](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L144-L246) instancia grupos, mas a criação da carroça fica reservada. [_eval_condition e _check_end](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L1489-L1552) só reconhecem eliminação de lado ou grupo, herói fora de jogo e tempo. Um herói vivo que saiu já não satisfaz a procura por um herói presente. Testar saída viva antes de adotar `hero_dead`.
- **Desaparece a preparação avançada ao ficar só em main.** G4 guarda comandos por tick, repetição e informação parcial. A sua [entrega](https://github.com/AntonioSCosta/Sentinel/blob/cba9d7b/docs/tactical/g4-stage2-handoff.md) especifica o que foi testado. O valor recuperável é a possibilidade de comparar decisões numa mesma coluna.
- **Os controlos T2.2 não têm equivalência demonstrada em CP5.1.** O [resultado comparativo](resultados.md) identifica comportamentos divergentes e leituras obsoletas nos testes. Bloqueia a troca do modo por omissão.

## Personagens e publicação

[UnitFactory](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/character_integration/unit_factory.gd) pode recorrer a corpos anteriores quando não constrói o aprovado. Os contadores agregados `approved/legacy` ajudam no diagnóstico, mas não garantem o modelo certo por personagem. Exigir modo explícito e relatório por perfil numa build de revisão.

| Arquétipo | Evidência nesta revisão | Limite |
|---|---|---|
| Legionário pesado | Playground CP4 associa Roman Heavy V2, M4.1F, à unidade romana pesada. [Recuperação M4.1](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/character_integration/M4.1-RECOVERY.md). | Não revalidei a malha nem a aprovação visual. |
| Vélite | [Encerramento V1.1](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/character_integration/ROMAN-LIGHT-V1.1-ENCERRAMENTO.md) regista aprovação em 7e78d91 e manifesto. | Histórico documental. |
| Lusitano ligeiro | [Encerramento M4.2E.3](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/character_integration/M4.2E.3-ENCERRAMENTO.md) regista aprovação de lanceiro e espadeiro em 419629d. | São variantes do ligeiro. |
| Lusitano pesado | Linha de arte reservada ao Claude. | Apenas a referência remota foi inventariada. Sem inspeção do trabalho em curso, alterações ou dependência para jogar. |

O conector não conseguiu ler a biblioteca privada (404) e o transporte Git recusou acesso (403). As duas respostas não demonstram que o repositório não exista. Os testes locais usaram recursos versionados no Sentinel e, onde necessário, os corpos de referência pedidos explicitamente. A [ponte de apresentação](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/combat/presentation_bridge.gd#L1-L13) declara a sincronização visual pendente. Um teste headless não substitui essa revisão.

O [projeto](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/project.godot) seleciona Forward+ e o [preset](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/export_presets.cfg) é Windows Desktop. Exportar a cena 3D para web exigiria validar renderização compatível, materiais, memória, controlos e distribuição dos modelos. A entrega web reutiliza módulos JS existentes sem transferir conteúdo privado ou criar regras próprias de dano.
