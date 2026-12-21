# V0.10a — Aldeias interativas

Uma aldeia lusitana que se percorre a pé, em vez de um menu. Base: `experiment/sentinel-v05b-guerrilla-warfare` (`3594357`). `main` intocada.

## Como experimentar
1. Arrancar o jogo (cena principal). A companhia começa ao lado do Vau.
2. No painel do Vau, **Entrar**. WASD para andar, **E** para falar. A estrada a sul (ou a vereda a leste) volta ao mapa.
3. Estados: `godot --path . -s res://tools/capture_village.gd -- --out=DIR --id=vau --state=calm|resistance|fearful|scarce|punished [--hour=23] [--lang=pt-PT]`.

## O que há
- **Chefe** (casa grande a norte): fala conforme o estado; pede o que a aldeia precisa; envia voluntários (`Interactions.run("recruit")`).
- **Celeiro**: comprar 5 medidas (`Commands.buy_food`) ou deixar 5 do nosso grão (`Commands.give_food`, dá confiança).
- **Ferraria** (só onde há `smith`: Vau e Fonte): comprar a próxima peça (`Interactions.run("smith")` → `Commands.buy_arms`).
- Casas, fogueira, curral, rebanho, campos e gente ocupada com as suas tarefas (ver «Depois do primeiro playtest»).
- Interface: nome da aldeia e uma linha de ajuda que desaparecem; um prompt só quando há alguém ao alcance; um painel de diálogo com ≤ 4 respostas (rato, setas, W/S, Enter ou número). **Nenhum indicador permanente.**

## Estado visual (lido do registo da aldeia, `VillageLook`)
| Estado | Edifícios e terreno | Pessoas |
|---|---|---|
| calma | ferraria acesa, celeiro cheio, campos verdes, mó/estendal/cepo às portas | ferreiro na bigorna, lavrador à enxada, conversa à fogueira, joeira no celeiro |
| resistência | como a calma, com lanças e escudos encostados à casa do chefe | jovens com lanças à espera; os outros vêm ao encontro |
| medo (colaborante/receosa) | estandarte romano, fogueira apagada, nada deixado às portas | poucos; recolhem a casa quando a companhia se aproxima e voltam depois |
| escassez | celeiro aberto e vazio, cestos virados, boa parte dos campos em restolho, menos gado | parados à porta do celeiro |
| castigada/queimada | ferraria, celeiro e casas ardidas, campos negros, curral desfeito, sem gado | quatro pessoas, sem ofícios |

A geometria é a mesma nos cinco: mudam a imagem de cada edifício, a máscara do chão e quem está onde.

## Acabamento visual
- **Edifícios** (`assets/vau/v_*.png`): modelos próprios, feitos por código em Blender (`tools/village_art/render.py`) e reduzidos à paleta e ao contorno do pack (`bake.py`). Ferraria: acesa, apagada, ardida. Celeiro: cheio, meio, vazio, ardido. Três casas diferentes, a do chefe e uma ardida.
- **Civis** (`assets/vau/civil32.png`): treze folhas (doze de pessoas e uma de ovelhas), quatro aspetos cada, com andar, repouso e gesto de ofício (`tools/vau_art/civil.js`, o mesmo gerador das folhas de guerreiros).
- **Chão** (`VillageGround` + `canvas_env_village_ground.gdshader`): caminhos pisados de largura irregular até às portas, praça, fuligem, curral e campos lavrados. A cor do céu vem de `grade.gdshaderinc`, partilhada com `grade.gdshader` (resultado idêntico ao anterior, pixel a pixel).
- **Retirado por parecer artificial:** tufos de relva nas bermas, anel de troncos na praça, retângulos de riscas.

Refazer a arte (Blender 5.3, Python com numpy e Pillow, Node com `pngjs`):
```
blender -b --factory-startup -P tools/village_art/render.py -- DIR
python tools/village_art/bake.py DIR && python tools/village_art/crops.py
node tools/vau_art/civil.js
```

## Depois do primeiro playtest (7/10)
Comparação com `58b08d4` em `playtest_antes_depois_*.jpg`; movimento em `mov_*.webp`.

