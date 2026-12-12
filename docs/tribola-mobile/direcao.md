# B e E · Tribola, primeira batalha completa

[Voltar ao ensaio](README.md) · [Auditoria](auditoria.md) · [Resultados](resultados.md)

## A decisão de design

**Uma boa emboscada termina quando o jogador escolhe sair.** O prazer a testar é reconhecer uma oportunidade na coluna, preparar um gesto coordenado e perceber, no meio da ação, se ainda há tempo para salvar alguém ou conquistar uma segunda vantagem. Se a melhor resposta for sempre avançar até ao último adversário, ou sair automaticamente após a primeira salva, falhámos dos dois lados.

Proponho uma batalha de 4–7 minutos na primeira aprendizagem, repetível com a mesma seed em menos tempo. É uma meta a medir. Viriato lidera uma pequena força que procura interromper a marcha de uma coluna romana na garganta de Tribola, em 147 a.C. A escala e o incidente são dramatizações. A [crónica já existente](../../src/i18n/catalogs/en/interface.js#L18-L20) assinala a incerteza cronológica. Não apresentar a patrulha do ensaio como uma reconstrução integral do exército de Vetílio.

### O ciclo proposto

| Momento | O que o jogador faz e lê | Reutilização e compromisso |
|---|---|---|
| Reconhecer, 15–30 s | Observa uma passagem breve da coluna. Identifica batedores, grupo ligeiro, intervalo até à escolta e duas saídas. Distingue o último avistamento de uma posição atual. | Ler a ordem real do cenário e as observações disponíveis. Mostrar dúvida onde não há visão. Na web a coluna inteira é conhecida. |
| Preparar, 30–60 s | Coloca duas alas e fundeiros. Escolhe qual ala se mantém em reserva e marca uma saída. Vê se estão ocultos e quanto demora a chegar ao objetivo. | Usar `place_squad`, `prepare`, `walk_time` e a validação de posições. Na primeira passagem sugerir uma disposição alterável. Sem inventário de construções. |
| Dar o sinal, 10–30 s | Deixar passar a frente ou interromper cedo. Um aviso de descoberta muda o plano e mantém a possibilidade de abandonar. O sinal executa uma vez as aberturas guardadas. | O tempo do sinal e a posição decidem a surpresa. Reutilizar `give_signal`. Em Godot a surpresa local dura 5 s dentro de 75 m. No Ribeiro são 6 s e o alcance é global. |
| Intervir, 45–120 s | Viriato pode manter-se em comando ou tomar controlo direto. O jogador vê uma ala sob pressão, assume o herói, cobre a separação e volta à vista geral. | Preservar o mesmo Agent, recursos, ordens, tempo e resolução. Retomar o controlo pela IA sem criar outro combatente. Reutilizar ThirdPerson, PlayerController e a resolução comum. |
| Escolher, 10–30 s | Uma vez dispersos os vélites, vê a coesão do bando, a saída e a reação da escolta. Pode sair, insistir contra a retaguarda ou cancelar a insistência. | Testar primeiro a unidade pesada como objetivo adicional. Se for legível mas pouco motivadora, experimentar um **único** volume da carroça já existente. Nunca adicionar os dois incentivos no mesmo ensaio. |
| Sair, 20–60 s | Recuar uma ala preserva a opção de voltar. Retirar o bando fecha o ataque. Confirmar quem está a sair, quem está em contacto e se Viriato está a salvo. | Reutilizar saídas reais, perseguição e quebra. A fase termina na resolução física da saída ou quando já não há adversário operacional. Verificar a derrota e a expiração sem bloquear o jogador. |
| Compreender e repetir, 15–30 s | Lê quem voltou, quem se dispersou, qual o objetivo obtido e um acontecimento que explica as perdas. Repete a seed e altera uma decisão. | Mostrar só causas registadas. Conservar no ensaio a comparação entre tentativas. Uma futura campanha consome um único resultado validado. |

Os tempos são orçamentos iniciais. Encurtar os trechos em que ninguém muda de intenção. A aproximação rápida deve abrandar ao primeiro contacto ou descoberta. A marcha abranda junto à curva. No primeiro ensaio havia uma pausa para decidir. No segundo, a batalha continua a 0,16× durante seis segundos reais e a decisão fica no mapa.

### Gramática de controlo

- **Escolher um grupo e apontar.** Chão significa mover, inimigo significa atacar. Manter cancela o destino e conserva a defesa local. Recuar quebra o contacto para um ponto seguro. A saída global tem rótulo próprio. Cada comando mostra aceitação, destino e estado. Explicar uma recusa sem revelar um inimigo invisível.
- **O sinal é único.** Grupos com instruções cumprem-nas. Um grupo reservado mantém-se. Uma nova ordem manual anula a abertura pendente desse grupo. O jogador deve conseguir explicar por que um grupo não se moveu.
- **Viriato é uma decisão de atenção.** Em terceira pessoa, comandos rápidos às alas conservam o plano. A interface mostra coesão, fôlego e perigo do grupo mais pressionado. A câmara tática ao regressar mantém a seleção e o enquadramento úteis. Evitar um bónus passivo tão forte que obrigue a controlar o herói.
- **Roma anuncia consequências.** Batedor identifica presença, corneta propaga o alarme, escolta fecha o intervalo e um destacamento pode perseguir ou segurar a estrada. Mostrar o aviso apenas quando observável. Atrasos e decisões devem vir do estado existente. Não criar reforços invisíveis para corrigir o resultado.
- **O resultado tem três linhas independentes.** Missão, pessoas e preço da segunda decisão. Um exemplo da gravação é «Vélites dispersos. Voltaram 12 de 15. A retaguarda manteve-se.» Mortos, dispersos e retirados mantêm destinos distintos. Se o jogo termina com a estrada livre, distinguir os ativos que ficaram dos que atravessaram a saída.

### O que tirar das referências

| Referência | Princípio aproveitado | Corte deliberado |
|---|---|---|
| Bad North | Poucos grupos, ameaça legível no terreno e ordem espacial imediata. | Sem árvore de classes ou defesa de múltiplas ilhas. |
| FTL | Pausa numa escolha sob pressão e consequência que se consegue explicar. | Sem gestão de subsistemas nem campanha de eventos nesta fase. |
| Mount & Blade | O comandante participa no combate e continua responsável pelo grupo. | Sem progressão de equipamento ou comando por menus profundos. |
| Total War | Frente, flanco e colapso da formação comunicados pelo movimento. | Sem exércitos de centenas, microgestão de filas ou novo simulador de moral. |

### Arquitetura depois da aprovação

**Recomendo Godot para a batalha definitiva, com um único Match.** É a linha que já reúne a garganta, ordens preparadas, transição para Viriato, perceção, retirada, navegação e uma fronteira entre simulação e apresentação. Manter o percurso legado como referência até resolver o comparativo T2.2. Usar CP5 como candidato em ensaios isolados de compatibilidade. O 3×3 é uma regressão rápida. O salto imediato para a coluna inteira mistura demasiadas variáveis.

1. Partir de uma revisão Godot acordada, independente da branch de arte. Fixar versões de dados e do núcleo. Usar ScenarioConfig para composição e o caminho de criação existente. Resolver as limitações de fim da missão no nível de Match, sem alterar fórmulas do núcleo para acomodar a interface.
2. O jogador, a IA e as ordens produzem intenções. Apenas a simulação resolve dano e movimento. A apresentação consome eventos. Testar a reversibilidade da troca de controlador e a limpeza de comandos pendentes. Não sincronizar Three.js e Godot por frame.
3. Guardar a entrada do cenário, versão, seed, colocações, ordens aceites por passo e sequência de controlo direto. Repetir no mesmo motor e revisão. Entre motores comparar invariantes, objetivos, distribuições e explicações. Uma seed igual não garante o mesmo trajeto.
4. Adiar a gravação estratégica. Quando for autorizada, adaptar o resultado de missão ao pedido versionado de M3.1 com identidade, revisão, grupos, fontes e reservas. Validar conservação por grupo e por origem. O dono do estado estratégico escreve uma vez. Uma falha de gravação mantém o encontro pendente. Separar retirada voluntária produtiva, fuga desorganizada, morte do chefe e abandono.
5. Congelar o protótipo móvel quando responder à pergunta de risco. Manter o ensaio e os resultados reproduzíveis no histórico. Não financiar um segundo cliente, uma nova ponte Node ou outra implementação de combate.

## Roadmap proposto, por ordem de dependência

Cada ponto termina com uma decisão de avançar, corrigir ou cortar. As metas são critérios de aceitação propostos. Nenhum destes marcos de produção foi iniciado.

| Ordem e dependência | Alteração mínima | Teste automático e aceitação | Playtest ou decisão |
|---|---|---|---|
| 0 · já disponível | Testar as seeds 147 e 1, duas decisões por seed. | Repetição, conservação, localização e percurso tátil passam. Guardar relatório e observação separadamente. | Cinco pessoas sem instrução oral. Pelo menos quatro identificam os vélites e explicam a diferença entre recuar e retirar. Se houver confusão, mudar linguagem e feedback primeiro. |
| 1 · após aprovação de motor e objetivo | Fixar a revisão de referência e inventariar diferenças T2.2. Tornar explícitos o modo de combate e a origem visual. | Repetir 58 + 49 e as 36 provas nos dois modos. Classificar as 11 falhas. Cada divergência intencional tem decisão e teste por comportamento. Zero divergências sem explicação, dupla aplicação de dano ou substituição visual silenciosa. | Rever transições, cansaço e leitura com os corpos autorizados. Sem recursos privados, só validar lógica e suspender a aprovação visual. |
| 2 · depende de 1 | Um cenário pequeno de contacto na garganta, por exemplo 4×6, com uma ala, apoio e Viriato. | Criação inválida não altera a partida anterior. Reiniciar 20 vezes, verificar memória após aquecimento, conservação e resultado repetível a 30/60 Hz. Dez trocas de controlo preservam identidade, vida, recursos, posição e ordens. | Em três sessões, confirmar que regressar à vista tática não desorienta e que participar tem custo percetível. |
| 3 · depende de 2 | Acrescentar reconhecimento, segunda ala, sinal e reserva. | Três ordens de marcha × abertura cedo, a tempo e tarde. Verificar sinal idempotente, substituição de ordem, aviso local e ausência de informação omnisciente. | Quatro de cinco jogadores explicam a consequência do sinal e identificam uma reação romana sem ler o relatório. |
| 4 · depende de 3 | Retirada física, objetivo extra e balanço, sem campanha. | Cobrir retirada antes do sinal, vitória sem baixas, herói que sai vivo, debandada simultânea, coluna que passa, derrota, limite de tempo e saída bloqueada. Uma única conclusão, sem criação ou perda de pessoas. | Alternar a ordem das seeds. Pelo menos duas pessoas escolhem sair e duas escolhem ficar por iniciativa própria. Pedir a razão antes de revelar a pontuação. Se todos escolhem igual, testar outro incentivo. |
| 5 · depende de 4 | Subir uma escala de cada vez, até à composição existente de 18×28 se a leitura aguentar. | Repetir 256 seeds por plano após medir custo, testar diferenças de efetivo e caminhos, tempo de passo e latência no hardware alvo. Rejeitar grupos sem progresso inexplicado e testar uma extração positiva se houver carga. | Dois ciclos de cinco pessoas. Pelo menos três querem outra partida e mudam uma decisão sem sugestão. Comparar prazer e legibilidade com a escala anterior. Ficar na mais pequena se não melhorar. |
| 6 · só depois de 5 e de nova aprovação | Ligar um único encontro à campanha. | Validar pedido e resultado, repetir mensagens, recarregar gravações v1 antes e depois do sinal, falha de escrita, fontes com reservas, encontros antigos e ausência de dupla penalização. | O jogador consegue prever e depois confirmar o efeito estratégico. Só então decidir se é altura de expandir. |

### Riscos que determinam os cortes

- **Domínio de uma composição ou seed.** A referência vence a missão mínima em todas as seeds testadas. Medir a intenção e o custo de ficar. Se a escolha for automática, comparar a unidade pesada com uma única carga e manter apenas o melhor incentivo.
- **Fadiga duplicada e ordens que se perdem.** O grupo tem fôlego e o herói tem um recurso próprio. Determinar quem paga e quando. Testar o mesmo percurso em controlo direto e por IA sem cobrança duplicada.
- **Controlo e leitura em escala.** Aprovar primeiro combate pequeno e interfaces. Medir tempos no equipamento real antes de aceitar o aumento de efetivos, vegetação ou efeitos. A execução headless não mede GPU.
- **Arte e distribuição.** Verificar manifestos numa fonte privada autorizada e falhar de forma explícita se faltar um perfil aprovado numa versão de revisão. O trabalho do lusitano pesado mantém-se independente.
- **Remover do caminho crítico** o duelo como modo de produto, múltiplos editores de planos, escolha livre de toda a composição, progressão, novos mapas, aldeias, cativos e novos assets. Preservar os capítulos que já funcionam e os seus testes. Nenhuma eliminação física nesta branch.

## Decisões que exigem aprovação

1. **A vitória mínima é voltar em ordem depois de dispersar os vélites?** Recomendo a regra do ensaio como introdução, com 11/15 provisório. Exigir também a unidade pesada criaria um problema nas colunas com vélites atrás. Se preferires o saque como núcleo, testar uma única carga em vez dessa unidade.
2. **O combate definitivo fica no Match Godot?** Recomendo que sim, condicionado à reconciliação do T2.2 e à prova de controlo híbrido. Manter o CP4 como referência até essa aceitação. Nenhuma mudança do modo por omissão nesta entrega.
3. **Viriato é opcional no contacto e a sua queda invalida a missão?** Recomendo intervenção opcional com risco real, saída viva válida e derrota da missão se cair. O destino posterior na campanha fica em aberto.
4. **Há pausa ao decidir a retirada?** Recomendo testar a pausa do primeiro ensaio contra a desaceleração do segundo. Só manter a interrupção se melhorar a leitura sem cortar a tensão.
5. **Quando começa a integração estratégica?** Recomendo autorizá-la apenas depois de uma escolha repetível e compreendida em playtest. Esta aprovação é independente de aprovar a experiência, a arte ou o merge.
