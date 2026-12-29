# R5B — Defender aldeias, atacar o acampamento

Assenta na R5A (PR #82). O jogo sai em inglês: os textos foram escritos e capturados em inglês primeiro, com tradução completa em pt-PT.

![A defesa de uma aldeia](04-village-fight.jpg)

## O que mudou para quem joga

### Defender uma aldeia

![A ameaça no mapa](01-the-threat.jpg)

*Antes: um mensageiro traz a notícia. Aqui Ribeira, numa campanha normal, ao terceiro dia.*

Roma já mandava buscar tributo e castigar aldeias, mas a luta era num campo qualquer. Agora é entre as casas.

1. **A ameaça chega como antes:** uma notícia no mapa diz quem vem e a que aldeia. Os homens saem mesmo da guarnição: enquanto estão fora, o acampamento fica mais fraco.
2. **Há escolha:** marchar e chegar antes deles, chegar a meio, ou não ir.
3. **Chegar antes vale a pena.** As pessoas já vão a caminho do pátio do chefe e os homens da aldeia que confiam em nós lutam connosco. Quem chega tarde encontra casas a arder e gente presa.

| | Vêm castigar | Vêm buscar o cereal |
|---|---|---|
| O que fazem | Queimam casa a casa e levam quem apanham | Carregam o celeiro e vão-se embora |
| Homens | 24 | 16 (14 numa requisição) |
| Ganha-se | Travá-los antes de queimarem metade da aldeia | Impedir que saiam com o cereal, ou tirar-lho no caminho |
| Outra saída | Tecla **N**: mandar as pessoas embora pela estrada mais livre. Salvam-se as pessoas, perdem-se as casas | Retirar |

Os romanos têm trabalho para fazer e matar a companhia não faz parte dele. Viram-se contra quem se aproxima e depois voltam ao trabalho. Quando acabam, marcham para fora do mapa.

**O que fica na campanha:** cereal, famílias, homens da aldeia mortos, confiança, medo de Roma, capacidade de recrutar, e a lealdade dos guerreiros que nasceram ali. As perdas são na medida do que aconteceu na batalha: metade das casas salvas é metade do castigo.

![O cartão](02-village-card.jpg)

![Antes do combate](03-village-before.jpg)

*Antes: a companhia e os homens da aldeia chegaram primeiro. As pessoas correm para o pátio do chefe.*

![Uma aldeia perdida](05-village-lost.jpg)

*Durante, no caso perdido: mandámos as pessoas embora e uma casa já arde.*

![Depois](06-village-report.jpg)

*Depois: o que custou, o que Vau perdeu, o que ganhámos.*

### Atacar o acampamento

![O acampamento](09-camp-fight.jpg)

Castra Alta tem agora a ordem **Attack the camp**. É um acampamento de marcha romano: fosso, paliçada, quatro portas, tendas, a tenda do comandante no meio e os víveres junto à porta leste.

| | Tomar o pátio do comandante | Queimar os víveres |
|---|---|---|
| Como | Aguentar o pátio 12 segundos e vencer a guarnição | Três homens 20 segundos nos víveres, e sair |
| Acampamento | Cai. A guarnição que sobra é a que fugiu | Fica de pé e passa fome |
| Víveres | Cada homem traz 4 rações, o resto arde | Cada homem que lá esteve e saiu vivo traz 2, o resto arde |
| Roma | Muito mais atenção | Mais atenção |
| Aldeias | Mais confiança | Alguma confiança |

- **O lado por onde se chega no mapa é a porta onde a batalha começa.** Sul é a porta principal. Leste fica ao pé dos víveres. Norte fica atrás do comandante.
- **De noite** as sentinelas veem a metade da distância e as tendas demoram 34 segundos a formar, em vez de 14.
- **Depois do alarme** a guarnição junta-se onde é precisa, e deixa as outras portas mais fracas.
- **O cartão só diz o que se sabe.** Sem ter vigiado o acampamento, não diz quantos homens lá estão.
- **Não se pilha duas vezes.** O que há para levar são os víveres que o acampamento tem mesmo. A confiança e a fama contam na medida do que lá estava: tomar um acampamento com um homem não impressiona ninguém.

![O cartão do acampamento](07-camp-card.jpg)

![Diante da porta leste](08-camp-before.jpg)

![Depois do ataque](10-camp-report.jpg)

*Depois de uma retirada: oito mortos, oito rações trazidas, vinte e duas queimadas, e o acampamento de pé.*

## O que foi reutilizado

| Sistema | De onde vem |
|---|---|
| A aldeia | `VillageLayout` e `VillageLook`, os mesmos da aldeia que se visita (V0.10a). É a mesma aldeia, com as mesmas casas |
| Ameaças, avisos, relatórios | A simulação de Roma que já existia. Acrescentada a reunião de homens no acampamento antes de sair |
| Motor de combate | O da R5A. Duas missões novas, cada uma no seu ficheiro: `VillageWatch` e `FortWatch` |
| Homens, equipamento, feridos, experiência, despojos | R4, sem regras novas |
| Arte do acampamento | A de Roma da V0.9a. O chão novo é feito por `tools/build_roman_fort.py` |

**Mudanças de arquitetura:** o motor passa a poder entregar as ordens dos romanos e o fim da batalha a um objeto do lugar (`sim.place`). Fora destes dois casos não há objeto, e nada muda. O pedido de batalha ganhou dois blocos opcionais e um tipo novo, `assalto-forte`: estão em [BATTLEFIELD-CONTRACT-V06.md](../BATTLEFIELD-CONTRACT-V06.md).

## Equilíbrio, como foi medido

Batalhas no motor real, com guiões a jogar. **Nenhuma pessoa jogou isto.** «Só ordens» manda os grupos e deixa Viriato com a companhia. «Mãos rápidas» põe um guião a lutar com Viriato sem hesitar: é o melhor caso, um jogador fica entre os dois.

Só ordens, seis batalhas por linha, 13 guerreiros:

| | Companhia inicial | Companhia bem armada e veterana |
|---|---|---|
| Aldeia, 24 vêm castigar | 3 vitórias em 6, 8,7 mortos | 6 em 6, 4,8 mortos |
| Aldeia, 16 vêm pelo cereal | 2 em 6, 8,8 mortos | 6 em 6, 1,8 mortos |
| Acampamento com 24, porta leste, tomar | 0 em 6 | 2 em 6 |
| Acampamento com 24, porta leste, queimar | 0 em 6 | 3 em 6 (duas acabam com o acampamento tomado) |

Mãos rápidas, companhia inicial, três batalhas por linha:

| Acampamento | Resultado |
|---|---|
| 18 homens, porta sul, tomar | 3 em 3, 4 a 6 mortos |
| 24 homens, porta sul, tomar | 3 em 3, 5 a 9 mortos |
| 24 homens, porta leste, tomar | 0 em 3 |
| 24 homens, porta leste, queimar | 3 em 3, 2 a 8 mortos |
| 30 homens, porta sul, tomar | 0 em 3 |

- **Os homens contam agora muito mais do que antes.** Com as mesmas ordens, uma companhia bem armada e veterana passa de cinco defesas ganhas em doze para doze em doze, e de perto de nove mortos para cinco ou menos.
- **O momento de atacar também.** Na campanha seguida em janela, o acampamento tinha 18 homens ao quarto dia, porque os outros tinham ido buscar tributo e não voltaram. A companhia ganhou. Noutra tentativa esperou até ao décimo dia, encontrou 30 e foi desfeita.

![A campanha seguida](11-natural-campaign.jpg)

*Uma campanha normal, sem nada preparado: Ribeira defendida ao terceiro dia, Castra Alta tomada na noite seguinte.*

- **Viriato sozinho não toma o acampamento.** Mata 8 de 24 e morre. Mas com mãos rápidas e a companhia ao lado chega a fazer mais de metade das mortes. É a limitação já conhecida da R4.
- **O número de batalhas é pequeno.** Diferenças de uma ou duas vitórias não querem dizer nada.

### Na campanha

Onze estratégias automáticas, oito campanhas cada uma, continuam a acabar de maneiras diferentes. Uma décima segunda, nova, defende aldeias e ataca o acampamento: perde 5 em 8. Roma manda quase sempre 3 a 7 expedições por campanha, por isso há sempre aldeias para defender.

Foi essa estratégia que mostrou um abuso, já corrigido: tomar vezes sem conta um acampamento quase vazio dava sempre a mesma confiança em todas as aldeias.

## Testes

Bateria completa no estado final: **46 de 46 conjuntos** passam, e os 96 testes de campanha também. Nenhum teste antigo foi alterado. O novo é `test_places`, com 104 verificações:

| Parte | O que verifica |
|---|---|
| Terreno | 54 aldeias e 16 acampamentos: ninguém dentro de paredes, todos os grupos chegam às saídas e aos objetivos |
| Aldeia | Vitória, derrota, retirada, pessoas salvas, cereal recuperado, a mesma batalha acaba sempre da mesma maneira, os romanos acabam o trabalho e vão-se embora se ninguém os travar |
| Acampamento | Tomar, queimar e sair, falhar, retirar, alarme de noite, Viriato sozinho não chega |
| Campanha | Perdas na medida da batalha, rações e homens conservados, resultado aplicado uma só vez, resultados impossíveis recusados, gravar e ler com a batalha à espera, saídas de homens da guarnição, quando se pode atacar |
| Textos | Inglês e pt-PT completos |

- Um teste de tempo dos antigos («um passo do mundo em menos de 2 ms») falha com seis processos ao lado (2,6 ms). Sozinho passa, três vezes em três. Já acontecia na R5A.
- O CI do GitHub não corre testes do Godot, só os da versão web.

**Em janela**, cinco sessões automáticas no jogo real, com os botões carregados por um guião: aldeia salva, aldeia abandonada, acampamento tomado, víveres queimados e retirada, e uma campanha normal seguida, com as duas batalhas a aparecerem por si e o jogo gravado e lido no meio.

**Erros que os testes e as sessões apanharam, já corrigidos:**

- Viriato não conseguia sair do campo em nenhum dos dois lugares.
- O alarme do acampamento tocava sempre no primeiro instante.
- Uma linha romana podia ficar parada para sempre diante de homens a vacilar, e a batalha não acabava.
- As pessoas mandadas embora iam às vezes direitas à estrada com mais romanos.
- Escolher o acampamento no mapa dava erros na consola.
- Vindo do norte, a companhia aparecia na porta sul.

## Desempenho

`tools/perf_battle.gd`, em janela, 1600 × 900, GTX 1060, sem sincronização vertical, sem mais nada a correr.

| Romanos | Pessoas | Aldeia | Acampamento |
|---|---|---|---|
| 16 | 29 | 138 | 150 |
| 24 | 37 | 122 | 142 |
| 36 | 49 | 89 | 120 |
| 50 | 63 | 79 | 98 |
| 75 | 88 | 62 | 74 |

*Quadros por segundo, em média.* A campanha usa hoje até 37 pessoas numa aldeia (43 com os homens da terra) e 43 no acampamento. Abrir a batalha leva 230 a 430 ms.

## Repetir

Na pasta `experiments/godot-sentinel-2d`, com o Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --path . --script res://tools/test_places.gd
& $godot --headless --path . --script res://tools/play_places.gd -- --place=fort --company=good --side=north --seeds=4 --plan=storm
& $godot --headless --path . --script res://tools/sim_war.gd -- --seeds=8 --plan=warden
& $godot --path . --script res://tools/capture_places.gd -- --only=natural --out=C:/Temp/sentinel
& $godot --path . --script res://tools/perf_battle.gd -- --window --ground=camp
```

## Decisões tomadas sem perguntar

- **Só Castra Alta se pode atacar.** É o único acampamento do vale. A campanha maior fica como estava.
- **As expedições saem da guarnição.** Antes eram a patrulha de sempre, com oito homens. Agora juntam-se mais no acampamento, e faltam lá enquanto andam fora.
- **Expedições de 24, 16 e 14 homens.** Com menos, a companhia inicial ganhava quase sempre.
- **Perder uma aldeia** tira até 8 de lealdade aos homens que nasceram lá; salvá-la dá até 10.
- **Queimar os víveres e sair conta como retirada**, mas não como derrota: não se perde comida nem moral.
- **A campanha continua se Viriato morrer**, como já acontecia. Não mexi nisso.

## Limitações

- **Ninguém jogou isto ainda.**
- Com muita gente, a luta fecha-se num monte e é difícil distinguir quem é quem.
- A noite ajuda pouco: dá mais tempo antes de as tendas acordarem, mas com poucas batalhas medidas não vi uma vantagem clara.
- O acampamento é sempre o mesmo desenho; mudam a porta, a guarnição, os víveres e a hora.
- A aldeia tem dois caminhos de entrada, por isso as defesas parecem-se ao fim de algumas.
- Ao fim de 420 segundos no acampamento a companhia retira-se por si, sem ter de sair pela porta.
- Depois de um ataque com todos feridos, ficar ali custa homens: as patrulhas levam-nos. É uma regra antiga, mas pesa mais agora.
- O painel de preparação diz «Ambush preparation» também quando se defende uma aldeia.

## Experimentar

```powershell
git -C C:\Users\joseb\sentinel-v08-playtest switch feat/r5b-battle-variety
```

```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe" --path "C:\Users\joseb\sentinel-v08-playtest\experiments\godot-sentinel-2d"
```

1. **Begin**, depois **Wait for news** até aparecer «… is threatened by Patrol …». Costuma ser nos primeiros três dias.
2. Clicar na aldeia ameaçada e deixar a companhia chegar. Aceitar o combate.
3. **N** manda as pessoas embora. **V** retira os grupos; Viriato sai com **E** numa das saídas.
4. Recrutar e comprar comida na aldeia, e ir para leste, até Castra Alta. **Watch** diz quantos lá estão.
5. **Attack the camp**. Experimentar outra porta: ir para o outro lado do acampamento antes de atacar.
