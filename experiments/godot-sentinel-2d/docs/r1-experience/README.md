# R1 — Auditoria da experiência e redesenho do ciclo fundamental

22 de dezembro de 2026. Documento de design. Nada foi implementado: código, equilíbrio, assets e ramos ficaram como estavam.

## Resumo

**O SENTINEL simula uma guerra, mas não dá ao jogador uma campanha.** Há aldeias, comboios, patrulhas, fome, medo e feridos a funcionar. Falta o que transforma isso em jogo: um fim a alcançar, escolhas que mudem o mapa e um adversário com intenções legíveis.

As três causas principais:

1. **Não há objetivo nem vitória.** O único fim programado é ficar sem nenhum guerreiro.
2. **As escolhas quase não deixam marca.** Ajudar uma aldeia no primeiro dia vale, 20 dias depois, +2 de confiança e mais nada.
3. **Roma reage a um número, sem um plano.** E acaba por deixar de ser ameaça sem que o jogo o diga.

**Recomendação:** parar de acrescentar sistemas. Provar, no vale que já existe, uma campanha de uma hora com princípio, meio e fim: três comunidades, um pretor com nome e um prazo. Só depois alargar o mapa. Manter o 2D e adiar o 3D.

A peça que mais poupa trabalho já está no repositório. O jogo antigo em JavaScript tem um pretor com nome, uma Roma que aprende os hábitos do bando, tributo que se paga ou se recusa e condições de vitória. Nada disso passou para o Godot.

### Como ler
- **[V] Verificado:** medido, visto em janela ou lido no código.
- **[H] Hipótese:** a minha interpretação ou proposta. Precisa de pessoas a jogar.

### Versões analisadas
| | Integrada | PR #78 |
|---|---|---|
| Código | conteúdo do PR #77 (`6a04a36`, integrado em `1365dc9`) | `14ed461` |
| Acrescenta | — | marcha noturna ou acampamento, meia ração, hospitalidade, feridos ao cuidado de aldeias |
| Desempenho [V] | — | igual |
| Ritmo da primeira hora no vale [V] | 145 ordens, 11 combates | 150 ordens, 11 combates |

**O PR #78 melhora a gestão da companhia, mas não toca nas três causas acima.** Salvo indicação, tudo o que se segue vale para as duas versões, e os números são do PR #78.

O jogo tem dois cenários. O **vale** (14 × 11 km, 6 lugares) abre por omissão. A **região** (280 × 256 km, 48 lugares) abre à parte. Não sei em qual deles o jogador passou mais tempo, e isso pesa na leitura das notas: «mapa vazio» descreve sobretudo a região.

---

## 1. Diagnóstico

### 1.1 Das queixas às causas
| Queixa | O que encontrei | |
|---|---|---|
| Falta de objetivos | `state.over` só recebe `"defeat"`, e só com zero guerreiros. Não há vitória, prazo nem missão. | [V] |
| Decisões pouco importantes | Testei 6 escolhas iniciais em Vau, 3 sementes, 20 dias (secção 1.2). Só o recrutamento se distingue de não fazer nada. | [V] |
| Aldeias demasiado semelhantes | As 24 povoações oferecem a mesma lista de ações; só 2 têm uma própria, o ferreiro. Diferem em preço, recrutas, refúgio e rumores, mas isso não muda o que lá se faz. | [V] |
| Roma pouco interessante | As patrulhas seguem rotas fixas, e a escalada depende de um valor de 0 a 100. Não há nome, plano nem aprendizagem. | [V] |
| Demasiado tempo à espera | A companhia está em marcha 69% do tempo de mapa no vale e 82% na região. | [V] |
| Falta de acontecimentos | Há muitos, mas não pedem resposta: cerca de 14 registos por cada ordem dada na região. | [V] |
| Mapa vazio | Em média 2,5 lugares por ecrã na região, contando aquele onde estás. O vizinho mais próximo fica a 26 km. | [V] |
| Falta de progressão | Os guerreiros ganham experiência; a resistência, enquanto rede, não cresce. | [V] |
| Mundo pouco vivo | Não há música nem som ambiente: existem 15 efeitos sonoros curtos. As mudanças do mundo chegam por texto. | [V] |
| Aspeto pouco profissional | Texto de desenvolvimento à vista, inglês e português misturados, até 14 botões por aldeia (secção 1.6). | [V] |

