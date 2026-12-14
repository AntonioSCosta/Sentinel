# Sentinel · O Vau

Independent Godot 2D art study for Tribola. Open `project.godot` in **Godot 4.7.2 Standard** and press F5. The checked-in art runs offline. English and European Portuguese are available with **L**.

![O Vau, Godot 4.7.2, 75 people at 32 px](review/dia.png)

[Chuva](review/chuva.png) · [Noite](review/noite.png) · [Folha de personagens](review/elenco.html) (abrir localmente no browser)

## Avaliação visual

Clica no chão para mover Viriato. O pequeno sinal dourado marca os pés. Clica numa fogueira para a apagar ou reacender. As travessias são a ponte a norte e o vau na estrada. A câmara percorre uma área maior do que o enquadramento inicial.

| Tecla | Função |
|---|---|
| WASD ou arrastar com o botão direito | Deslocar a câmara |
| Roda · R | Zoom · repor o enquadramento |
| 1 · 2 · 3 | Dia · chuva · noite |
| 4 · 5 · 6 | 25 · 75 · 150 soldados |
| X | Trocar 24 e 32 px mantendo o tempo da marcha |
| Espaço · T | Pausa · reiniciar a marcha e a posição de Viriato |
| H · L | Legenda · idioma |

Experimenta **5**, **T** e depois **X**. Repete com **6**. O total inclui Viriato. Dois bois, uma carroça e um estandarte são elementos adicionais. Os grupos repetem uma coreografia visual. Só Viriato navega. A coluna volta a entrar pela outra margem do enquadramento, o que se vê ao afastar a câmara. Não há combate, IA tática, colisão entre soldados, campanha ou ligação às gravações. O protótipo do Antigravity fica separado.

## Montagem

- `valley.gd` define os traçados, o terreiro, as margens, as casas, as peças de granito e as plantas. A relva repete-se em duas direções. Os materiais dos caminhos, estrada e rio repetem-se ao longo de faixas deformadas pelos seus pontos. A ponte e o pavimento do vau são peças distintas. Ao mudar o rio, revê as coordenadas da ponte, o trecho pavimentado em `_draw` e as duas travessias no teste.
- `stage.gd` monta os planos, define o posicionamento dos grupos, ordena os pés em Y, atenua obstáculos em frente a Viriato e cria uma grelha A* de 5 px a partir das travessias e bases dos obstáculos. Ao compor outro mapa, ajusta também os pontos de partida e a coreografia em `pose`.
- `light.gdshader` trata a luz do cenário. `weather.gd` desenha água, chuva, fumo, fogo e pontos de luz. Os três ambientes usam as mesmas texturas e geometria.
- `tools/figures.js` e `pixels.js` desenham as figuras por camadas de píxeis. `looks.json` combina cabelo, barba, túnica, escudo, capacete, equipamento e experiência em quatro perfis. Algumas funções reservam características distintivas. Viriato mantém uma identidade própria. As alternativas são compiladas antes da execução. Cada folha inclui dez funções, quatro variantes e nove poses por linha de variante, com oito passos e uma pose de repouso. As duas escalas usam grelhas próprias. A silhueta neutra de Viriato mede 24 ou 32 px com o contorno. Adornos podem ultrapassar essa altura.
- `tools/raw` contém duas folhas ambientais assistidas por geração de imagem e os respetivos pedidos de desenho. `build.js` extrai as peças selecionadas, ajusta a resolução e recompõe as folhas de personagens. `ground.js` gera os materiais repetíveis, a ponte, a sombra e o brilho. A cena não lê as imagens de referência, as capturas nem o diretório de ferramentas.

## Reprodução técnica

Na pasta deste projeto, usa Node 24 apenas para reconstruir as imagens. Os comandos Godot pressupõem o executável no PATH.

```sh
npm --prefix tools ci
npm --prefix tools run build
npm --prefix tools test
godot --headless --import
godot --headless -- --test
godot --headless -s tools/smoke.gd
godot
```

Para exportar instala os modelos oficiais da versão do editor. Cria previamente as pastas `build` e `build/play`.

```sh
godot --headless --export-release Windows build/Sentinel-Vau.exe
godot --headless --export-release Web build/play/index.html
python -m http.server 8080 --directory build/play
```

Abre http://localhost:8080 com WebGL 2. A exportação Web usa uma única thread. Para reproduzir os dois vídeos usa `bash tools/film.sh /tmp/vau-review` com um ecrã ativo e FFmpeg com libx264 e drawtext. As capturas usam tempo fixo. Os 24 fotogramas por segundo do vídeo não constituem uma medição de desempenho.

Validação realizada em Linux com Godot 4.7.2 e no Chromium com WebGL 2 por software. O executável Windows x64 foi exportado sem assinatura. Falta a avaliação visual e de desempenho em Windows com a GTX 1060.

[Godot Engine · MIT e licenças de terceiros](https://godotengine.org/license/)
