# V0.10a — Aldeias interativas

Uma aldeia lusitana que se percorre a pé, em vez de um menu. Base: `experiment/sentinel-v05b-guerrilla-warfare` (`3594357`). `main` intocada.

## Como experimentar
1. Arrancar o jogo (cena principal). A companhia começa ao lado do Vau.
2. No painel do Vau, **Entrar**. WASD para andar, **E** para falar. A estrada a sul (ou a vereda a leste) volta ao mapa.
3. Estados: `godot --path . -s res://tools/capture_village.gd -- --out=DIR --id=vau --state=calm|resistance|fearful|scarce|punished`.

## O que há
- **Chefe** (casa grande a norte): fala conforme o estado; pede o que a aldeia precisa; envia voluntários (`Interactions.run("recruit")`).
- **Celeiro**: comprar 5 medidas (`Commands.buy_food`) ou deixar 5 do nosso grão (`Commands.give_food`, dá confiança).
- **Ferraria** (só onde há `smith`: Vau e Fonte): comprar a próxima peça (`Interactions.run("smith")` → `Commands.buy_arms`).
- Casas, fogueira, curral, campos e gente com rotinas simples (trabalham, esperam, afastam-se ou vêm cumprimentar).
- Interface: nome da aldeia e uma linha de ajuda que desaparecem; um prompt só quando há alguém ao alcance; um painel de diálogo com ≤ 4 opções. **Nenhum indicador permanente.**

## Estado visual (lido do registo da aldeia, `VillageLook`)
| Estado | Edifícios e terreno | Pessoas |
|---|---|---|
| calma | ferraria acesa, celeiro cheio, campos verdes, mó/estendal/cepo às portas | ferreiro na bigorna, lavrador à enxada, conversa à fogueira, joeira no celeiro |
| resistência | como a calma, com lanças e escudos encostados à casa do chefe | jovens com lanças à espera; os outros vêm ao encontro |
| medo (colaborante/receosa) | estandarte romano, fogueira apagada, nada deixado às portas | recolhidos junto às casas |
| escassez | celeiro aberto e vazio, cestos virados, boa parte dos campos em restolho, menos gado | parados à porta do celeiro |
| castigada/queimada | ferraria, celeiro e casas ardidas, campos negros, curral desfeito, sem gado | poucos, afastam-se |

A geometria é a mesma nos cinco: mudam a imagem de cada edifício, a máscara do chão e quem está onde.

## Acabamento visual
- **Edifícios** (`assets/vau/v_*.png`): modelos próprios, feitos por código em Blender (`tools/village_art/render.py`) e reduzidos à paleta e ao contorno do pack (`bake.py`). Ferraria: acesa, apagada, ardida. Celeiro: cheio, meio, vazio, ardido. Três casas diferentes, a do chefe e uma ardida.
- **Civis** (`assets/vau/civil32.png`): homem, mulher, ancião, ferreiro, lavrador e chefe, quatro aspetos cada, com andar, repouso e gesto de ofício (`tools/vau_art/civil.js`, o mesmo gerador das folhas de guerreiros).
- **Chão** (`VillageGround` + `canvas_env_village_ground.gdshader`): caminhos pisados de largura irregular até às portas, praça, fuligem, curral e campos lavrados. A cor do céu vem de `grade.gdshaderinc`, partilhada com `grade.gdshader` (resultado idêntico ao anterior, pixel a pixel).
- **Retirado por parecer artificial:** tufos de relva nas bermas, anel de troncos na praça, retângulos de riscas.

Refazer a arte (Blender 5.3, Python com numpy e Pillow, Node com `pngjs`):
```
blender -b --factory-startup -P tools/village_art/render.py -- DIR
python tools/village_art/bake.py DIR && python tools/village_art/crops.py
node tools/vau_art/civil.js
```

## Decisões
- **Sem estado novo.** A cena não guarda nada: lê e altera o mesmo dicionário de campanha pelos comandos existentes. O save/load é, por isso, o já existente; `acted` dispara o autosave de `GameRoot`.
- **Sem tempo.** Entrar, sair e negociar não avançam horas; a campanha fica congelada (`place != null`) como em Oxthraca.
- **Reutilizado:** pipeline de cenas locais (`ScenarioMapLoader`, `EaglesRoadMap`, `MapRenderer2D`, `ExplorationAvatar2D`, `TacticalCamera2D`), `Interactions`/`Commands`/`Settlements`, `Strings` (en + pt-PT), arte `vau` e `oxthraca`.
- **Dados:** `local_scene: "village"` nas 11 aldeias (castros ficam de fora); `vau` ganha ferreiro para a aldeia inicial ter ferraria jogável.
- **Novo:** `scripts/exploration/village_{look,layout,folk,hud,ground,scene_2d}.gd`; `MapRenderer2D` fica igual à base; `Interactions` `enter` para aldeias; `GameRoot._open_village`.

## Limitações
- As aldeias partilham praça, chefe, celeiro, ferraria, campos e curral nos mesmos sítios; só mudam as casas, as árvores e as pessoas. Uma convence; onze seguidas vão parecer a mesma.
- O medo é o estado menos distinto visto de longe: lê-se no estandarte, na fogueira apagada e nos campos sem gente.
- À noite as pessoas continuam às mesmas tarefas. Não há inverno próprio.
- Só há sprites de perfil; ninguém se senta nem entra em casa. A companhia aparece sempre de falcata em punho (sprite existente do Viriato).
- O estado visual fixa-se à chegada; só as falas reagem a mudanças feitas lá dentro.
- Castros ainda não.

## Desempenho
Vau, 1600×900, OpenGL3, sem vsync, média de 1500 fotogramas, duas passagens: 4,4 ms por fotograma (antes 4,7–4,9), 251 draw calls (antes 334), 79 MB de texturas (antes 78). Entrar na aldeia demora 150–310 ms (antes 110–280).

## Evidência
`antes_depois_*.jpg` compara `f5a1a35` com o acabamento, no mesmo enquadramento. `vau_*.jpg` mostra os cinco estados, a praça, o campo, o chefe e o celeiro vazio; `habitantes.png`, os seis papéis. Capturas de janela real (`tools/capture_village.gd`). Testes: `tools/test_village.gd` (61 verificações, 53 anteriores mais 8 do que se vê em cada estado).