### 1.2 As escolhas não deixam marca [V]
Estado de Vau, no vale, 20 dias depois de uma única escolha, com a companhia afastada da aldeia:

| Escolha no dia 1 | Confiança | Comida da aldeia | Resto do mundo |
|---|---|---|---|
| Nada | 50 | 43 | — |
| Ajudar durante 4 horas | 52 | 43 | igual |
| Dar 10 de comida | 51 | 53 | igual |
| Comprar 10 de comida | 50 | 33 | igual |
| Reunir conselho | 50 | 43 | igual |
| Perguntar por notícias | 40 a 50 | 38 a 43 | igual em 2 de 3 sementes |
| Recrutar 3 | 38 a 46 | 34 a 43 | Ribeira perde até 10 de confiança |

O recrutamento é a única com peso, porque traz homens e custa confiança. As restantes variações coincidem com a perda de confiança de um tributo que calhou noutra aldeia, por sorteio [H]. O teste isola uma escolha de cada vez; muitas repetidas acumulam-se. Mas é esse o problema: o jogo pede repetição, não decisão.

**Porquê:** a confiança é um número com cinco patamares. Entre patamares nada muda e, ao subir, ganha-se mais do mesmo.

### 1.3 Roma [V]
- **Desgasta-se sem ninguém reparar.** Quando uma patrulha é refeita, os homens saem da guarnição, e nada os repõe. O forte do vale passa de 30 para 22 e depois para 14; a partir daí não refaz mais nenhuma. É a única vitória estratégica possível, e o jogo não a comunica.
- **Manda patrulhas-fantasma.** Uma patrulha reduzida a 1 homem continua a fazer a ronda e até a sair em incursão contra uma aldeia, porque só se refaz depois de destruída.
- **Deixa de ser perigosa quando perdes.** No vale, se nenhum guerreiro estiver apto, o contacto é ignorado (`encounters.gd:28`). Vi duas patrulhas coladas à companhia, a 0,0 km, durante mais de dez dias, sem nada acontecer. (No teste, a companhia não descansava e tinha comida garantida.)
- **O aviso chega tarde.** Entre a ameaça a uma aldeia e o fim da incursão passam 61 s reais no vale e 22 s na região (medianas, à velocidade normal). Na região, 4 de 33 incursões não tiveram aviso.

### 1.4 A campanha apaga-se em vez de acabar [V]
Em 5 das 6 campanhas ativas simuladas no vale, não houve nenhum combate novo entre os 30 e os 60 minutos de mapa; na outra houve um. Ao fim de uma hora tinham entre 1 e 24 homens, e nenhuma campanha tinha terminado. Com um só homem, o jogo continua indefinidamente.

São robôs simples, que compram pouca comida e descansam mal. Uma pessoa aguenta mais, mas o jogo também não lhe daria um fim.

### 1.5 O que já é bom
- **A simulação** é determinista, testada e separada da apresentação: nenhum ficheiro de `sim/` depende da vista. [V]
- **O contrato entre campanha e batalha** conserva homens, equipamento e consequências. [V]
- **A aldeia de Vau** tem identidade e gente a trabalhar. É a melhor imagem do jogo. [H]
- **O combate** tem emboscadas e terreno legível. É o quarto na lista de prioridades e não precisa de mais investimento agora. [H]
- **O arranque no vale é rápido.** O primeiro contacto surge nos primeiros 20 segundos. [V]

### 1.6 Interface [V]
![Contacto no vale](vale_contacto.jpg)
![Escolha antes da batalha](batalha_modos.jpg)

