# SENTINEL · Eagles’ Road
## Tribola, 147 a.C. · Ensaio de uma batalha

**[Jogar no telemóvel](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site)** · [Ver demonstrações](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/demos.html) · [Código](../../prototypes/tribola-mobile)

[A · Auditoria e mapa dos sistemas](auditoria.md) · [B e E · Design, decisões e plano](direcao.md) · [C · Experiências e dados](resultados.md)

### Tribola · Segundo ensaio

[Jogar em português](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/?seed=147&lang=pt-PT) · [Play in English](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/?seed=147&lang=en) · [Ver a partida com som](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/demos.html)

**A escolha continua no terreno.** O sinal perturba os escudos romanos quando a coluna é apanhada de surpresa. Um brilho acompanha as cargas. Quando os vélites cedem, o combate abranda durante seis segundos reais. Os homens continuam em risco. Podes retirar, insistir contra a infantaria pesada ou continuar a dar ordens no mapa.

[Plano](media/vale.jpg) · [Abrigos](media/abrigos.jpg) · [Sinal](media/curva.jpg) · [Decisão](media/decisao.jpg) · [Vitória](media/vitoria.jpg) · [Insucesso](media/insucesso.jpg)

### Um primeiro percurso

1. Na coluna 147, experimenta **Tenaz**. Usa as setas para mudar a disposição ou arrasta um grupo dourado para um abrigo. Um ponto de exclamação indica exposição. O losango vermelho identifica os vélites.
2. Escolhe **Iniciar marcha**. A aproximação abranda na curva. Toca num escudo para mudar o alvo inicial. Experimenta dar o sinal quando o losango passar pela marca dourada.
3. Viriato fica em reserva. Escolhe um grupo pelo emblema. Toca no chão para mover, num escudo para atacar ou arrasta para sair do contacto. **Recuar** leva o grupo ao abrigo mais próximo. **Retirar** envia todo o bando para as saídas.
4. Dispersa os vélites e preserva 11 dos 15 em ordem, incluindo Viriato. O resultado distingue quem regressou em ordem, quem caiu e quem fugiu. Cada grupo recebe um destaque baseado em ações registadas, como um flanco, uma carga ou as salvas de funda. Se não há registo dessas ações, aparece o destino do grupo.
5. **Repetir** mantém a coluna e a disposição inicial. **Nova coluna** muda a ordem romana. No menu do resultado podes copiar o relatório. O jogo não envia resultados automaticamente.

O comando no canto superior esquerdo dá acesso à pausa e ao menu. Durante a marcha podes retirar na pausa. Durante o combate podes dar ordens em pausa. Toca no relógio para alterar a velocidade. O altifalante guarda a preferência de som neste browser. A opção de reduzir movimento do sistema desativa as transições e os efeitos decorativos.

**Para o playtest** · Em que momento quiseste ficar mais tempo, e o que te fez mudar de ideias? A resposta pode ser «nunca». O desequilíbrio inicial, a regra dos 11 e os resultados das simulações continuam iguais. Aguarda-se a experiência humana antes de alterar o combate.

### O que mudou

- O mapa ocupa a maior parte do ecrã. Os emblemas substituem a fila de botões de grupos. A cor, o contorno e os símbolos distinguem os dois lados. As zonas de ocultação só aparecem quando se escolhe um grupo.
- A posição do escudo e o ritmo da marcha indicam a aproximação. Os escudos inclinam-se e o aro perde segmentos durante a desordem real. O contacto, as salvas e a quebra de uma formação têm animação e som próprios.
- O resultado substitui o mapa depois do desfecho. A paisagem, o acorde final e a ordem de entrada dos elementos distinguem vitória e insucesso. Os homens ainda em debandada quando a simulação termina também são contabilizados.
- Mantiveram-se as regras de M1.2 e a pontuação. O botão de pressão concentra os grupos disponíveis, exceto Viriato, no alvo indicado. A desaceleração deixa decorrer 0,96 segundos de simulação em seis segundos reais se não houver outra intervenção.
- [Origem das ilustrações e tipografia](artwork.md) · [Vídeo com som](media/tribola.mp4) · [Alterações desta revisão](https://github.com/AntonioSCosta/Sentinel/compare/843af22...codex/tribola-mobile-lab)

### Arquivo · Primeiro ensaio

[Planeamento](media/plano.jpg) · [Marcha](media/sinal.jpg) · [Contacto](media/combate.jpg) · [Decisão](media/escolha.jpg)

| Seed 147, sinal aos 0:56 | Em ordem | Mortos | Resultado |
|---|---:|---:|---|
| [Retirar · MP4](media/retirar.mp4) | 15 | 0 | [Vélites dispersos](media/retirar.jpg) |
| [Continuar · MP4](media/continuar.mp4) | 12 | 3 | [Vélites dispersos, retaguarda ainda de pé](media/continuar.jpg) |

Gravações silenciosas de partidas por toque simulado em Chromium. No segundo percurso também foram dadas ordens a Viriato e aos Javalis. São exemplos de jogo, sem pretensão de isolar uma única variável. Os vídeos estão disponíveis no [leitor privado](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/demos.html). O Site destina-se ao titular da conta e pode pedir autenticação. O código, estes relatórios e as capturas estão na branch pública.

### O que se pode concluir

**A hora de sair muda o valor da vitória.** Perseguir até ao fim venceu 254 de 256 batalhas no simulador do protótipo. Só 44 dessas 256 partidas preservaram também o efetivo mínimo e Viriato. O objetivo simples é demasiado previsível na posição inicial. A decisão de ficar é a hipótese de design que merece o próximo teste.

**A recomendação é uma única batalha em Godot com o mesmo estado durante comando e controlo direto.** O browser reutiliza a sessão do Ribeiro para testar decisões agora. A campanha fica em espera. A implementação definitiva, a escolha do objetivo e qualquer integração aguardam aprovação.

### Limites da entrega D

- É uma representação tática de Tribola no campo existente do Ribeiro, com duas ilustrações originais. Nem o mapa nem os efetivos pretendem reproduzir a batalha histórica. A data segue a cronologia do jogo.
- O browser envia ordens a `createSession`, que avança em passos fixos de 0,1 s. O jogador controla individualmente o movimento, o alvo e o afastamento de Viriato. O contacto é automático. O duelo, a fadiga individual, a câmara 3D, a carroça e os rochedos interativos de Godot ficam fora do teste. O reconhecimento mostra a ordem de marcha e a exposição, sem nevoeiro de guerra.
- O objetivo adicional é um resultado local. Não há saque persistente, continuação estratégica, acesso a gravações, modelos privados ou substituições de personagens. Os fundeiros são um papel já existente do simulador e não representam o lusitano pesado.
- O ensaio usa ES modules, Canvas 2D, Pointer Events e o serviço de idiomas do projeto. Funciona com português europeu por omissão e inglês. O pacote é uma cópia estática das dependências de código, das ilustrações, das fontes e do ensaio, gerada por [tribola-web.mjs](../../tools/tribola-web.mjs). A galeria usa [demos.html](demos.html) e [media](media).
- Testei o percurso por toque em Chromium, com verificações de tamanho a 320×568, 360×640, 390×844, 412×915 e 844×390. A reprodução foi feita com o pacote estático e o teste do repositório. A ligação interna de pré-visualização do Sites expirou. A publicação privada foi confirmada pelo serviço. Faltam Safari/iOS, Android físico, qualidade de rede real e playtests humanos.
