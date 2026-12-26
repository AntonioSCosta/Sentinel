# R4 — Gestão da companhia e progressão dos guerreiros

Assenta na R3 (PR #80). O jogo sai em inglês: os textos foram escritos e capturados em inglês primeiro, com tradução completa em pt-PT.

![Os homens](01-the-men.jpg)

## Auditoria: o que já existia

| Sistema | Na R3 | O que a R4 fez |
|---|---|---|
| Identidade | Cada homem já tinha id, nome, terra, traço, xp, vida, ânimo e grupo, e já entrava na batalha pelo id | Reutilizado. Acrescentados lealdade, ofício e folha de serviço |
| Experiência | Três graus. Todos os que iam à batalha ganhavam xp, mesmo sem lutar | Só ganha quem bateu ou foi atingido |
| Equipamento | Reservas e trocas já funcionavam. Na batalha mudava só uns pontos: um homem sem espada lutava como espadeiro | A arma na mão decide como o homem luta |
| Feridos | Tratamento e recuperação em aldeias | Reutilizado. Um ferido pode ser chamado à mesma |
| Deserção | Só pelo ânimo | Ânimo e lealdade. Quem sai ressentido leva as armas |
| Despojos | Entravam nas reservas sem escolha | Entram na mesma, uma vez, e depois decide-se a parte de cada um |
| Saves | v4, com campos opcionais | O mesmo formato. Os saves antigos ganham uma folha vazia |

Não há sistemas paralelos: `Company`, `Commands`, `Encounters` e o adaptador da batalha foram estendidos. Ficheiros novos de regras e janelas: `spoils.gd`, `pane.gd` (a janela base) e `spoils_panel.gd`.

## O que mudou

### Guerreiros

- Cada homem tem uma folha: quando chegou, batalhas, mortos, ferimentos, promoções e ofício. Os mortos e os desertores ficam no separador **The gone**.
- **Ofícios**, um por homem e para sempre, a partir de guerreiro (20 xp) e com a arma certa na mão:

| Ofício | Ganha | Perde |
|---|---|---|
| Spearman | defende mais, sofre menos | mais lento |
| Swordsman | bate mais forte, passa melhor pelos escudos | cansa-se mais |
| Skirmisher | mais dardos, mais dano à distância e em emboscada | sofre mais |
| Scout | a companhia vê mais longe, corre mais | bate menos |

- **Treino**: uma vez por dia, quatro horas e uma comida, e cansa toda a gente. Ensina os recrutas ou dá um ofício a um homem, nunca as duas coisas. Não faz veteranos. Feridos não treinam, e quem treina não está de emboscada.
- **Lealdade**: sobe com vitórias, partes justas e a defesa da terra de cada um. Desce com fome, derrotas, mortos da mesma terra e chamadas de feridos.

### Equipamento

Espadas, lanças, dardos, fundas, escudos e proteções mudam dano, bloqueio, velocidade, fôlego e número de arremessos. Uma arma que o homem nunca aprendeu custa-lhe força. As armas dos mortos só voltam se o campo ficar nosso.

### Despojos

![Relatório e divisão](03-spoils.jpg)

Depois de cada batalha abre-se o relatório: o que custou, o que trouxe, quem aprendeu. Por baixo, a divisão entre os homens, a aldeia onde estivermos e as nossas reservas. O efeito aparece antes de confirmar e é exatamente o que acontece.

Fechar a janela não decide nada. Os homens esperam dois dias, depois queixam-se, e ao quarto dia fica tudo nas reservas. Um saque pequeno não pede divisão: soma-se ao seguinte.

### Janelas

- Cruz no canto superior direito de todas as janelas dispensáveis: companhia, despojos, ajuda, sítios, resultados, abertura e conversas nas aldeias.
- Escape fecha uma coisa de cada vez. O tempo pára com uma janela aberta e volta ao que estava.
- O mapa por baixo não recebe cliques. Só há uma janela aberta de cada vez.
- O cartão de uma batalha à espera não tem cruz: é preciso combater ou retirar.

## Viriato

### Causas encontradas

1. Causava cerca de 15 vezes o dano por segundo de um soldado, a todos os que estivessem no arco.
2. Cada golpe atordoava todos os atingidos, e quem estava atordoado não respondia.
3. Recuperava o fôlego enquanto atacava, por isso podia clicar sem parar.
4. Alcançava mais longe do que uma espada romana.
5. Cada morte sua abalava muito a moral romana.
6. Nada na luta melhorava por ter os homens ao lado.
7. Tocar no carro e fugir ganhava um assalto em oito segundos.
8. Matar cinco romanos e mandar os homens embora contava como vitória, mesmo com Viriato morto.

### O que se fez

Golpes mais fracos e com menos alcance, só o primeiro atingido fica atordoado, atacar gasta fôlego, e quem o cerca acerta-lhe. Os homens a menos de 100 px dele batem 10 % mais forte e defendem-se melhor. A morte dele abala a companhia. O carro demora cerca de 12 segundos a descarregar. Na campanha, retirar só é vitória com o carro tomado. Os romanos não têm mais vida.

### Antes e depois

`tools/measure_viriato.gd`, batalhas reais no motor de combate, 8 sementes por linha. Viriato é jogado por mãos automáticas: «clica» nunca pára de atacar, «esgrima» recua, bloqueia e descansa, «capitão» luta junto dos homens.

| Sozinho contra | Clica: R3 → R4 | Esgrima: R3 → R4 |
|---|---|---|
| 1 | 100 → 100 % | 100 → 100 % |
| 2 | 100 → 100 % | 100 → 100 % |
| 3 | 100 → 25 % | 100 → 100 % |
| 5 | 100 → 0 % | 100 → 75 % |
| 8 | 75 → 0 % | 100 → 0 % |
| 12 | 38 → 0 % | 100 → 0 % |

| Companhia inicial contra uma patrulha de 16 | Vitórias | Mortos por Viriato | Companheiros mortos |
|---|---|---|---|
| Clica | 100 → 100 % | 12,1 → 8,3 | 0 → 0,4 |
| Esgrima | 100 → 100 % | 11,6 → 6,4 | 0,4 → 0,8 |
| Capitão | 100 → 100 % | 11,1 → 6,5 | 0 → 1,3 |
| Só ordens, sem o controlar | 100 → 88 % | 1,1 → 1,3 | 2,6 → 3,5 |

| Mesma patrulha, outros companheiros | Sem armas, recrutas | Companhia inicial | Veteranos com cota |
|---|---|---|---|
| Capitão, R3 | 100 % | 100 % | 100 % |
| Capitão, R4 | 13 % | 100 % | 100 % |
| Só ordens, R3 | 50 % | 50 % | 100 % |
| Só ordens, R4 | 0 % | 63 % | 100 % |

Na R3, quem controlava Viriato ganhava com quaisquer homens. Agora os homens decidem a batalha. Com os companheiros mandados embora, Viriato mata cinco dos 16 e morre.

**Fica para a R5:** controlado diretamente, Viriato ainda faz cerca de metade a dois terços das mortes. A causa já não é ele: os companheiros, comandados pela IA, matam devagar. Mudar isso é mexer na IA de combate.

## Equilíbrio

`tools/sim_war.gd --captain=…`, 8 campanhas por célula, plano de guerrilha, combates pelo adaptador de teste.

| Capitão | Desertores | Mortos | Prata no fim | Homens com ofício | Lealdade média no fim |
|---|---|---|---|---|---|
| Justo: a parte do costume | 4,9 | 4,9 | 22 | 4,4 | 42 |
| Guarda tudo, não treina | 7,1 | 4,8 | 125 | 0 | 33 |
| Generoso | 3,2 | 4,6 | 6 | 5,1 | 49 |
| Justo, e as armas que sobram a uma aldeia | 2,8 | 4,1 | 26 | 8,0 | 49 |

- Nenhuma divisão ganha em tudo: a prata que se guarda paga-se em homens.
- Sem gestão nenhuma, os 11 planos da R3 acabam como acabavam.
- No plano que arma Penedo, guardar tudo perdeu menos homens (2,0) do que dividir com justiça (4,6). O contexto pesa, e 8 campanhas são poucas para mais conclusões.

![Reservas](05-stores.jpg)

## Os primeiros dez minutos

No primeiro dia há quatro horas de treino e uma escolha: dar um ofício a um dos seis guerreiros, treinar os seis recrutas, ou pôr os homens a consertar os barcos de Vau. O primeiro combate traz feridos, arma por distribuir e, se houver saque, a primeira divisão.

## Desempenho

Medido lado a lado na mesma máquina, sem mais nada a correr.

| | R3 | R4 |
|---|---|---|
| Passo da campanha, média / p95 | 1,54 / 2,07 ms | 1,63 / 2,10 ms |
| Campanha nova | 7,6 ms | 8,3 ms |
| Gravar e ler | 229 ms, 261 KB | 242 ms, 265 KB |
| Passo de batalha com 25 / 75 / 150 homens | 0,95 / 4,69 / 15,31 ms | 0,96 / 4,66 / 15,58 ms |

Sem regressão que se note.

## Testes

44 suites do Godot, todas a passar: as 41 que vinham da R3 e três novas. (O PR da R3 fala em 42; os ficheiros são 40, mais `run_tests`.)

- **Novos:** `test_management` (145 verificações: identidade, xp, treino, ofícios, armas, feridos, mortes, deserção, sincronização com a batalha, despojos uma só vez, saves novos e antigos, textos nas duas línguas, janelas), `test_viriato` (8) e `test_companions` (2).
- **Vistos a falhar:** cinco regras foram estragadas de propósito numa cópia e a bateria apanhou as cinco. A vitória por fuga e o relatório que saía do ecrã também foram vistos a falhar antes da correção.
- **Alterado um teste antigo:** o do painel de um sítio longínquo contava a cruz como uma ação. Continua a exigir que todas as ações estejam desativadas.
- **Em janela, com rato e teclado simulados sobre os botões reais:** abertura → companhia → ofício → emboscada → batalha real → relatório → reservas → gravar e ler. E um comboio atacado ao lado de Vau, em português a 1280×720 e em inglês a 1600×900, até à divisão.

## Decisões tomadas sem perguntar

- Quatro ofícios, um por homem, sem volta atrás.
- Os despojos entram logo nas reservas e só depois se dividem. Assim, fechar a janela não perde nem duplica nada.
- Um saque pequeno não pede divisão.
- Os homens esperam em média um terço do valor.
- A aldeia só recebe se lá estivermos.
- Um ferido chamado perde lealdade.
- O tempo pára enquanto uma janela está aberta.
- Retirar deixou de contar como vitória na campanha.

## Limitações

- Ninguém jogou isto ainda.
- As batalhas em janela foram jogadas por um guião, não por uma pessoa. Se Viriato é agradável de controlar com menos fôlego, só o playtest diz.
- No comboio ao lado de Vau, o encontro foi colocado à mão; a batalha e a divisão são as reais.
- Os combates da tabela de equilíbrio vêm do adaptador de teste, que só conhece parte do efeito dos ofícios.
- A companhia inicial ganha quase sempre a uma patrulha de 16. A dificuldade vem das perdas, não da derrota.
- A 1280×720 as letras mais pequenas da janela da companhia leem-se mal. A 1600×900 leem-se bem.
- Terrenos, inimigos e situações de batalha continuam os da R3. Estão fora da R4.

## Avaliação crítica

**Cria decisões:** quem recebe o único ofício do dia; chamar um ferido ou ir com menos um; dar comida aos homens, à aldeia ou guardá-la quando há fome; perder um veterano, que vale bem mais do que o voluntário que o substitui.

**Arrisca ser só tarefa:** treinar os recrutas é um clique por dia sem grande dúvida. Dar a melhor espada ao melhor espadeiro é óbvio. «A parte do costume» resolve a divisão num clique, e muitos vão usá-la sempre.

**O que não resolve:** a gestão dá peso às batalhas, mas as batalhas continuam parecidas umas com as outras. Se o playtest voltar a dizer que não há diversão, a causa mais provável está aí, e é a prioridade que eu daria à R5: situações de combate diferentes, companheiros mais eficazes, bandidos e defesa de aldeias.

## Experimentar

Abrir `Play-Eagles-Road.bat` na pasta `experiments/godot-sentinel-2d` e carregar em **Begin**.

1. **Tab** abre a companhia. Escolher um homem com dois losangos e dar-lhe um ofício.
2. Ir para a estrada e carregar em **Lie in ambush**.
3. Combater com Viriato ao lado dos homens. Depois tentar sozinho.
4. Ler o relatório e dividir o saque.
5. **Escape** ou a cruz fecham qualquer janela. F5 grava e F9 carrega.