- **Texto de desenvolvimento.** O cartão de contacto oferece «Previous engine (O Vau)». A seguir, a batalha pergunta «MODE A» ou «MODE B». O jogador está a escolher entre protótipos.
- **O português não está acessível.** O jogo arranca sempre em inglês. A opção `--lang=pt-PT` está documentada em `game_root.gd`, mas nenhum código a lê, e não há escolha de língua. As capturas em português deste documento foram forçadas pelo meu script.
- **E está incompleto.** Faltam 94 das 599 frases em português, e outras estão escritas em inglês diretamente no código. Em português surgem «Break the patrol. A retreat costs provisions.», «Spotted 2.7 km», «Oxthraca — ruin», «Imagined for this campaign» e a batalha inteira em inglês.
- **Tudo com o mesmo peso.** O painel de Vau tem 12 botões de ação, mais 2 de comida, e mostra «Confiança 50/100 · Medo 30/100» em vez de dizer o que isso significa.
- **Duas identidades.** A batalha e a aldeia usam letra com serifa e molduras; o mapa usa a letra genérica do motor em caixas pretas.
- **Avisos sem utilidade.** «Comboio 4 partiu para Castra Aestiva» ocupa o mesmo espaço que uma ameaça a uma aldeia amiga.

### 1.7 Desempenho [V]
Medido em janela de 1600 × 900, GTX 1060, sem sincronização vertical:

| | Mediana | p99 | Pior | Arranque |
|---|---|---|---|---|
| Vale, em marcha | 6,5 ms | 9,2 ms | 10 ms | 0,4 s |
| Vale, velocidade máxima | 3,8 ms | 16,5 ms | 53 ms | — |
| Região, em marcha | 3,5 ms | 7,2 ms | 44 ms | **7,0 s bloqueados** |
| Região, velocidade máxima | 3,8 ms | 9,4 ms | 25 ms | — |
| Aldeia de Vau | 3,3 ms | 4,5 ms | 5 ms | 0,4 s |
| Batalha | 6,0 ms | 7,5 a 7,8 ms | 11 ms | 0,4 a 0,9 s |

**O problema mensurável é o arranque da região**: 7 segundos parado e cerca de 500 MB de memória gráfica, contra 94 MB no vale. O resto corre bem acima de 60 fotogramas por segundo nesta máquina.

A nota 4/10 fica por explicar. Hipóteses: esse arranque, um computador mais fraco, ou «lento» no sentido de esperar. **É preciso perguntar ao jogador em que máquina jogou e em que momento sentiu lentidão.** A batalha foi medida em pausa ou no início, não no auge.

---

## 2. Ciclo atual

```
clicar num lugar → esperar → comprar, recrutar → clicar noutro lugar → (contacto) → combater ou retirar → repetir
```

O ciclo não tem saída: nada do que se junta serve para algo maior.

### O que acontece em tempo de mapa [V]
Robô que visita, compra, recruta e combate quando pode, à velocidade normal. Exclui batalhas, aldeia e tempo a pensar. Vale: 3 sementes. Região: 2 sementes.

| Tempo de mapa | Vale | Região |
|---|---|---|
| 5 min | dia 3; 17 a 18 ordens; 4 a 5 combates | dia 12; 6 ordens; nenhum combate |
| 15 min | dia 7; 38 a 45 ordens; 7 a 9 combates | dia 33; 16 ordens; nenhum combate |
| 30 min | dia 13; 83 a 89 ordens; 11 a 13 combates | dia 66; 32 a 34 ordens; 0 a 1 combates |
| 60 min | dia 25; 136 a 150 ordens; **nenhum combate novo** | dia 131; 63 ordens; 1 a 3 combates |
| Espera entre ordens (mediana / p90) | 16 s / 47 a 53 s | 31 s / 109 a 120 s |
| Maior espera | 100 s | 221 s |

**O que se lê aqui:**
- No vale, a novidade esgota-se cedo: dos 32 ou 33 tipos de acontecimento vistos numa hora, 28 aparecem nos primeiros 30 minutos.
- Na região, o jogador passa 15 minutos sem um único combate e com uma ordem por minuto.
- Quem fica parado no vale passa 30 minutos sem uma única decisão imposta.

### Objetivos atuais [V]
| Prazo | O que existe |
|---|---|
| Curto | não ficar sem comida; tratar feridos |
| Médio | nenhum declarado; subir confiança, sem destino |
| Longo | nenhum |

---

## 3. Ciclo proposto [H]

**Fantasia:** *«Comecei com doze homens. Agora, quando Roma se mexe, o vale inteiro sabe antes dela.»*

