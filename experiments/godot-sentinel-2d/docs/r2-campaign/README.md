# R2 — A primeira campanha jogável

O vale tem agora um princípio, um adversário e um fim. O pretor Caio Vetílio desembarca com setembro e quer três submissões antes das chuvas. O jogador tem 17 dias para dar a três comunidades razões para lhe fecharem as portas, e mais 18 para as segurar.

A nota de diversão só pode vir de pessoas. Este documento diz o que mudou, o que foi medido e o que falta saber.

![Abertura](01-abertura.jpg)

## O que o jogador encontra

| | |
|---|---|
| **Início** | Uma página curta: quem é, quem vem aí, o que cada comunidade tem. Treze homens não vencem o pretor; três portas fechadas vencem. |
| **Imediato** | Arco, no Vau, pede ajuda com os barcos. A Ribeira recebe o primeiro aviso de cobrança no dia seguinte. |
| **Intermédio** | Pactos, abrigo, homens de Penedo, cortar a estrada, saber quanto pão há em Castra Alta. |
| **Final** | Vetílio marcha de aldeia em aldeia e dá um dia a cada uma para responder. |

Não há lista de missões. Uma linha sob a barra do topo diz quanto falta, em que se tornou o bando e como está cada comunidade. O resto é dito pelos chefes, pelos arautos e pelo mapa: galhardetes, estandarte romano, estacas no vau, covas de cereal.

### Três comunidades

| | Pede | Dá com o pacto | Custa |
|---|---|---|---|
| **Ribeira** (cereal) | Livrar-se dos cobradores: pagar, recusar ou esconder o cereal | 3 de comida por dia, tratamento, teto | Penedo desconfia. Cada ataque na estrada é-lhe cobrado |
| **Vau** (passagem) | Os barcos: 25 de prata ou 20 horas de trabalho | O vau fecha-se a Roma, notícias do rio, tratamento, teto | Tempo ou prata que faltam noutro lado |
| **Penedo** (guerreiros) | Um feito de armas, ou três armas | Oito guerreiros que cumprem ordens, muralhas, tratamento | A Ribeira tem medo do que vem a seguir |

Pagar o tributo agrada à Ribeira e ofende Penedo; recusar faz o contrário e traz soldados dois dias depois. Um pacto quebra-se se Roma castigar duas vezes quem jurou.

### Seis finais

Coluna desfeita, vencido pela fome, portas fechadas (vitórias); vale dividido (intermédio); vale submetido, bando perdido (derrotas).

## Roma

- **Pretor.** Traz 16 homens mais um por cada 10 de comida em Castra Alta, até 32. Cada carro que não chega são homens a menos.
- **Tributo.** Avisado com dois dias, com valor conhecido.
- **Aprendizagem.** Revista durante seis dias o terreno onde foi emboscada, reforça escoltas depois de perder comboios, guarda a passagem onde viu o bando três vezes, e procura primeiro onde o bando foi mais visto. Usa só avistamentos e denúncias.
- **Limites.** Os homens novos saem de uma reserva de 24, chegam com os comboios e acabam. Uma patrulha reduzida a metade volta para casa.

## Defeitos corrigidos

| Defeito da R1 | Agora |
|---|---|
| Patrulhas paradas dias junto de uma companhia sem homens aptos | Levam metade da comida e da prata e até dois prisioneiros, e vão-se. A companhia afasta-se. |
| Guarnições a esgotarem-se em silêncio | Refazem-se com homens reais, trazidos pela estrada, de uma reserva finita. Fica registado. |
| `--lang=pt-PT` documentado mas nunca lido | Funciona. Há também um botão de idioma e a tecla L; a escolha fica guardada. |
| 163 textos sem português | Nenhum. A batalha e as ruínas também estão traduzidas. |
| «Previous engine», «MODE A / MODE B», estudo de luz | Só com `--dev`. O jogador vê «Combater» e «Para o combate». |
| Fome a pôr homens abaixo da linha de aptos | A fome sozinha já não o faz. |

## Ritmo

«Esperar por notícias» (T) deixa correr o tempo e para quando há algo a decidir. Não foram criados acontecimentos aleatórios nem janelas.

Medido por `tools/sim_war.gd`: 8 sementes por plano, planos automáticos, combates pelo adaptador de teste. O tempo é um modelo: 6 s por decisão, 150 s por combate, marcha a 0,4 h/s, espera a 1 h/s. Não é tempo de pessoas.

