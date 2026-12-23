# R3 — Qualidade da campanha

Parte da R2 (PR #79). O jogo sai em inglês: os textos foram escritos e capturados em inglês primeiro, com tradução completa em pt-PT.

![Abertura](01-opening.jpg)

## O que mudou

### Gestão da companhia (do PR #78, integração seletiva)

- Marchar de noite ou acampar, ração inteira ou meia, em dois botões no painel da companhia.
- Uma aldeia amiga partilha a comida durante três noites. Depois disso cansa-se, e a confiança baixa.
- Os feridos podem ficar numa aldeia amiga e voltam quando a companhia lá passa. Se Roma a castigar, encontra-os.
- Tudo o que uma aldeia dá sai da reserva dela, e nunca abaixo da reserva de inverno.
- Adaptado ao vale: tratar feridos demora quatro horas por etapa, em vez de uma. Quem jurou trata-os com a própria comida enquanto a tiver; depois gasta-se a nossa.

### Os primeiros dez minutos

- A abertura diz quem é Viriato, o que Roma quer, em que prazo, e as três maneiras de o mandar para casa.
- Uma frase sob a linha do topo diz o que está em jogo agora. Não diz que resposta dar.
- Depois de cada resposta a um chefe aparece o que mudou na confiança e no medo de cada comunidade.

### Diplomacia

Depois de desembarcar, Vetílio corteja uma comunidade jurada de cada vez, nunca aquela sobre a qual marcha. Há três dias para lá ir:

- **igualar a oferta**: 20 de prata na Ribeira, 12 de comida no Vau, três armas em Penedo;
- **lembrar Galba**: de graça, quatro horas, uma só vez por comunidade, e só se confiarem em nós;
- **não ir**: perde-se o juramento. Se o pretor estiver sem pão, a oferta cai por si.

A guerrilha ajuda assim a diplomacia, e a diplomacia precisa de comida, prata e armas.

![Roma oferece](04-rome-offers.jpg)

### Guerrilha, fome e esperas

- Cada carro perdido antes do desembarque são três homens que Vetílio não traz.
- Castra Alta já não acumula pão sem limite. Um forte cheio pede homens, não comida.
- Os dias de fome do pretor somam-se: três acabam a campanha. A dica da linha do topo mostra a conta.
- «Wait for news» acelera três vezes ao fim de 12 horas sem notícias. Qualquer notícia continua a pará-lo.

## Defeitos encontrados e corrigidos

| Defeito | Causa |
|---|---|
| `test_micro` falhava há várias versões | Quem tomava o carro e desfazia a escolta perdia por «tempo esgotado» se não retirasse |
| Atacar comboios tornava Vetílio mais forte do que não fazer nada | O forte com menos homens comia menos e recebia carros cheios na mesma |
| Vetílio perseguia um bando parado até morrer à fome | A perseguição nunca olhava para o pão |
| Erro ao aplicar uma batalha | Contacto à meia-noite e deserção no mesmo instante: o pedido nomeava um homem que já não estava |
| «Scenarios» no fim de uma batalha da campanha | Botão do jogo livre |
| Painel da companhia tapado pela linha do topo; notícias da campanha anterior depois de recomeçar | Posição fixa; faixa nunca limpa |
| «not now» sem explicação, «1 days», «Camalus»/«Camalo» | Textos |

## R2 e R3 com as mesmas sementes

`tools/sim_war.gd`, 8 sementes por plano. São planos automáticos: 6 s por decisão, 150 s por combate, combates pelo adaptador de teste. Não é tempo de pessoas.

| Plano | R2: finais | R3: finais | Minutos | Maior espera (pior caso) |
|---|---|---|---|---|
| Diplomacia | 8 portas fechadas | 1 portas fechadas, 2 fome, 5 dividido | 23 → 28 | 26 → 26 s |
| Recusa | 4 coluna desfeita, 4 dividido | 3 fome, 5 dividido | 27 → 26 | 48 → 16 s |
| Guerrilha | 6 desfeita, 1 portas fechadas, 1 dividido | 4 desfeita, 1 fome, 3 dividido | 51 → 54 | 72 → 53 s |
| Armas a Penedo | 6 desfeita, 2 portas fechadas | 4 desfeita, 3 fome, 1 perdido | 50 → 46 | 72 → 28 s |
| Fome | 6 desfeita, 2 dividido | 2 desfeita, 1 fome, 4 dividido, 1 perdido | 55 → 44 | 238 → 37 s |
| Só estrada | 5 submetido, 3 dividido | 3 submetido, 1 fome, 4 dividido | 54 → 32 | 103 → 24 s |
| Passeio | 6 submetido, 2 dividido | 7 submetido, 1 dividido | 24 → 24 | 23 → 15 s |
| Nada | 7 submetido, 1 dividido | 8 submetido | 12 → 7 | 48 → 24 s |

O final pela fome passou de 0 em 64 para 11 em 64. A diplomacia passou de 73 para 96 decisões por campanha.

Boa parte da descida nas esperas vem de o tempo correr mais depressa, não de haver mais emboscadas.

## Cinco jogadores

Cada perfil jogou 8 sementes em simulação e uma campanha em janela, em inglês. Nessas campanhas os combates foram resolvidos pelo adaptador de teste. À parte, uma batalha real foi jogada do princípio ao fim por um guião.

| Jogador | Resultado em 8 | O que mostrou |
|---|---|---|
| Novo: só segue a frase do topo | 3 vitórias, 5 dividido | A frase chega para não perder o vale |
| Diplomático | 3 vitórias, 5 dividido | Acaba com 7 homens em média: esquece-se de os alimentar |
| Guerrilha | 5 vitórias, 3 dividido | 13 combates em 54 minutos |
| Cuida dos homens | 8 dividido | Acaba com 19 homens, nunca ganha nem perde |
| Imprudente | 8 bandos perdidos | Cerca de 18 minutos. Foi quem encontrou o erro da deserção |

## Limitações

- Ninguém jogou isto ainda. Se é divertido, só uma pessoa pode dizer.
- A diplomacia continua curta: 28 minutos no modelo.
- Dar armas a Penedo é o plano mais forte: 7 vitórias em 8.
- Cuidar só dos homens dá sempre o final intermédio.
- No vale as distâncias são curtas, e acampar à noite pesa pouco.
- Os números do equilíbrio vêm de 8 sementes por plano; diferenças de uma ou duas campanhas não querem dizer nada.

## Decisões tomadas sem perguntar

- Vetílio desiste à sexta recusa, e não à quarta. Cada recusa custa-lhe dois homens, e não três.
- O pretor traz mais homens de base (24 em vez de 16), porque agora cada carro lhe tira três.
- As ofertas de Roma são a única mecânica nova. O resto são regras que já existiam.
- Deixar feridos é possível em qualquer aldeia amiga do vale. No PR #78 só o era quando faltava comida.

## Experimentar

Abrir `Play-Eagles-Road.bat` na pasta `experiments/godot-sentinel-2d` e carregar em **Begin**. Se abrir uma gravação antiga, começar uma campanha nova para ver as regras da R3 desde o início.