```
OUVIR        uma comunidade traz um problema, ou Roma prepara algo
  ↓
COMPROMETER  escolher a quem responder, sabendo quem fica para trás
  ↓
PREPARAR     juntar o que falta: homens, comida, terreno, informação
  ↓
AGIR         cortar, proteger, esconder, negociar ou emboscar
  ↓
VER          o mapa muda: um caminho abre, um campo arde, um forte encolhe
  ↓
ROMA RESPONDE  adapta-se ao teu hábito, e isso cria o próximo problema
```

Cada volta deve durar 6 a 10 minutos reais. Quatro regras para lhe dar peso:

1. **Não dá para responder a todos.** Os prazos sobrepõem-se de propósito.
2. **Um compromisso é um facto, não pontos.** Cumprido ou falhado, muda o mapa de forma permanente e visível.
3. **O tempo corre até haver algo para decidir.** Uma ordem única, «Avançar», para na próxima notícia relevante.
4. **Há sempre uma alternativa à batalha.** Cortar um comboio, avisar uma aldeia ou esconder a colheita também resolvem.

### O fim da primeira campanha
**Ano de 147 a.C. Caio Vetílio governa a província e vem acabar com o bando.** Tens até ao outono para construir uma rede capaz de o enfrentar.

- **Vitória:** atrair Vetílio a terreno escolhido por ti e derrotá-lo, ou deixá-lo sem abastecimento até ter de recuar.
- **Derrota:** nenhuma comunidade te dá abrigo e já não tens homens capazes.
- **Desfecho parcial:** sobrevives ao outono, mas o vale fica romano.

As duas vitórias apoiam-se em sistemas que já existem: batalha e logística romana. O enquadramento vem de Apiano (emboscada de Tríbola); os capítulos citados no projeto ainda têm de ser confirmados por uma pessoa, como as próprias notas de fontes avisam.

---

## 4. A primeira hora pretendida [H]

No vale atual, com Vau, Ribeira e Penedo.

| Minutos | O jogador faz | O jogador sente |
|---|---|---|
| 0–3 | Uma frase situa-o: Vetílio chega no outono. Vê os cobradores a caminho da Ribeira. | Sei quem sou e o que me ameaça. |
| 3–10 | **Primeira escolha:** emboscar os cobradores, avisar a Ribeira para esconder o cereal, ou não intervir. | Isto depende de mim. |
| 10–15 | Vê o resultado no mapa: celeiros cheios, ou fumo. A Ribeira lembra-se. | O mundo reparou. |
| 15–25 | Vau e Penedo pedem coisas incompatíveis no mesmo prazo. **Escolhe uma.** | Não posso ter tudo. |
| 25–30 | **Primeiro pacto.** O mapa ganha uma capacidade nova, por exemplo, atravessar o rio sem ser visto. | Somos mais do que um bando. |
| 30–45 | Roma adapta-se: guarnece a passagem que ele mais usa. O plano habitual deixa de servir. | Este adversário está a aprender. |
| 45–55 | Segundo pacto, ou perda de uma comunidade. Chega notícia da coluna de Vetílio. | Está a chegar a hora. |
| 55–60 | Escolhe onde e como o enfrentar, com o que conseguiu juntar. | Quero ver se resulta. |

**Teste de honestidade:** se o jogador parar aos 30 minutos, deve conseguir contar a alguém o que lhe aconteceu, com nomes de lugares e de pessoas.

---

## 5. Sistemas: preservar, melhorar, simplificar, retirar