| Plano | Finais (8 campanhas) | Minutos | Combates | Maior espera: média | Pior caso |
|---|---|---|---|---|---|
| Diplomacia | 8 portas fechadas | 23 | 0 | 25 s | 26 s |
| Recusar tudo | 4 coluna desfeita, 4 vale dividido | 27 | 0 | 48 s | 48 s |
| Guerrilha com pactos | 6 coluna desfeita, 1 portas fechadas, 1 dividido | 51 | 12 | 62 s | 72 s |
| Armar Penedo | 6 coluna desfeita, 2 portas fechadas | 50 | 11 | 49 s | 72 s |
| Cortar o pão | 6 coluna desfeita, 2 vale dividido | 55 | 13 | 105 s | 238 s |
| Só a estrada | 5 submetido, 3 dividido | 54 | 14 | 57 s | 103 s |
| Andar sem plano | 6 submetido, 2 dividido | 24 | 0 | 21 s | 23 s |
| Não fazer nada | 7 submetido, 1 dividido | 12 | 0 | 48 s | 48 s |

Minutos e combates são médias das oito campanhas. A primeira decisão está disponível logo à entrada.

Na R1, a maior espera no vale era de 100 s e a campanha não acabava. Agora fica abaixo disso em seis dos oito planos. Os dois que vivem de emboscadas na estrada têm casos piores, até quatro minutos: quando os comboios param, não há nada a emboscar e o plano automático fica à espera. É o primeiro ponto a afinar.

### O que as medidas dizem, e o que não dizem

- Há vitórias sem nenhum combate, vitórias com combate e derrotas. Só cortar a estrada, sem falar com ninguém, perde.
- A via diplomática dura menos de meia hora neste modelo. Uma pessoa lê e hesita, mas pode ficar aquém da hora pretendida.
- Um plano automático conhece as regras. Que ele ganhe não prova que um jogador novo perceba como.

## O que veio do JavaScript

| Sistema antigo | Aqui |
|---|---|
| `praetor.js`: pretor com nome, marcha a partir de um dia, saque | Vetílio, sobre a coluna que já existia no Godot |
| `doctrine.js`: Roma aprende, contramedidas que se esquecem | Terreno revistado, escoltas, passagem guardada |
| `rome.js`: tributo que se paga ou recusa | Cobrança, com três respostas |
| `flow.js`: vitória e derrota | Seis finais |
| `issues.js`: separar decisões de registos | O que faz parar «Esperar por notícias» |
| `captains.js`, `harvest.js`, `events.js` | Não portados: progressão individual, economia por estações e baralho de acontecimentos estão fora desta etapa |

## O que se aproveitou do PR #78

Só as traduções para português e a regra da fome. Meia ração, acampamento noturno, hospitalidade paga em noites e feridos deixados em aldeias ficaram de fora: os pactos já dão teto e tratamento, e as duas coisas juntas davam dois sistemas para o mesmo problema. O PR #78 continua como estava.

## Decisões técnicas

- Tudo vive em `scripts/campaign/sim/war.gd` e em `state.war`, com valores em `data/campaign/micro.json`. Só o vale tem guerra; a região grande não muda.
- `state.war` é opcional: uma gravação antiga do vale carrega e continua sem a campanha.
- Simulação sem relógio real nem sorte fora do `SimRng`. A mesma semente dá a mesma guerra, também depois de gravar.
- `tools/test_war.gd` cobre pactos, tributo, respostas, finais, os dois defeitos de Roma, gravações e a paridade dos textos.

## Capturas

| | |
|---|---|
| ![Tributo](02-tributo-ribeira.jpg) | ![Conselho](03-conselho-en.jpg) |
| O primeiro aviso de cobrança | Conselho dos três chefes, em inglês |
| ![Ultimato](04-ultimato-vau.jpg) | ![Fim](05-fim.jpg) |
| Vetílio diante do Vau | Um dos finais |
| ![Emboscada](06-emboscada.jpg) | ![Batalha](07-batalha-inicio.jpg) |
| Cartão de emboscada | Entrada na batalha, sem modos |

As capturas são do jogo em janela real, com decisões tomadas por um guião. Ninguém jogou ainda esta versão do princípio ao fim.

## Limitações

- Não há música nem som ambiente.
- A página de ajuda da batalha é texto corrido, com colunas desalinhadas.
- As ações antigas da aldeia continuam em linha; só as que não fazem sentido no momento desaparecem.
- O final «vencido pelo pão» existe e já apareceu em medições anteriores, mas não nestas 64 campanhas: cortar o pão acaba quase sempre por desfazer a coluna antes. Falta afinar.
- A diplomacia ganhou as oito campanhas. Pode estar fácil demais para quem conhece as regras.
- `tools/test_micro.gd` falha em «convoy consequences», como já falhava na base. O teste que mede tempo por passo na região (limite de 2 ms) deu 2,22 ms uma vez, com quatro conjuntos a correr ao mesmo tempo, e passou nas repetições.

## A perguntar no próximo playtest

1. Ao fim de cinco minutos, o que achas que tens de fazer?
2. Em que se distinguem as três comunidades?
3. Que escolha te custou?
4. O que fez Vetílio que te obrigou a mudar de plano?
5. Diversão e profundidade, de 0 a 10. O objetivo é 7.