| Problema relatado | Causa | O que mudou |
|---|---|---|
| Barreira de árvores | 180 árvores em anel desenhadas pelo `MapRenderer2D` | Anel desligado nas aldeias (`open_country`). Muros de pedra solta, cancelas, mato e bosquetes; pasto e campos do outro lado; caminhos que seguem para fora |
| Pouca gente | 12 figuras no Vau, contando com os bois | Vau calmo: 14 pessoas. Escassez 9, medo 7, castigada 4, noite 7. Varia com as famílias da aldeia |
| Seguem o jogador | O hábito «cumprimentar» usava a posição do jogador como destino a cada fotograma | Um só cumprimento por visita, até um ponto fixo a ≤ 34 px do posto. Os outros levantam os olhos uma vez e continuam |
| Não se percebe o que fazem | Gestos iguais e sem objetos | Ferreiro na bigorna com faíscas, lavrador à enxada, moleira na mó, lenhador no cepo, carregadores de cântaro e de lenha que pousam e pegam, pastor com rebanho, gente sentada à fogueira |
| Diálogo simples demais | Uma caixa preta com a fonte por omissão | Nome, função, fala e respostas com hierarquia; tipos do jogo; couro escuro com um filete de bronze; resposta escolhida realçada. Vozes distintas para chefe, guarda do celeiro e ferreiro; as recusas são ditas por eles |

**Noite:** ninguém nos campos, forja apagada (o ferreiro atende na mesma), três pessoas à fogueira, um vigia, gado e ovelhas recolhidos.

**Escolhas:** sem rótulos sobre as cabeças nem simulação de necessidades: cada pessoa tem um posto ou um percurso fixo, calculado à chegada. O limite do mapa é o que um campo teria (muro, mato, cancela). Retirado por parecer artificial: arbustos em coluna, muros perfeitamente direitos, uma cancela solta no meio do pasto.

## Decisões
- **Sem estado novo.** A cena não guarda nada: lê e altera o mesmo dicionário de campanha pelos comandos existentes. O save/load é, por isso, o já existente; `acted` dispara o autosave de `GameRoot`.
- **Sem tempo.** Entrar, sair e negociar não avançam horas; a campanha fica congelada (`place != null`) como em Oxthraca.
- **Reutilizado:** pipeline de cenas locais (`ScenarioMapLoader`, `EaglesRoadMap`, `MapRenderer2D`, `ExplorationAvatar2D`, `TacticalCamera2D`), `Interactions`/`Commands`/`Settlements`, `Strings` (en + pt-PT), arte `vau` e `oxthraca`.
- **Dados:** `local_scene: "village"` nas 11 aldeias (castros ficam de fora); `vau` ganha ferreiro para a aldeia inicial ter ferraria jogável.
- **Novo:** `scripts/exploration/village_{look,layout,folk,hud,ground,scene_2d}.gd`; `MapRenderer2D` fica igual à base; `Interactions` `enter` para aldeias; `GameRoot._open_village`.

## Limitações
- As aldeias partilham praça, chefe, celeiro, ferraria, campos e curral nos mesmos sítios; só mudam as casas, as árvores e as pessoas. Uma convence; onze seguidas vão parecer a mesma.
- O medo é o estado menos distinto visto de longe: lê-se no estandarte, na fogueira apagada e na pouca gente.
- As rotinas são ciclos: quem ficar vários minutos a olhar vê-as repetir. Não há horários intermédios, só dia e noite; não há inverno próprio.
- As pessoas podem sobrepor-se por instantes ao cruzarem-se ou ao passarem pela companhia; não se desviam.
- Só há sprites de perfil; ninguém tem costas nem frente. A companhia aparece sempre de falcata em punho (sprite existente do Viriato).
- O estado visual e a hora fixam-se à chegada; só as falas reagem a mudanças feitas lá dentro.
- Castros ainda não.

## Desempenho
Vau, 1600×900, OpenGL3, sem vsync, 1500 fotogramas, duas passagens alternadas com `58b08d4` na mesma sessão: 3,3–3,4 ms por fotograma (antes 4,4–4,5), 185 draw calls (antes 251), 86 MB de texturas (antes 79). Vista geral afastada: 482 draw calls (antes 1121). Entrar na aldeia: 170–340 ms (antes 190–300).

## Evidência
Capturas de janela real (`tools/capture_village.gd`): os cinco estados, a noite, o quintal, o curral, os limites a sul e a oeste, e os três diálogos (`vau_fearful_keeper.jpg` em português, com recusa). `mov_oficios.webp`, `mov_dia_cumprimento.webp` e `mov_noite.webp` mostram a aldeia em movimento; `habitantes.png`, as treze folhas. Testes: `tools/test_village.gd` (78 verificações).