| Sistema | Decisão | Porquê |
|---|---|---|
| Simulação determinista, gravações, contrato de batalha | **Preservar** | É a base e está testada. |
| Emboscada, terreno, visão e informação incompleta | **Preservar** | São a identidade guerrilheira. |
| Abastecimento romano | **Melhorar** | Já sustenta uma vitória por desgaste; falta torná-lo visível. |
| Guarnições finitas | **Melhorar** | Mostrar o forte a encolher; refazer patrulhas esgotadas ou recolhê-las. |
| Aldeias | **Melhorar** | De lojas a comunidades com pedido, pacto e memória. |
| Refugiados, campos abandonados, fumo | **Melhorar** | Já são simulados; devem ser a forma principal de dar notícias. |
| Atenção de Roma (0 a 100) | **Simplificar** | Fica por dentro. À vista: o que Roma sabe e o que prepara. |
| Confiança e medo | **Simplificar** | Ficam por dentro. À vista: uma frase e o que falta para o pacto. |
| Ações da aldeia | **Simplificar** | De 14 botões para 3 escolhas: falar, abastecer, ficar. |
| Comprar 5, vender 5, dar 5 | **Simplificar** | «Abastecer para X dias», numa só ordem. |
| Gestão da companhia do PR #78 | **Preservar, congelar** | É coerente; não precisa de crescer agora. |
| Registo de acontecimentos | **Simplificar** | Só o que pede resposta ou muda o mapa. |
| Escolha entre motores de batalha | **Retirar do jogador** | Decisão de desenvolvimento. O código pode ficar. |
| Região de 48 lugares | **Pôr de parte, não apagar** | Dilui o jogo. Volta por partes, quando o ciclo provar que funciona. |

### Já existe e não está a ser usado [V]
| O quê | Onde | Para que serve |
|---|---|---|
| Roma que aprende: batedores, escoltas, patrulhas em força, passagem guarnecida, caçadores | `src/campaign/doctrine.js` | Adversário (secção 3) |
| Pretor com nome e temperamento | `src/campaign/praetor.js` | Rosto de Roma |
| Pagar ou recusar tributo; vitória e derrota | `src/campaign/rome.js`, `flow.js` | Decisões e fim |
| Filtro entre «decisão», «atenção» e simples registo | `src/campaign/issues.js` | Notícias que interessam |
| Necessidade de cada aldeia (`needs`) | `world_rules.json` | Hoje só aparece em texto; seria a base dos pedidos |
| Traços dos chefes: vingança, recusa, generosidade | `campaign_rules.json` | Só dois dos cinco têm efeito no Godot |

---

## 6. Progressão da resistência [H]

Sem pontos nem árvore. **A resistência cresce quando mais gente se compromete, e cada etapa é um facto que se vê no mapa.**

| Etapa | Acontece quando | O que passa a ser possível | O que passa a custar |
|---|---|---|---|
| **Bando** | início | marchar, emboscar, esconder-se | tudo depende de ti |
| **Abrigo** | 1.º pacto | deixar feridos e reservas em segurança | há uma casa que Roma pode queimar |
| **Rede** | 2 pactos ligados por caminho | comida e avisos circulam sem a companhia | cortar o caminho corta a rede |
| **Resistência** | 3 pactos | um segundo grupo atua com um dos teus homens a comandar | se ele falhar, perdes gente com nome |
| **Confederação** | assembleia antes do outono | enfrentar Vetílio com quem veio | quem abandonaste não aparece |

Porque não é uma árvore disfarçada: as etapas **perdem-se**. Se uma comunidade cai, a capacidade desaparece.

Os guerreiros progridem pelo que fizeram, com a experiência que já existe. A novidade é um veterano poder comandar o segundo grupo. **Este é o ponto mais arriscado da proposta:** fica para depois de provar as três primeiras etapas.

---

## 7. Identidade das comunidades [H]

**Regra:** cada comunidade tem uma coisa que mais ninguém dá, um pedido próprio e uma fraqueza própria. Se duas respondem igual, uma está a mais.

### As três do vale
| | Ribeira, o celeiro | Vau, a passagem | Penedo, os guerreiros |
|---|---|---|---|
| Chefe (já existe) | Camalo, prudente | Arco, desconfiado | Tângino, orgulhoso |
| Pede | que o tributo não chegue a sair | prata para os barcos | uma vitória que se conte |
| O pacto dá | a companhia come no vale sem carregar comida | atravessar sem ser visto e fechar o vau a Roma | um bando aliado para uma operação de cada vez |
| Roma responde | castiga primeiro a mais exposta | guarnece a ponte | envia mais homens |
| Se a perdes | fome | ficas preso de um lado do rio | ficas sem reforços |
| Tensão | quer sossego | quer proveito | quer guerra |

**O conflito:** a vitória que Penedo exige faz Roma castigar a Ribeira. Escolher é a jogada.

### Depois do vale
- **Souto** dá os olhos: vê os movimentos romanos ao longe.
- **Fonte** dá a forja, mas está à sombra do posto romano e denuncia enquanto tiver medo.
- **Erisana** pode ser o segundo centro, numa campanha posterior.

