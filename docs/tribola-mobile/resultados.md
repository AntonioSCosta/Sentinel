# C · O que aconteceu nas simulações

[Índice](README.md) · [Auditoria](auditoria.md) · [Direção e próximos testes](direcao.md)

**A métrica muda a estratégia vencedora.** Com o grupo da versão móvel, perseguir até ao fim ganha 254/256 encontros segundo o desfecho tático. Só 44/256 cumprem a missão com Viriato e pelo menos 11 pessoas em ordem. A solução fácil é dispersar os vélites e sair. A escolha mais interessante para testar é o preço de ficar mais tempo.

## Amostra e limites

| Ensaio | Partidas na primeira passagem | Evidência |
|---|---:|---|
| Ribeiro original, duas colocações × sete robôs × 256 seeds | 3 584 | [CSV original](ribeiro.csv) |
| O Vau, quatro robôs × 12 seeds | 48 | [CSV original](vau.csv) |
| Ribeiro com o efetivo móvel, 20 planos × 256 seeds | 5 120 | [CSV por plano e seed](runs.csv) |
| Godot CP5.1, 3×3 automático, 32 seeds | 32 | [CSV com impressões digitais](godot.csv) |
| **Total** | **8 784** | **12 368 execuções incluindo a segunda passagem do Ribeiro original** |

Usei seeds inteiras a partir de 1, emparelhadas dentro de cada ensaio. Há 256 seeds, não 8 784 amostras independentes. As mesmas decisões podem gerar sequências de números aleatórios diferentes depois do primeiro contacto. Os motores e mapas têm escalas distintas. Não agreguei taxas de vitória entre eles. O total conta inclusive dois controlos inadequados identificados abaixo. Exclui execuções de regressão, sondas, desenvolvimento e gravações.

A repetição integral das 3 584 linhas iniciais produziu a mesma impressão digital do benchmark, `7b4eeb7f16ce5ac266e492124038c746d6d3ffa6ee5e4b0a457cbd4a63d67bc1`. O tempo de execução por linha pode variar. As 3 632 linhas dos dois benchmarks JS fecharam as contas dos dois lados. O estudo móvel interrompe a execução se faltarem pessoas e terminou sem recusas de ordens. A conservação de efetivos não valida a qualidade das decisões.

## 1 · O que o benchmark mede realmente

[O código do registo](../../tools/tactical-benchmark/scenarios.mjs) e os [drivers](../../tools/tactical-benchmark/driver.mjs) incluem O Vau. O README e o comentário de abertura ainda dizem o contrário. Escolhi Ribeiro com reação romana para medir o tempo do sinal. A patrulha simplificada de [scenarios.js](../../src/tactical/scenarios.js) não inclui este controlador.

| Plano do Ribeiro | Vitórias em 256, ocultos | Vitórias em 256, expostos | Mortos lusitanos em média, ocultos / expostos |
|---|---:|---:|---:|
| Sem sinal nem ordens | 0 | 0 | 0,00 / 9,21 |
| Ataque geral | 93 | 18 | 9,71 / 11,66 |
| Envolvimento seletivo | 91 | 52 | 4,03 / 9,18 |
| Saída imediata | 0 | 0 | 0,00 / 0,14 |
| Saída 8 s após a abertura do robô | 0 | 0 | 1,09 / 6,46 |

Sob cobertura, a saída aos 8 s resultou em 256 retiradas. Expostos, houve 256 derrotas com esse plano. O gatilho do robô espera a frente chegar a x=76 ou um limite temporal. A coluna pode parar antes disso. A comparação inclui o custo de esperar por um gatilho falhado e a mudança de geometria, além do efeito da cobertura. Em campo aberto, mesmo sem ordens, o jogador sofre perdas antes da passagem dos romanos. A interface tem de comunicar a descoberta enquanto ainda é possível reagir.

**Dois problemas dos instrumentos.**

