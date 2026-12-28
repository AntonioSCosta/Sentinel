# R5A — Campos de batalha gerados

Assenta na R4 (PR #81). O jogo sai em inglês: os textos foram escritos e capturados em inglês primeiro, com tradução completa em pt-PT.

![Nove campos gerados](02-nine-fields.jpg)

*Nove campos feitos pelo gerador. Em cima bosque, ao meio campo aberto, em baixo serra. Da esquerda para a direita mudam a estrada, o tamanho das forças e quem surpreende quem.*

## Auditoria: o que já existia

| Sistema | Na R4 | O que a R5A fez |
|---|---|---|
| Terreno | Dois mapas desenhados à mão, O Vau e o desfiladeiro. No vale, quase tudo se lutava em O Vau | Gerador que faz o campo a partir do sítio. O Vau fica para vaus e pontes, o acampamento romano para o pretor |
| Pedido de batalha | Já levava a semente, o terreno e sete por sete quilómetros de mapa à volta | Reutilizado. Só acrescenta a direção em que os romanos iam |
| Motor de combate | Já percebia árvores, encostas, terreno lento e obstáculos | Reutilizado. Acrescentada uma regra: quem vem à procura da companhia avança |
| Câmara | Presa ao tamanho de O Vau | Acompanha o tamanho do campo |
| Equipamento | Trocava-se por botões | Também se arrasta, com os mesmos comandos da R4 |

Os mapas antigos continuam a existir, para as missões, os testes e a campanha maior.

![Antes: os dois mapas](01-before.jpg)

*Antes: O Vau e o desfiladeiro.*

## O que mudou

### Os campos

Um campo nasce de: terreno do sítio, estrada mais próxima e direção em que corre, tipo de encontro, quem surpreende quem, número de pessoas e semente da batalha. A mesma batalha dá sempre o mesmo campo, mesmo depois de gravar e ler.

| Terreno | O que tem | O que isso faz |
|---|---|---|
| Bosque | Muitas árvores, clareiras | Esconde quem está parado, atrasa todos, tapa a vista. 69 % do chão dá cobertura |
| Campo aberto | Muros de pedra solta, poucas árvores | Vê-se de longe. 7 % do chão dá cobertura. Os muros obrigam a dar a volta |
| Serra | Penhascos, fragas, degraus | Poucas passagens. De cima, as pedras voam mais longe e os golpes pesam mais. Uma garganta aperta a estrada |

- **Tamanho:** até 30 pessoas 64 × 40, até 60 76 × 46, até 100 90 × 54, acima disso 102 × 62.
- **Estradas:** atravessam o campo na direção do mapa. As colunas seguem por elas. Sem estrada no sítio, não aparece estrada; com uma coluna de carga, há pelo menos um caminho.
- **Rios:** nunca são inventados.
- **O cartão do encontro** diz em que terreno se vai lutar e o que isso significa, antes de decidir.

![O cartão](03-card.jpg)

### Validação

Cada campo é verificado antes de se jogar: ninguém dentro de um obstáculo, estrada com largura para uma coluna, caminho de todos os grupos até às duas saídas e ao inimigo, saída para os romanos, distância entre os dois lados. Se falhar, tenta outra vez com uma semente derivada, seis vezes no máximo. Se todas falharem, usa um campo simples e escreve um aviso na consola.

### Arrastar equipamento

![Arrastar](07-dragging-arms.jpg)

- Das reservas para o espaço certo, ou para um homem da lista.
- Do homem para as reservas.
- Entre dois homens: trocam o que tinham.
- Os espaços que servem ficam a dourado. Largar fora, Escape ou fechar a janela não muda nada.
- Os botões **Change** e **Take off** continuam.
- As letras da janela cresceram. Leem-se bem a 1280 × 720.

### Batalhas maiores, mais leves

O motor procura vizinhos numa grelha e deixou de criar listas novas a cada passo. Sete batalhas foram comparadas passo a passo antes e depois: resultado igual.

## Desempenho

Medido com `tools/perf_battle.gd`, a mesma batalha nas mesmas condições, sem mais nada a correr. Numa janela de 1600 × 900, numa GTX 1060, sem sincronização vertical. A coluna «serra» é um campo gerado; O Vau é o mapa antigo.

| Pessoas | R4, O Vau | R5A, O Vau | R5A, serra | R5A, bosque |
|---|---|---|---|---|
| 25 | 117 | 125 | 156 | 142 |
| 50 | 76 | 97 | 109 | 95 |
| 75 | 47 | 64 | 81 | 76 |
| 100 | 35 | 57 | 62 | 67 |
| 150 | 21 | 41 | 45 | 44 |

*Quadros por segundo, em média.*

| Pessoas | Passo da simulação, R4 → R5A | Passo no percentil 95 | Quadro no percentil 95 |
|---|---|---|---|
| 25 | 2,9 → 2,1 ms | 3,5 ms | 11,2 → 10,7 ms |
| 50 | 7,1 → 4,2 ms | 6,9 ms | 19,0 → 13,2 ms |
| 75 | 14,5 → 8,5 ms | 14,0 ms | 31,8 → 21,8 ms |
| 100 | 21,3 → 10,0 ms | 17,6 ms | 44,8 → 25,4 ms |
| 150 | 38,7 → 15,5 ms | 29,1 ms | 79,7 → 39,1 ms |

*O Vau, em janela.*

- **Fazer o campo:** 100 a 200 ms. **Abrir a batalha,** já com isso: 270 a 360 ms, como em O Vau (290 a 400 ms).
- Até 100 pessoas corre à volta de 60 quadros por segundo. Com 150 fica jogável, com quebras.

## O terreno muda a batalha?

`tools/measure_viriato.gd --part=fields`: companhia inicial (13) contra 16 romanos, seis batalhas por célula, no motor real, com Viriato jogado por mãos automáticas. «Avança» ataca logo, «espera» recebe o inimigo.

| Vitórias, avança / espera | Emboscada nossa | Encontro de frente | Romanos surpreendem |
|---|---|---|---|
| Bosque | 67 / 67 % | 17 / 33 % | 0 / 50 % |
| Campo aberto | 17 / 33 % | 0 / 33 % | 17 / 17 % |
| Serra | 17 / 33 % | 0 / 33 % | 33 / 50 % |

- A mesma emboscada ganha-se dois terços das vezes no bosque e um sexto a um terço no campo aberto.
- Esperar é melhor do que avançar em sete das nove células, e igual nas outras duas.
- Seis batalhas por célula são poucas para comparar números próximos. A diferença entre bosque e campo aberto é a única de que me fio.

As batalhas duram 72 a 103 segundos.

**Só visual, sem efeito:** a forma das árvores, as sombras, as manchas do chão e as flores.

## Testes

Bateria completa no estado final: **45 de 45 conjuntos** passam, e os 96 testes de campanha também. Dois são novos: `test_battlefields` (53 verificações) e `test_drag_kit` (21).

- `test_landscape` apanhou um erro meu: a semente dos campos gerados mudava também o desenho dos mapas antigos. Corrigido, sem tocar no teste.
- Um teste de tempo («um passo do mundo em menos de 2 ms») deu 2,05 ms com seis processos a correr ao lado. Sozinho passa. A R5A não mexe nesse passo.
- O CI do GitHub não corre testes do Godot, só os da versão web.

**Trezentas sementes**, cem por terreno, cada uma com uma batalha real a arrancar em cima:

| | À primeira | Noutra tentativa | Campo simples | Tempo mediano |
|---|---|---|---|---|
| Bosque | 95 | 5 | 0 | 146 ms |
| Campo aberto | 98 | 2 | 0 | 144 ms |
| Serra | 97 | 3 | 0 | 152 ms |

Todas as recusas foram pela mesma razão: os dois lados começavam demasiado perto. O tempo foi medido com cinco processos ao mesmo tempo.

**Em janela**, três batalhas começadas no mapa da campanha, com um guião a jogar: emboscada no bosque, encontro no bosque e encontro na serra. Cartão, batalha, relatório e regresso ao mapa.

![Emboscada no bosque](04-ambush-in-the-woods.jpg)

![Encontro na serra](05-meeting-in-the-hills.jpg)

![De volta ao mapa](06-back-on-the-map.jpg)

## Repetir as medições

Na pasta `experiments/godot-sentinel-2d`, com o Godot 4.7.2:

```powershell
$godot = "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --path . --script res://tools/test_battlefields.gd
& $godot --headless --path . --script res://tools/test_drag_kit.gd
& $godot --path . --script res://tools/perf_battle.gd -- --window --ground=rocky
& $godot --headless --path . --script res://tools/measure_viriato.gd -- --part=fields
```

## Decisões tomadas sem perguntar

- O Vau e o acampamento romano ficam para os sítios a que pertencem; tudo o resto no vale é gerado.
- A campanha maior, fora do vale, mantém os mapas fixos.
- Três terrenos, sem travessia de rio gerada: O Vau já faz esse papel.
- Equipar um homem com a arma de outro passou a ser uma troca. Antes, o outro ficava de mãos vazias.
- Quem vem à procura da companhia avança sempre. Antes esperava parado se não visse ninguém.

## Limitações

- Ninguém jogou isto ainda.
- As patrulhas do vale têm 8 homens: os campos grandes estão prontos, mas a campanha ainda não os enche. Isso é da R5B.
- Os números de desempenho da R4 (0,96 / 4,66 / 15,58 ms) vinham de `perf_sim.gd`, que mede o motor antigo. Os daqui são do motor que o jogo usa.
- O campo é feito enquanto a batalha abre: um a dois décimos de segundo.

## Experimentar

```powershell
git -C C:\Users\joseb\sentinel-v08-playtest switch feat/r5a-procedural-battlefields
```

```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64.exe" --path "C:\Users\joseb\sentinel-v08-playtest\experiments\godot-sentinel-2d"
```

1. **Begin**, depois **Tab**: arrastar uma lança das reservas para um homem.
2. Ir para o bosque junto à estrada, a sul de Vau, e carregar em **Lie in ambush**.
3. Ler no cartão em que terreno se vai lutar.
4. Procurar outra patrulha noutro terreno e comparar.