Cinco ou seis comunidades assim valem mais do que 24. As outras podem existir no mapa como lugares sem painel próprio, até merecerem um.

---

## 8. Mapa estratégico

### 8.1 O problema é de composição [V]
![Região em marcha](regiao_marcha.jpg)
![Região afastada](regiao_afastada.jpg)

- **De perto**, um ecrã inteiro de árvores e um único lugar com nome. A companhia confunde-se com a vegetação.
- **De longe**, ruído: não há nomes, os caminhos desaparecem e o padrão do terreno repete-se à vista.
- **Tudo tem igual destaque.** As árvores alaranjadas chamam mais a atenção do que as aldeias, e a campanha começa em março.
- **O mapa não conta a guerra:** não se vê quem apoia quem, por onde passa a comida nem o que Roma controla.

### 8.2 Opções
| | A. Recompor o 2D | B. 2D com relevo | C. 3D |
|---|---|---|---|
| O que é | hierarquia, três níveis de zoom, sinais da guerra | A, mais luz e sombra calculadas de um mapa de alturas | terreno, rios e povoações em 3D |
| Resolve «vazio» e «sem objetivos» | sim, com o ciclo novo | sim, com o ciclo novo | não por si só |
| Resolve «pouco apelativo» | em parte | em boa parte | potencialmente mais |
| Esforço relativo | 1 | 2 | 6 a 8 |
| Falta | direção de arte | mapa de alturas | mapa de alturas, modelos, materiais, câmara, legibilidade, novo orçamento gráfico |
| Coerência com aldeia e batalha, em 2D | total | total | quebra-se, ou obriga a refazer ambas |

Os valores de esforço são estimativas minhas.

**Viabilidade do 3D.** A simulação não o impede: trabalha em quilómetros e a vista só a lê [V]. Há ainda um visualizador 3D no projeto web e modelos de vegetação e rocha no ramo `experiment/godot-tribola` [V]. Os obstáculos são outros:
- A região só guarda tipos de terreno, sem altitudes [V].
- O jogo usa o modo gráfico de compatibilidade, e a experiência 3D usa outro [V].
- A identidade própria viria da direção de arte, não da terceira dimensão [H].

**Recomendação: A agora, B se A convencer, C só com prova.** O 3D justifica-se se, com o ciclo já divertido, o mapa continuar abaixo de 7/10 em testes. Nesse caso, começar por uma experiência descartável com o vale e a mesma simulação, comparada lado a lado com o 2D.

### 8.3 Como deve ficar
| Zoom | Pergunta a que responde | O que mostra |
|---|---|---|
| Longe | Como vai a guerra? | nomes, pactos, zonas de Roma, linhas de abastecimento |
| Médio | Para onde vou? | caminhos, passagens, ameaças, tempo de marcha |
| Perto | O que se passa aqui? | gente, campos, fumo, rastos |

- **Densidade:** 5 a 7 lugares com significado por ecrã, a 1 a 3 decisões uns dos outros.
- **Terreno com função:** cada serra, vau ou ponte com nome serve para passar, esconder, ver ou emboscar.
- **Preservar a separação:** a vista lê o estado, nunca o altera. Um resumo único de «o que há para mostrar» serviria o 2D de hoje e um eventual 3D.

---

## 9. Direção visual e princípios de interface [H]

**Ideia central:** *um mapa que os próprios lusitanos fariam, marcado pelo que viram e pelo que lhes contaram.* A incerteza que a simulação já tem passa a ser o estilo: o que se vê é nítido; o que se ouviu está esboçado; o que envelheceu desbota.

**Visual**
- Uma paleta por estação. Verde e giesta na primavera; o laranja fica reservado para o outono e o fogo.
- Vermelho romano só para Roma. Se há vermelho, há perigo.
- O terreno recua, em contraste baixo; pessoas, lugares e caminhos avançam.
- A letra com serifa e as molduras da batalha passam a valer em todo o jogo.

