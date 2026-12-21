# V0.10b.1 — Liderar a companhia

Decisões de gestão com consequências, ditas em frases e metidas nos elementos que já existiam. Base: `experiment/sentinel-v05b-guerrilla-warfare` (`1365dc9`, com o PR #77). `main` e V0.5c intocadas.

## Auditoria (antes de mudar)
| Sistema | Existia | Faltava | Decisão |
|---|---|---|---|
| Aptos, feridos, moral, fadiga, comida, equipamento | tudo, por guerreiro ou da companhia | ninguém o resumia; o jogador lia 39 barras | reutilizar; dizer em frases |
| Marcha | contínua, dia e noite, com fadiga e penalização noturna | parar todas as noites obrigava a clicar todos os dias | ordem permanente |
| Descanso e cura | campo 8/dia, refúgio 14/dia; no vale, curar por hora com comida | o jogador não sabia por que um sítio era melhor, nem quanto demorava | explicar com os mesmos números da simulação |
| Provisões e carga | consumo por 12 homens, capacidade por homem | os feridos carregavam como os outros; não havia forma de poupar | carga só dos aptos; meia ração |
| Aldeias | posturas, reserva de inverno, serviços | uma aldeia com fome acolhia a companhia; ficar para sempre não custava nada a ninguém | hospitalidade com limites |
| Feridos | iam sempre atrás, a atrasar a marcha | nenhuma decisão depois de uma batalha má | podem ficar com amigos |
| Recrutas, prioridades, posturas de marcha | existiam | «preservar», «mobilidade» e «preparar» seriam só rótulos | não acrescentados |

## O que o jogador decide
1. **Marchar de noite ou acampar.** Num percurso longo: 53 h com fadiga até 51, ou 58 h com fadiga até 16. Saindo às 20h, marchar de noite chega 6,5 h antes. Depois de ver ou ouvir que alguém a persegue, a companhia não acampa durante 3 h (o tempo que os romanos mantêm uma perseguição sem contacto). Só conta o que ela sabe.
2. **Ração inteira ou meia.** A comida dura o dobro; as feridas curam a metade do ritmo e a moral desce 2 por dia.
3. **Onde descansar.** Uma aldeia amiga põe metade da comida na mesa (comprometida, toda), só do que tem acima da reserva de inverno. À quarta noite seguida, cada noite custa 2 de confiança; as noites longe são perdoadas uma a uma. Roma sabe quem abrigou o bando.
4. **Levar os feridos ou deixá-los.** Cada um come 0,5 por dia do que a aldeia tem **acima da reserva de inverno**, os mais feridos primeiro, e só quem come sara (ao ritmo do refúgio). Aldeia com fome ou sem excedente não alimenta ninguém. Voltam quando a companhia lá passa. Se Roma castigar a aldeia, perdem 30 de vida e os mais fracos morrem. Se ela arder ou passar para Roma, ficam escondidos, sem comida nem cura, até a companhia os ir buscar. Viriato nunca fica.

A fome sozinha deixou de pôr homens abaixo do limiar de combate: uma companhia faminta fica fraca, mas pode agir. Valores em `world_rules.json`, secção `care`.

## Situações (teste `situations`)
| | O que o jogo diz | O que se pesa |
|---|---|---|
| A saudável | todos podem combater, comida para 20 dias | nada obriga a parar |
| B cansada | exaustos, 27 h de descanso; Vau acolhia-nos | parar já, ou marchar mais devagar e perder moral |
| C feridos | 8 de 13 aptos; marcha −15%; 2 dias para os pôr de pé; carga a mais | dias aqui, ou caminhar até melhor sítio |
| D pouca comida, aldeia amiga | comem todos à mesa deles, 3 noites | poupar comida, gastar a hospitalidade |
| E aldeia com fome | «também passa fome, não pode cuidar de ninguém» | ajudar, ou procurar outra |
| F perseguida | patrulha vista a 2 km; não acampa | afastar-se cansada, ou lutar |
| G depois do desastre | 7 de 13 aptos, exaustos | seis dias num refúgio recuperam a companhia |

## Interface
- **Acrescentado:** um parágrafo e duas ordens no painel da companhia; frases no aviso de «Descansar» e no painel do lugar; «Deixar os feridos», só quando há feridos (no vale, só quando a comida não chega para os curar); «acampada até de manhã» na barra. Nenhum painel novo.
- **Retirado:** as três barras e os três números por guerreiro (39 + 39 com 13 homens), agora na dica do cartão. O cartão só diz o que foge ao normal: ferido, dorido, a perder o ânimo, sem arma. A linha de instruções passou para a dica do botão de grupo.
- **Tradução:** ações das aldeias, recusas e grupos em pt-PT, que apareciam em inglês.

![companhia](antes_depois_companhia.jpg)
![descansar](antes_depois_descansar.jpg)
![aldeia](aldeia_amiga.jpg)
![feridos](feridos_ao_cuidado.jpg)
![noite](acampada_de_noite.jpg)
![vale](vale_aldeia.jpg)

## Equilíbrio (`tools/sim_company.gd`, região, batalhas pelo substituto dos testes)
| Estratégia | Dias, sementes | Resultado |
|---|---|---|
| Viver numa aldeia, num refúgio ou no campo | 60, 3 | 1 a 4 homens; fome e deserção |
| Marchar sem parar | 60, 3 | 1 a 2 homens, quase nenhum apto |
| Atacar tudo | 60, 3 | 1 a 9 homens, muitas mortes |
| Cauteloso, sem as novas ordens | 60, 8 | média 7,9 homens, fama 62 |
| Capitão, com as novas ordens | 60, 8 | média 8,6 homens, fama 84 |
| Vizinho: evita todas as batalhas que pode | 120, 8 | 8 a 13 homens em 5 de 8; nas outras 1 ou 2 |

São robôs simples: mostram que nenhuma estratégia repetida domina, não que o jogo é divertido.

## Gravações
Campos opcionais (`mending`, `night_camp`, `short_rations`, `guest_nights`) com valor por omissão: a versão 4 mantém-se e gravações antigas continuam. A validação recusa um guerreiro que esteja em dois sítios.

## Desempenho
Um tick da simulação: 1,36 ms (base 1,37 ms). Texto do painel do lugar: 0,28 ms por quadro, só com o painel aberto e a companhia ferida, cansada ou com pouca comida.

## Limitações e riscos
- A cena principal (vale, 14×11 km) mostra pouco disto: lá os feridos curam-se em horas e quase não há viagens de vários dias. As decisões vivem na região (`-- --r2h`).
- Se é mais interessante, só um playtest humano o diz. Os valores são de partida.
- Uma semente (3) do capitão acaba mesmo assim com 2 homens.
- A refeição da aldeia conta-se à meia-noite: chegar pouco antes também conta como uma noite.
- As etiquetas do mapa do vale («Tending wounds», «Exposed on road»), os nomes dos grupos e muitas descrições de lugares continuam só em inglês.
- A altura do aviso só se verifica nas capturas: em modo sem janela, o defeito que teve não aparecia.

## Verificar
```
godot --headless --path . -s res://tools/test_company.gd
godot --headless --path . -s res://tools/sim_company.gd -- --only=captain --seeds=147,1
godot --path . --rendering-driver opengl3 -s res://tools/capture_company.gd -- --out=DIR [--locale=pt-PT] [--valley]
```
