# O Vau · Padrão de composição para mapas táticos

[Comparador local](index.html) · [Vale original](antes/vale.webp) · [Proposta](depois/vale.webp) · [Vau](depois/vau.webp) · [Subida](depois/serra.webp)

Abrir `index.html` depois de obter a pasta completa. Cada par mostra o mesmo mapa de 64 × 40 células da V0.2, à mesma hora e com a mesma câmara. As capturas estão fora da importação do Godot. A primeira revisão é à escala de jogo. Usar o plano próximo para encontrar emendas.

## Como compor o próximo mapa

1. **Desenhar o percurso antes de povoar o terreno.** Escolher uma entrada, uma passagem dominante e um ponto de referência que indique a saída. No Vau a estrada clara guia o olhar até à água e as coberturas de colmo identificam a aldeia. Fazer a primeira leitura com a interface oculta. Repetir com as formações e a interface ativas.
2. **Reservar espaço para a água na geometria inicial.** Neste mapa só há duas ou três células de leito em cada linha. O desenho ganhou 23% de largura média dentro da mesma máscara. Para um rio como o da proposta C, experimentar 4–6 células de água nas bolsas largas, 2–3 nos apertos e pelo menos uma célula sobreposta entre linhas. Escolher as travessias antes de gerar as margens. Estas medidas são referências para mapas novos. Mudar terreno bloqueado exige validação tática separada.
3. **Variar o ritmo das margens.** Alternar um afloramento, um remanso com juncos e uma margem aberta. Evitar pares simétricos. A espuma acompanha as pedras. Usar lajes escuras no centro do vau e reduzir a densidade nas aproximações. O caminho da ponte deve tocar o tabuleiro dos dois lados.
4. **Construir o relevo por massas.** Agrupar granito em peças curtas e compridas, alternar a altura da crista e sobrepor as juntas. Colocar silvas e pedras pequenas no sopé. Interromper as faces em cada passagem. No Vau, cada conjunto de células de subida recebe um só lanço de degraus de terra e lajes irregulares. É uma interpretação artística de um caminho rural da Idade do Ferro.
5. **Manter continuidade entre cotas.** Fazer os trilhos curvar até aos patamares. Conservar visível pelo menos a entrada da passagem sob as copas. Um atalho decorativo que atravessa rocha ou água induz o jogador em erro. Rever a passagem ao nível dos soldados.
6. **Distinguir clareira de vazio.** Marcar áreas expostas com variações discretas de solo, ervas e cascalho. Concentrar os contrastes fortes nas orlas. Dentro da floresta usar manchas mais escuras e sombras das copas. Nas zonas de formação manter livres as silhuetas dos soldados. Verificar os marcadores de preparação e as saídas com a interface ligada.
7. **Dar sinais de ocupação à aldeia.** Fazer os trilhos convergir no terreiro e agrupar lenha, cestos e barro perto das casas. Usar o fogo como ponto de referência à noite. Confirmar que a luz não apaga as texturas das paredes.

## Divisão de trabalho proposta

| Responsável | Ficheiros ou dados | Entrega |
|---|---|---|
| Freebuff · composição | Duplicar `assets/vau/valley.tres` por região | Ajustar famílias, cadência, densidade e semente. Escolher a variante à escala tática e guardar as vistas aprovadas. |
| Expansão ambiental | PNG separados em `assets/vau/` e respetivos ficheiros de importação | Acrescentar alternâncias de granito, juncos, urze, árvores ou faces. Registar o nome sem extensão na família do perfil. |
| Claude Terminal · ligação | Atribuir `renderer.profile` antes de `renderer.setup(map)` | Fornecer a geometria existente. Confirmar máscaras, pontos de passagem, correspondência das unidades e igualdade do estado simulado. |

O perfil predefinido está em [valley.tres](../../assets/vau/valley.tres). Os parâmetros são locais ao cenário. A semente visual é independente da semente da simulação.

```gdscript
var renderer = MapRenderer2D.new()
renderer.profile = preload("res://assets/vau/valley.tres").duplicate()
renderer.profile.seed_value = 214
renderer.profile.patch_count = 132
renderer.profile.bank_interval = Vector2i(16, 38)
add_child(renderer)
renderer.setup(map)
```

| Família | Referência em píxeis de origem | Ponto de encaixe |
|---|---|---|
| bank_stones | 51–66 de largura | Base da pedra na margem |
| rushes | 25 de largura | Pés das hastes na água |
| low_scrub | 48–49 de largura | Raiz junto ao sopé |
| cliff_short / cliff_wide | 85 × 59 / 132 × 47 | Faixa de erva superior, sombra no pé |
| border_trees | 65–165 de largura | Base do tronco |

Cada PNG deve ter transparência, origem no centro da base, luz de cima à esquerda e pouco espaço transparente nas bordas. A repetição de um nome aumenta a sua frequência. O perfil é verificado antes da montagem. O atlas [landscape.png](../../assets/vau/landscape.png) acrescenta quatro variantes por linha de terra, sombra, vegetação, pedra seca, pedra molhada, degraus, cascalho e espuma. Para o reconstruir, executar `npm --prefix tools/vau_art ci` e `node tools/vau_art/landscape.js`.

## Revisão e limites

Executar na pasta do projeto com Godot 4.7.2. A última linha requer uma janela. Escolher uma pasta nova para as capturas para preservar a referência.

```sh
godot --headless --import
godot --headless -s tools/test_landscape.gd
godot --headless -s tools/test_integration_2d.gd
godot --headless -s tools/test_sentinel_2d.gd
godot --fixed-fps 60 --resolution 1920x1080 -s tools/review_landscape.gd -- /tmp/revisao-vau
```

- O teste de paisagem desta referência exige três subidas e um rio contínuo. Testa 24 sementes e repete a primeira. Mede cada linha de água, valida as áreas reservadas e compara os dados táticos antes e depois. Adaptar as expectativas de contagem e as câmaras ao aprovar outro mapa.
- O adaptador atual pressupõe um rio com um intervalo de água por linha, um vau, uma ponte, uma aldeia e trilhos que progridem no eixo horizontal. Para afluentes, ilhas, várias aldeias ou travessias múltiplas, separar as componentes do terreno antes de lhes aplicar as mesmas peças. A variação de semente altera a composição ambiental sobre a geometria dada.
- Rever sem interface, com interface, sob chuva e à noite. Reprovar se houver degraus fora do corredor, água sobre solo transitável, uma parede sem interrupção na passagem ou uma copa a esconder a leitura da subida.
- Base verificada em `6729249` e numa cópia da cena de prática de `f98276f`. O mapa estratégico da campanha usa outro desenho. O teste de integração das duas versões emite avisos de objetos por libertar ao sair, também reproduzidos na V0.2 original.
