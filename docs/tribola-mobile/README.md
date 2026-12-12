# SENTINEL · Eagles’ Road
## Tribola, 147 a.C. · Ensaio de uma batalha

**[Jogar no telemóvel](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site)** · [Comparar dois vídeos](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/demos.html) · [Código](../../prototypes/tribola-mobile)

[A · Auditoria e mapa dos sistemas](auditoria.md) · [B e E · Design, decisões e plano](direcao.md) · [C · Experiências e dados](resultados.md)

### Primeiro teste, sem instalação

1. Abre a [coluna 147](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/?seed=147). Os símbolos verdes são teus. A estrela é Viriato. O losango vermelho identifica os vélites na cauda da coluna. A estrada sobe no ecrã.
2. Experimenta **Tenaz**. Para alterar a posição, escolhe um grupo e toca no bosque de destino. Uma exclamação avisa que o grupo está exposto. Toca num símbolo romano para mudar o alvo inicial.
3. Escolhe **Iniciar marcha**. A aproximação desacelera junto à curva. Dá o sinal quando achares que tens vantagem. Três grupos avançam sobre o alvo, Viriato fica disponível.
4. Toca no chão para mover Viriato, num romano para o atacar ou arrasta até um ponto para largar o contacto. Podes pausar e dar ordens. **Recuar** leva o grupo ao bosque mais próximo. **Retirar** compromete todo o bando com a saída.
5. Quando os vélites cederem, escolhe se ainda vale a pena enfrentar uma unidade pesada. A missão exige que Viriato sobreviva e que pelo menos 11 dos 15 se mantenham em ordem, incluindo o chefe. O resultado distingue homens em ordem, mortos e dispersos. Uma vitória tática completa também encerra a batalha.
6. Usa **Repetir** para comparar a mesma coluna e **Nova coluna** para mudar a disposição romana. Experimenta a [seed 1](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/?seed=1). **Copiar relatório** guarda as decisões na área de transferência, quando o browser permite. Nenhum resultado é enviado automaticamente.

A pergunta de teste é **em que momento tiveste vontade de arriscar e o que viste para mudar de ideias?** Regista a seed, a escolha e uma frase. Uma boa resposta pode ser «nunca tive vontade». Isso pesa mais para esta decisão do que aumentar o número de simulações.

### Duas partidas gravadas

[Planeamento](media/plano.jpg) · [Marcha](media/sinal.jpg) · [Contacto](media/combate.jpg) · [Decisão](media/escolha.jpg)

| Seed 147, sinal aos 0:56 | Em ordem | Mortos | Resultado |
|---|---:|---:|---|
| [Retirar · MP4](media/retirar.mp4) | 15 | 0 | [Vélites dispersos](media/retirar.jpg) |
| [Continuar · MP4](media/continuar.mp4) | 12 | 3 | [Vélites dispersos, retaguarda ainda de pé](media/continuar.jpg) |

Gravações silenciosas de partidas por toque simulado em Chromium. No segundo percurso também foram dadas ordens a Viriato e aos Javalis. São exemplos de jogo, sem pretensão de isolar uma única variável. Os vídeos estão disponíveis no [leitor privado](https://sentinel-tribola-147.creamlorikeet64.chatgpt.site/demos.html). O Site destina-se ao titular da conta e pode pedir autenticação. O código, estes relatórios e as capturas esquemáticas estão na branch pública.

### O que se pode concluir

**A hora de sair muda o valor da vitória.** Perseguir até ao fim venceu 254 de 256 batalhas no simulador do protótipo. Só 44 dessas 256 partidas preservaram também o efetivo mínimo e Viriato. O objetivo simples é demasiado previsível na posição inicial. A decisão de ficar é a hipótese de design que merece o próximo teste.

**A recomendação é uma única batalha em Godot com o mesmo estado durante comando e controlo direto.** O browser reutiliza a sessão do Ribeiro para testar decisões agora. A campanha fica em espera. A implementação definitiva, a escolha do objetivo e qualquer integração aguardam aprovação.

### Limites da entrega D

- É uma representação tática de Tribola no campo existente do Ribeiro, com ilustração esquemática própria. Nem o mapa nem os efetivos pretendem reproduzir a batalha histórica. A data segue a cronologia do jogo.
- O browser envia ordens a `createSession`, que avança em passos fixos de 0,1 s. O jogador controla individualmente o movimento, o alvo e o afastamento de Viriato. O contacto é automático. O duelo, a fadiga individual, a câmara 3D, a carroça e os rochedos interativos de Godot ficam fora do teste. O reconhecimento mostra a ordem de marcha e a exposição, sem nevoeiro de guerra.
- O objetivo adicional é um resultado local. Não há saque persistente, continuação estratégica, acesso a gravações, modelos privados ou substituições de personagens. Os fundeiros são um papel já existente do simulador e não representam o lusitano pesado.
- O ensaio usa ES modules, Canvas 2D, Pointer Events e o serviço de idiomas do projeto. Funciona com português europeu por omissão e inglês. O bundle é uma cópia estática das dependências de código e do ensaio, gerada por [tribola-web.mjs](../../tools/tribola-web.mjs). A galeria usa [demos.html](demos.html) e [media](media).
- Testei o percurso por toque em Chromium, com verificações de tamanho a 320×568, 360×640, 390×844, 412×915 e 844×390. A reprodução foi feita com o pacote estático e o teste do repositório. A ligação interna de pré-visualização do Sites expirou. A publicação privada foi confirmada pelo serviço. Faltam Safari/iOS, Android físico, qualidade de rede real e playtests humanos.