- [full-ambush e concentrated-attack](../../tools/tactical-benchmark/strategies.mjs#L77-L156) escolheram o maior grupo e repetiram a escolha de dois em dois segundos. Nas 512 comparações por seed e colocação, todas as colunas exportadas coincidiram exceto o nome da estratégia e os milissegundos. Contá-las como táticas distintas exagera a cobertura.
- `destroy-cargo` foi executado pelo modo «todos» em patrulhas sem carga. As 512 linhas acumularam **3 011 912 recusas**. Excluí-as da interpretação de equilíbrio. Também há alertas de grupos sem progresso e 11 recusas no plano seletivo. Rever trajetórias antes de classificar cada alerta como bloqueio de navegação. O [controlo positivo em main](../../tests/convoy-positive-control.test.mjs) aceitou comandos e retirou sete grupos, mas obteve zero volumes assegurados nesta execução. O teste G4 da seed 2 verifica uma extração real. Usá-lo para validar o robô de saque.

**O Vau.** No cenário de 35 contra 66, o ataque geral perdeu 12/12 com 28,75 mortos próprios em média. O seletivo perdeu 12/12 com 17,00. A retirada imediata conseguiu 12/12 saídas sem mortos e a inação deixou passar a coluna 12/12. É uma verificação exploratória. Mapa, sensores, efetivo e código de controlo mudam ao mesmo tempo. O resultado não identifica a causa de cada derrota nem prova que o mapa seja impossível.

## 2 · O ensaio que podes jogar

[Adaptação da sessão](../../prototypes/tribola-mobile/scenario.js) e [condutor das experiências](../../tools/tribola-mobile-study.mjs). Mantêm-se 15 lusitanos contra 13 romanos, com os três Corvos redistribuídos entre Viriato e as duas alas. O chefe é um guerreiro isolado com as regras normais. Os dois grupos de cinco e os quatro fundeiros atacam ao sinal. Salvo indicação contrária Viriato fica em reserva.

A referência espera que os vélites cheguem a x=76, ou 90 segundos se a coluna não chegar, dá o sinal, concentra os três grupos nos vélites e manda sair quando estes fogem ou são eliminados. Há um limite de 60 s após o sinal para ordenar a saída, exceto nos planos de tempo fixo e perseguição. Na interface és tu quem decide o momento. O apoio, a perseguição, a formação e a escolha dos alvos romanos são do controlador existente.

Sucesso significa que os vélites perderam a capacidade de combater, Viriato está vivo e em ordem, pelo menos 11 se mantêm em ordem e houve vitória tática ou saída física de pelo menos 11. A meta adicional exige que uma unidade pesada também ceda. A coluna «em ordem» soma ativos no terreno e saídas ordenadas, nunca homens em fuga. O veredicto tático original permanece no CSV.

| Plano em runs.csv | Alteração face à referência | Missão / 256 | Mortos próprios, média |
|---|---|---:|---:|
| base | Tenaz, sinal em 76 | 256 | 0,49 |
| early | Sinal em 50 | 256 | 0,29 |
| late | Sinal em 105 | 173 | 3,68 |
| ridge | Uma margem, com outeiro | 256 | 1,04 |
| open | Linha exposta | 0 | 10,54 |
| lead | Focar a vanguarda | 34 | 6,39 |
| commit | Incluir Viriato desde o sinal | 256 | 0,36 |
| stand | Manter todos, com fogo automático | 91 | 0,00 |
| peel | Recuar as alas ao bosque aos 8 s se ainda em combate | 256 | 0,02 |
| out8 | Sair aos 8 s | 167 | 0,00 |
| out20 | Sair aos 20 s | 226 | 1,74 |
| out40 | Sair aos 40 s | 142 | 4,24 |
| pursue | Renovar o alvo a cada 2 s até ao fim | 44 | 7,56 |
| press | Tentar a retaguarda depois dos vélites | 127 | 4,20 |
| pressV | Mesmo plano com Viriato desde o sinal | 120 | 3,35 |
| pressLead | Tentar a vanguarda depois dos vélites | 115 | 4,84 |
| smaller | Dois grupos pesados de 3, total romano 9 | 256 | 0,20 |
| larger | Dois grupos pesados de 7, total romano 17 | 256 | 0,77 |
| warriors | Todos guerreiros | 114 | 4,57 |
| slings | 14 fundeiros e Viriato | 256 | 0,00 |

As quatro últimas linhas são experiências de sensibilidade. A interface fixa o efetivo. A mudança de número também altera tamanho do grupo e arredondamento da quebra.

### Implicações

1. **Estratégia dominante.** Em `slings`, os vélites deixam de combater no primeiro passo após o sinal nas 256 seeds. A primeira salva simultânea e o alvo leve escolhido tornam irrelevante a resposta pesada para a missão mínima. Não desbloquear a conversão livre do efetivo nesta batalha antes de testar limites de munição, abrigo ou espaçamento. Manter a composição mista atual para comparar decisões.
2. **O momento da saída vale mais do que uma espera fixa.** Sair aos 8 s poupa todos mas falha 89 objetivos. Aos 40 s os vélites cedem em todas as partidas, mas 114 terminam em derrota. Recuar ao bosque enquanto o alvo ainda resiste reduz perdas neste plano. A perseguição romana foi registada em 62/256 partidas com recuo e 44/256 na referência. É um evento anunciado pela IA, não uma medida de distância ou eficácia.
3. **Viriato aumenta a pressão e o risco.** Em `press`, pelo menos uma unidade pesada cedeu em 157 das 256 partidas. Em 127 dessas partidas o bando cumpriu também a missão. Em `pressV`, houve quebra pesada em 209 partidas, mas Viriato só sobreviveu em 120. O efeito de o tornar um grupo de uma pessoa é severo. Não transferir a probabilidade de queda para o herói de Godot.
4. **A ordem de marcha decide demasiado.** No plano `press`, colocar os vélites no centro dá 90/90 sucessos, à frente 37/75 e na cauda 0/91. Isto explica por que as seeds 1 e 147 merecem comparação. O plano fixo mistura distância, ângulo e duração de contacto. Um humano pode mudar o plano. Testar se a coluna é legível antes de acrescentar aleatoriedade.
5. **Terreno e diferença entre ligeiros e pesados.** [ROLES](../../src/tactical/data.js) dá ao legionário 10 pontos por pessoa, velocidade 2,8 e formação. O vélite tem 7, velocidade 3,2 e três salvas. [takenMult](../../src/tactical/combat.js#L42-L48) remove a proteção frontal de formação em terreno difícil. A cobertura reduz o dano à distância. Em `open` a surpresa média caiu de três grupos para zero. Em `ridge` a surpresa mantém-se e as perdas duplicam aproximadamente. As posições mudam também a distância à curva. Alterar de 9 para 17 romanos não mudou o sucesso mínimo. Ficar no campo e medir o custo do segundo objetivo é um teste mais exigente.
6. **Moral.** A quebra do Ribeiro depende de uma fração de baixas, 70% em ordem e 50% para romanos desordenados. Três vélites perdem coesão com dois mortos se surpreendidos. Em ordem chegam aos três mortos antes de fugir. A referência registou 167 quebras romanas e o sinal tardio nenhuma, apesar de neutralizar os vélites em 225 partidas. A destruição total também satisfaz o objetivo. A IA da emboscada Godot usa 55% ou 30% após perder o oficial. O 3×3 vem com `allow_routing=false`. Não existe um valor de moral contínuo comum a estes ensaios.
7. **Fadiga.** Não há recurso de fôlego na sessão do Ribeiro. Medi [Match._breath](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/match.gd#L1384-L1401) com velocidade imposta, sem deslocar a unidade. A 60 Hz esgotou ao passo 1 334 (22,23 s), recusou corrida e voltou a aceitá-la após 350 passos parado (5,83 s). É uma sonda de estado. No T2.2, a corrida individual esgotou Viriato em 12,5 s no legado e em 7,3 s no CP5. Testar a passagem de comando antes de associar estes valores ao resultado de uma emboscada.

## 3 · Godot e regressões entre modos

Godot 4.7.2 estável, Linux headless, árvore pública importada de [8833410](https://github.com/AntonioSCosta/Sentinel/tree/8833410/experiments/godot-tribola). Uma tentativa inicial com apenas código e metadados produziu erros de recursos e foi descartada. Repeti após extrair e importar todos os recursos públicos desse projeto. Nenhum recurso privado foi usado.

| Verificação | Resultado observado |
|---|---|
| [Combat Core](test_combat_core.json) | 58/58 passaram, incluindo a composição dos 46 agentes e o modo legado por omissão. |
| [Integrated Combat](test_combat_cp51.json) | 49/49 passaram, incluindo troca de controlo, reinício, cadências e combate 3×3. `visual_sync_approved=false`. |
| Combat Lab V1 | 14 verificações apresentadas como PASS, processo terminou com código 0. |
| [T2.2 de referência](t22-legacy.json) | 36/36 com `legacy_cp4`. |
| [T2.2 no núcleo integrado](t22-core.json) | **25/36 com core_cp5**. Onze divergências, apesar de o processo devolver código 0. |

A bateria própria CP5.1 e o ensaio T2.2 medem contratos diferentes. [T22Check](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/t22_check.gd#L91-L130) escreve diretamente em campos do controlador e avalia três expectativas antigas sobre exaustão, intervalo e guarda. [PlayerController._sync_from_core](https://github.com/AntonioSCosta/Sentinel/blob/8833410/experiments/godot-tribola/scripts/player_controller.gd#L201-L224) volta a ler o estado do núcleo. Oito divergências restantes pertencem à sequência de arremesso. Há uma diferença observável de recursos iniciais (2 no legado, 3 no novo modo). O teste observa o contentor legado e pressupõe a cadência e o estado de apresentação anteriores. O novo percurso usa eventos e outro contentor. Portanto, **11 expectativas falharam**. Ainda não é possível concluir que há 11 defeitos independentes. Criar uma prova de entrada a resultado para cada contrato e decidir as divergências intencionais. Ambas as execuções T2.2 sinalizaram recursos por libertar ao fechar. A suite CP5.1 e a sonda também reportaram objetos e recursos vivos na saída. Medir a evolução ao reiniciar várias partidas antes de atribuir fuga de memória em jogo.

Na [escaramuça automática](godot.csv), os lusitanos venceram **32/32**, com uma baixa lusitana total e 96 romanas. Duração média 12,65 s, mediana 10 s, intervalo 8,52–21,90 s. Há 32 hashes de eventos diferentes, conservação de efetivos, zero NaN e nenhuma passagem pelo caminho legado registada. A diversidade de hashes coexistiu com um único vencedor. Rever posições iniciais, perfis, composição e seleção de adversários separadamente. Este cenário pequeno serve de teste de integração, sem inferência sobre a satisfação do jogador ou a dificuldade do vale.

## 4 · Como reproduzir na cloud

Os CSV acima podem ser lidos diretamente no browser. Para auditoria de engenharia, os comandos seguintes partem da raiz da branch de ensaio. Node 24.22.3, dependências do lockfile, simulação de main em 1ce77ea, último commit de sim.js 287543d. O caminho de saída é descartável.

```sh
npm ci
npm test
npm run smoke
node tools/check-map-assets.mjs
node tools/tactical-benchmark/index.mjs --seeds 256 --scenario prototype-ribeiro,prototype-ribeiro-exposed --repeat 2 --csv --out reports/ribeiro
node tools/tactical-benchmark/index.mjs --seeds 12 --scenario o-vau --strategy no-attack,full-ambush,early-retreat,selective-engagement --csv --out reports/vau
node tools/tribola-mobile-study.mjs 256 > reports/runs.csv
node tools/e2e-tribola-mobile.mjs
node tools/tribola-web.mjs reports/web-novo
```

O último comando exige um destino sem exportação anterior. O teste de browser usa [e2e-lib.mjs](../../tools/e2e-lib.mjs), com PLAYWRIGHT_DIR e CHROME_PATH para o Playwright e Chromium já presentes na cloud. A base passou 876 testes. A branch passou 881, smoke com 429 verificações em física simples e validação dos recursos do mapa. O smoke usa um renderizador simulado. Em extrações isoladas, correram também os 15 testes de `prototype/combat/combat-proto.test.mjs` em 2a9be86 e 16 em `tests/tactical-prep*.test.mjs` em cba9d7b.

Para repetir o Godot, usar uma extração **separada** de 8833410. Definir GODOT_PROJECT como caminho absoluto de `experiments/godot-tribola` nessa extração e executar a partir da branch do laboratório. A [sonda](../../tools/tribola-cp51-study.gd) estende a suíte existente e imprime as linhas CSV. Ler sempre os resultados dos JSON de T2.2.

```sh
godot --headless --path "$GODOT_PROJECT" --import
godot --headless --path "$GODOT_PROJECT" --script res://scripts/combat/test_combat_core.gd
godot --headless --path "$GODOT_PROJECT" --script res://scripts/combat/test_combat_cp51.gd
godot --headless --path "$GODOT_PROJECT" --script res://scripts/combat_lab_test.gd
godot --headless --path "$GODOT_PROJECT" --script "$PWD/tools/tribola-cp51-study.gd"
godot --headless --fixed-fps 60 --path "$GODOT_PROJECT" -- --t22check="$PWD/reports/legacy" --bodies=legacy --combat-mode=legacy_cp4
godot --headless --fixed-fps 60 --path "$GODOT_PROJECT" -- --t22check="$PWD/reports/core" --bodies=legacy --combat-mode=core_cp5
```

**Dicionário do CSV móvel.** `column` indica centro (0), frente (1) ou cauda (2) dos vélites. `signal` e `exitDelay` são segundos de simulação desde o início e desde o sinal, respetivamente. Campo vazio significa ausência de ordem de retirada. `success`, `broken`, `extra` e `leader` medem missão, neutralização dos vélites, quebra de pelo menos um grupo pesado e sobrevivência de Viriato em ordem. `held` inclui quem saiu em ordem. `out` conta apenas os que saíram. `romanBreaks` conta eventos de debandada e `chased` indica se foi anunciada uma perseguição. `time` mede até ao desfecho, incluindo a marcha.
