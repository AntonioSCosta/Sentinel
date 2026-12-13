# Tribola · Comparação visual

[Filme comparativo em MP4](./antes-depois.mp4) · 12 segundos · 4 planos

**Em cima** fica a versão [aa81338](https://github.com/AntonioSCosta/Sentinel/commit/aa813386a9589181c1398cc03139fa3305623713). **Em baixo** fica a proposta [f987ac5](https://github.com/AntonioSCosta/Sentinel/commit/f987ac50835c5704808d7a9ef1a04c9fbd30d486). A cena, os enquadramentos e o perfil médio são os mesmos. A proposta ativa os refinamentos A1 e B1 por defeito.

Capturas da partida no Godot 4.7.2 com Forward+ e semente 3. Só a vista inicial da partida mantém a interface visível. As imagens foram reduzidas de 1600 × 900 para consulta no telemóvel. Cada plano do vídeo tem 960 × 448 a 12 fotogramas por segundo, com som montado a partir dos ambientes e passos do jogo.

### Vale
![Vale](vale.jpg)
### Vista aérea
![Vista aérea](aerea.jpg)
### Vista tática
![Vista tática](tatica.jpg)
### Vista inicial da partida
![Interface do jogo](partida.jpg)
### Coluna na estrada
![Coluna na estrada](marcha.jpg)
### Ao nível dos soldados
![Ao nível dos soldados](soldados.jpg)
### Escarpa de granito
![Escarpa de granito](socalco.jpg)
### Margem do ribeiro
![Margem do ribeiro](fetos.jpg)
### Caminho
![Caminho](caminho.jpg)

[Repetir as capturas e comparar o terreno no Godot](../../../../../experiments/godot-tribola/tools/review_environment.gd). A verificação inclui alturas, 469 obstáculos, custos de navegação e acessibilidade. A máquina de teste usou Vulkan por software. Nas 16 posições de câmara medidas, as chamadas de desenho aumentaram em média 12,4% e as primitivas 1,8%. O desempenho na GTX 1060 de 6 GB fica por medir.