**Interface**
1. **Primeiro o mundo, depois a frase, por fim o número.** O número fica na dica.
2. **Uma decisão por ecrã.** Uma ação principal, com o custo e a consequência escritos.
3. **No máximo três botões** em cada lugar.
4. **Cada aviso responde a «e então?».** Se não pede resposta nem muda o mapa, não aparece.
5. **Nada de linguagem de desenvolvimento** nem línguas misturadas.
6. **Frases escritas à mão para as comunidades principais.** Poucas e concretas, em vez de muitas geradas por molde.

**Som:** ambiente de rio, vento e aldeia, mais um tema curto para a chegada de Roma. É provavelmente a forma mais barata de o mundo parecer vivo.

---

## 10. Roteiro

Esforço relativo: P pequeno, M médio, G grande. Cada tarefa acaba com algo que se pode jogar ou ver.

### R2 — Provar o ciclo no vale
| # | Tarefa | Teste de aceitação | Esforço |
|---|---|---|---|
| R2.1 | **Verdade básica:** ficar sem homens aptos tem consequência; patrulhas esgotadas recolhem ao forte | A perseguição presa e a patrulha de 1 homem deixam de se reproduzir | P |
| R2.2 | **Limpeza do que se vê:** sem «Previous engine» nem «MODE A/B»; escolha de língua a funcionar e português completo no vale | Percurso de 15 min sem texto de desenvolvimento nem inglês | P |
| R2.3 | **Princípio e fim:** Vetílio, prazo no outono, vitória, derrota e ecrã final | Três campanhas simuladas acabam de três formas | M |
| R2.4 | **Primeiro pedido:** tributo da Ribeira, com três respostas | Três mundos visivelmente diferentes ao fim de 20 dias | M |
| R2.5 | **Avançar até à próxima notícia** | Maior espera sem decisão abaixo de 30 s | P |
| R2.6 | **Playtest 1**, com 3 a 5 pessoas | Porta A, abaixo | P |

**Porta A:** se a maioria não disser, sem ajuda, qual é o objetivo e que escolha fez, não se avança. Corrige-se o ciclo primeiro.

### R3 — Comunidades e adversário
| # | Tarefa | Teste de aceitação | Esforço |
|---|---|---|---|
| R3.1 | Pactos de Vau e Penedo, com pedidos incompatíveis | Nenhuma ordem de pactos vence sempre nas simulações | M |
| R3.2 | Portar uma contramedida: passagem guarnecida | Repetir o mesmo sítio torna-o perigoso; mudar resolve | M |
| R3.3 | Mostrar o que Roma prepara, com aviso de pelo menos 2 min reais | O jogador consegue responder a tempo | P |
| R3.4 | Painel da aldeia com três escolhas | Tarefa comum em 2 cliques | M |
| R3.5 | Portar batedores e escoltas reforçadas | Cada uma tem uma resposta clara | M |
| R3.6 | **Playtest 2**, uma hora | Porta B, abaixo | P |

**Porta B:** diversão média de pelo menos 6/10 e metade dos jogadores a querer continuar depois da hora. Caso contrário, rever a secção 3 antes de investir em arte.

### R4 — O mapa conta a guerra
| # | Tarefa | Teste de aceitação | Esforço |
|---|---|---|---|
| R4.1 | Maqueta estática dos três níveis de zoom | Aprovada antes de qualquer código | P |
| R4.2 | Hierarquia: nomes, terreno recuado, paleta de estação | Encontrar a companhia e uma aldeia em 2 s | M |
| R4.3 | Pactos, abastecimento e controlo romano visíveis | Perceber quem está a ganhar sem abrir painéis | M |
| R4.4 | Letra e molduras comuns a todo o jogo | Capturas lado a lado parecem do mesmo jogo | M |
| R4.5 | Som ambiente e tema de Roma | — | P |
| R4.6 | Relevo com luz e sombra (opção B) | Melhora a nota do mapa em comparação lado a lado | M |

### R5 — Crescer
| # | Tarefa | Esforço |
|---|---|---|
| R5.1 | Souto e Fonte; região reduzida a cerca de 8 lugares próximos | G |
| R5.2 | Segundo grupo com comandante | G |
| R5.3 | Arranque da região sem bloqueio | M |
| R5.4 | Experiência 3D descartável, só se a condição de 8.2 se verificar | M |

**Fora do roteiro, de propósito:** construção de edifícios, árvores de talentos, mais tipos de unidade, diplomacia com facções, comércio, mais lugares e novos modos de combate.

---

## 11. Riscos

| Risco | Probabilidade | Impacto | Resposta |
|---|---|---|---|
| O ciclo novo também não divertir | média | alto | Porta A cedo, com pouco investido |
| Pedidos parecerem missões genéricas | média | alto | Poucos, ligados ao estado real do mundo; nada de «mata 5» |
| Decisões com uma resposta sempre certa | alta | alto | Simular todas as ordens de pactos; ver o que as pessoas escolhem |
| Portar a Roma que aprende e desequilibrar o combate | média | médio | Uma contramedida de cada vez |
| Quebrar gravações antigas | média | médio | Campos opcionais com valor por omissão, como até aqui |
| Segundo grupo exigir mudanças profundas (há uma só companhia no estado) | alta | alto | Só em R5 |
| Trabalho espalhado por ramos e três versões do jogo | alta | médio | Um ramo de trabalho; o resto congelado |
| Dois motores de batalha para manter | certa | médio | Escolher um no fim de R3 |
| 3D consumir o orçamento antes de haver jogo | média | alto | Condição escrita em 8.2 |
| Rigor histórico: fontes citadas de memória | certa | médio | Uma pessoa confirma antes de publicar |

---

## 12. Critérios de sucesso

### Como testar
3 a 5 pessoas que nunca viram o jogo, uma hora cada, sem explicações. Registar a máquina e o cenário. **Aos 60 minutos dizer «podes parar quando quiseres» e ver o que fazem.** Esse é o sinal mais honesto.

### O que se observa
| Medida | Hoje | R2 | R3–R4 |
|---|---|---|---|
| Diz o objetivo aos 10 min, sem ajuda | não há objetivo [V] | 80% | 100% |
| Conta uma escolha difícil no fim | por medir | 60% | 80% |
| Distingue duas comunidades pelo que fazem | por medir | — | 80% |
| Prevê o que Roma vai fazer | por medir | — | 60% |
| Continua depois dos 60 min | por medir | 30% | 50% |

### O que se mede
| Medida | Hoje [V] | Meta |
|---|---|---|
| Maior espera sem decisão, vale | 100 s | < 30 s |
| Efeito de uma escolha ao fim de 20 dias | +2 de confiança | pelo menos uma diferença visível no mapa |
| Campanhas que chegam a um fim | nenhuma em 60 min | todas |
| Aviso antes de uma incursão | 61 s no vale, 22 s na região | ≥ 120 s |
| Arranque da região | 7 s bloqueados | < 2 s, ou com progresso visível |

### Notas do jogador
| | Agora | Depois de R2 | Depois de R4 |
|---|---|---|---|
| Diversão | 3 | 5 | 7 |
| Profundidade estratégica | 2 | 4 | 7 |
| Imersão | 3 | 4 | 7 |
| Interface | 4 | 5 | 7 |
| Mapa estratégico | 5 | 5 | 7 |
| Qualidade visual | 5 | 5 | 7 |

**Quando parar:** se, depois de R3, a diversão continuar abaixo de 5, o problema não é de conteúdo nem de acabamento. Será preciso reconsiderar a premissa, por exemplo, trocar a marcha em tempo contínuo por turnos de dias.

---

## Limites desta auditoria

- **Não sou um jogador humano.** Conduzi o jogo por código em janela real, com capturas, e corri robôs. Isso mede ritmo e consequências, não prazer.
- **Há um único playtest humano**, e as notas são de uma só pessoa.
- As batalhas dos robôs usaram o substituto dos testes, não o combate real, e não avaliei a qualidade do combate nem o cenário de Oxthraca.
- Os robôs decidem de imediato. Uma pessoa demora mais, por isso a parte do tempo passada à espera será menor.
- No teste das escolhas, «vencer uma patrulha» foi simulado retirando-a do mapa. Não o incluí na tabela.
- Os scripts estão em [`medidas/`](medidas/). Para repetir, copiar para `tools/` e correr com `godot --headless --path . -s res://tools/<nome>.gd`; `fotogramas.gd` corre sem `--headless` e com `-- --tag=nome [--valley]`.
