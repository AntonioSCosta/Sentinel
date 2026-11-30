# Logística romana — pack 1: carro, carga e junta de tiro

Conjunto independente de modelos para a coluna de abastecimento romana do jogo (Guerras Lusitanas, séc. II a.C.).
Este pack cobre **um carro de duas rodas carregado, as peças modulares que o compõem, um jugo e um boi de tiro
esqueletado**. Não está integrado no simulador tático: não toca no terreno, nas tropas, na flora nem na jogabilidade,
e não é importado por nenhum módulo do jogo.

Estado: **primeiro protótipo completo (carro + junta de dois bois) pronto para aprovação visual**.

## O que está aqui

| Peça | GLB | LOD0 / LOD1 (triângulos) | Pivot |
|---|---|---|---|
| Carro de duas rodas carregado | `assets/roman-logistics/models/cart.glb` | 2 480 / 1 080 | centro da base, no chão |
| Jugo de tiro para dois bois | `.../yoke.glb` | 340 / 252 | argola de engate (origem) |
| Boi de tiro, esqueletado | `.../ox.glb` | 1 673 / 889 | centro da base, no chão |
| Roda raiada com aro de ferro (modular) | `.../wheel.glb` | 416 / 264 | centro do cubo |
| Saco de cereal | `.../sack_grain.glb` | 128 / 60 | centro da base, no chão |
| Ânfora Dressel 1A | `.../amphora_dressel1.glb` | 230 / 80 | centro da base, no chão |
| Caixote de tábuas | `.../crate.glb` | 84 / 12 | centro da base, no chão |
| Rolo de corda | `.../rope_coil.glb` | 126 / 50 | centro |

Cada GLB traz os dois LODs no mesmo ficheiro, como nós `log_<id>_LOD0` e `log_<id>_LOD1`. O pack soma **5 477
triângulos no LOD0 e 2 687 no LOD1**; o carro carregado fica dentro do orçamento de 1 500–2 500 pedido e o boi dentro
do de 1 500–2 500 / 600–1 200.

O carro **não é uma malha única**: o corpo é o nó `log_cart_LODn` e as rodas (`wheel_L_Ln`, `wheel_R_Ln`), os sacos, as
ânforas, o caixote e a corda são nós filhos. É isso que permite rodar as rodas com a distância percorrida e tirar
carga sem duplicar modelos.

Ficheiros gerados (não editar à mão): `assets/roman-logistics/manifest.json` — medidas, LODs, materiais, texturas,
nós filhos, esqueleto, animações, transforms de engate e orçamentos medidos pelo próprio pipeline
(`tools/logistics-assets.mjs`).

## Base histórica

O carro é um **plaustrum** de duas rodas, o veículo de carga corrente no Mediterrâneo ocidental republicano: caixa de
tábuas sobre dois barrotes, rodas raiadas com aro de ferro, timão simples para a junta de animais.

| Elemento | Medida no modelo | Base |
|---|---|---|
| Bitola (entre rodas) | 1,26 m | reconstruções publicadas de um plaustrum romano |
| Roda | Ø 0,92 m, 8 raios, aro de ferro de 22 mm | idem; aro de ferro para estrada de terra batida |
| Caixa | 1,95 × 1,12 m, 0,30 m de altura útil | idem |
| Carga | ~250–300 kg | carro de duas mulas (Roth 1999, *The Logistics of the Roman Army at War*) |
| Ânfora | Dressel 1A, 1,00 m, ~26 L | Peacock & Williams 1986, *Amphorae and the Roman Economy* |
| Boi | 1,50 m à cernelha, 2,24 m do focinho à cauda | boi de trabalho (Bos taurus, macho castrado); animais de tração romanos eram bois, não touros nem vacas |

Decisões de encenação:

- **Três ânforas deitadas** atravessadas na caixa, duas em baixo e uma encaixada por cima. A Dressel 1A tem base em
  espigão e não se aguenta de pé durante a marcha; deitada e calçada é como aparece nas reconstruções.
- **Três sacos de cereal** atrás das ânforas, ~50 kg cada (um módio de trigo ≈ 6,5 kg; um saco de mercado leva 7–8).
- **Dois bois ao jugo**, não mulas: é a junta de tração atestada para cargas pesadas na península e a que aguenta a
  caixa de ~1 m³ com 250–300 kg em piso de terra.
- **Jugo de canga** (jugum) com arco de vime sobre cada cachaço e argola de ferro ao meio, ligada ao timão por uma
  corrente curta — a montagem simples que as reconstruções experimentais usam para pares de bovinos.
- **Sem albardas nem correias de peito**: fora do âmbito até o primeiro protótipo ser aprovado.

## Junta de tiro: dimensões e transforms de engate

O manifesto publica o bloco `hitch`, que é exactamente o que a página de pré-visualização usa. O carro fica na
origem, virado para +Z; o jugo e os bois encaixam por translação, sem rotações.

| Nó | Transform (x, y, z) | Notas |
|---|---|---|
| Timão (ponta) do carro | `0, 0.897, 2.975` | ponto de engate do carro, a 0,90 m do chão |
| Jugo | `0, 0.897, 2.975` | a argola de engate coincide com a ponta do timão; viga a 1,40 m |
| Boi esquerdo | `-0.52, 0, 2.325` | 0,65 m atrás do jugo, cachaço sob a viga |
| Boi direito | `+0.52, 0, 2.325` | idem, espelhado |
| Raio da roda | `0.462` m | uma volta = 2,90 m de avanço |

O jugo tem 1,87 m de viga, 0,63 m de altura (argola ao topo da viga) e os arcos descem até 0,07 m acima da argola.
Os bois ficam a 1,04 m entre si — a bitola do par — e as pontas dos chifres passam 0,10 m além da viga, como nos
jugos reais.

## Escala e eixos

- Unidades: **metros**, escala 1:1. A caixa fica a 0,80 m do chão, o topo da carga a ~1,48 m, o cachaço dos bois a
  1,35 m.
- glTF: **+Y** para cima, **frente +Z** (o timão e o focinho dos bois apontam para +Z), como nas peças do mapa. Em
  Blender a frente é −Y; os objetos são rodados 180° em Z à saída do gerador para manter a convenção.
- Pivots: centro da base no chão (y = 0) para o carro, o boi e os props apoiados; a roda no centro do cubo, o rolo no
  centro, o jugo na argola de engate.
- Carro: 4,37 m de comprimento com timão, 1,47 m de largura. Junta completa (carro + jugo + dois bois): 5,0 m.

## Materiais, texturas e LODs

Um único material, `M_logistica_atlas`, por modelo: um atlas de cor de 1024² e um normal map de 1024² (512² nas
peças pequenas e no jugo), gerados em numpy pelo próprio construtor — sem scans nem texturas de terceiros. O boi tem
o seu próprio atlas (`draft_atlas_color/normal.png`) com os tiles de pelo, pelo claro, chifre e casco, mas mantém o
mesmo nome de material.

| Tile (carro) | Conteúdo | Retângulo UV (x0, y0, w, h) |
|---|---|---|
| wood | madeira de tábua, veios finos | 0,006 / 0,506 / 0,488 / 0,488 |
| clay | barro cozido, engobe claro | 0,506 / 0,506 / 0,488 / 0,488 |
| linen | tecido de linho (sacos) | 0,006 / 0,006 / 0,321 / 0,488 |
| rope | corda de três cordões | 0,339 / 0,006 / 0,321 / 0,488 |
| iron | ferro forjado (aros, cravos) | 0,672 / 0,006 / 0,322 / 0,488 |

Os GLB finais são **GLB simples**, sem extensões: não precisam de meshopt, quantização nem descodificador KTX2 — o
`GLTFLoader` do Three.js carrega-os tal como estão. As texturas vão embutidas em JPEG q90 (`tools/logistics-assets.mjs`).

LOD1 usa a mesma silhueta com menos segmentos (rodas de 10 lados, sacos e ânforas de 6, caixote sem ripas, boi com
metade dos anéis). Serve para a coluna vista a partir de ~40 m; o LOD0 é o que a página de pré-visualização mostra por
omissão.

## Estados de carga

A carga são nós filhos do corpo do carro, com nomes estáveis: `cargo_sack_1..3`, `cargo_amphora_1..3`,
`cargo_crate_L0`, `cargo_rope_L0`. Esconder ou mostrar esses nós (sem duplicar modelo) dá os quatro estados:

| Estado | Nós visíveis | Uso |
|---|---|---|
| Carregado | todos | coluna em marcha |
| Parcialmente carregado | sacos 1 e 3, ânforas 1 e 3, caixote | carro já descarregado em parte no acampamento |
| Vazio | nenhum | carro à espera de carga, coluna ligeira |
| Abandonado / imobilizado | nenhum; carro inclinado 0,30 rad com o timão no chão, bois e jugo fora | carro perdido, eixo partido ou junta morta |

A inclinação de 0,30 rad é a que põe a ponta do timão (2,975 m à frente, 0,897 m de altura) no chão; em jogo o mesmo
efeito faz-se rodando o nó do carro em X.

## Animação

`ox.glb` traz o esqueleto (20 ossos: raiz, bacia, coluna, pescoço, cabeça, cauda e os quatro membros) e duas ações:

- **Idle** — respiração lenta, cabeça e orelhas a mexer; 120 frames a 24 fps.
- **Walk** — passo em ciclo fechado (diagonais alternadas, balanceio do tronco e da cabeça); 32 frames a 24 fps.

São ciclos simples, sem sistema de comportamento: nada de pastoreio, reação a ameaças nem controlo de junta. A rotação
das rodas é proporcional à distância: `angle -= distance / 0.462` rad, uma volta por 2,90 m.

## Reconstruir

```bash
# 1. geometria, atlas, banco de ensaio e .blend do carro
LD_LIBRARY_PATH=$HOME/opt/blender-libs/usr/lib/x86_64-linux-gnu LIBGL_ALWAYS_SOFTWARE=1 \
  blender -b --factory-startup -P art/blender/roman_logistics/src/logistics_build.py -- \
  art/blender/roman_logistics/roman_logistics.blend art/blender/roman_logistics/texturas

# 2. boi: geometria, atlas, esqueleto e ações
blender -b --factory-startup -P art/blender/roman_logistics/src/draft_build.py -- \
  art/blender/roman_logistics/draft_team.blend art/blender/roman_logistics/texturas

# 3. renders de revisão (carro: 3 vistas; boi: perfil/três-quartos/pormenor; junta: 6 vistas)
blender -b art/blender/roman_logistics/roman_logistics.blend \
  -P art/blender/roman_logistics/src/render_logistics.py -- production/qa/evidence/logistics 24
blender -b art/blender/roman_logistics/draft_team.blend \
  -P art/blender/roman_logistics/src/render_draft.py -- production/qa/evidence/logistics/draft 24
blender -b art/blender/roman_logistics/roman_logistics.blend \
  -P art/blender/roman_logistics/src/render_team.py -- production/qa/evidence/logistics/team /tmp/logistics-raw/ox.glb 24

# 4. GLB por peça (para uma pasta temporária)
blender -b art/blender/roman_logistics/roman_logistics.blend \
  -P art/blender/roman_logistics/src/export_logistics.py -- /tmp/logistics-raw
blender -b art/blender/roman_logistics/draft_team.blend \
  -P art/blender/roman_logistics/src/export_draft.py -- /tmp/logistics-raw

# 5. compressão de texturas, medição e manifesto
node tools/logistics-assets.mjs /tmp/logistics-raw

# 6. verificação dos GLB já commitados (orçamentos, pivots, materiais, texturas, extensões, esqueleto, coluna)
node tools/logistics-assets.mjs --check

# 7. (opcional) remedir só os factos do manifesto a partir dos GLB commitados, sem voltar ao Blender
node tools/logistics-assets.mjs --manifest

# 8. importação no Godot 4 (headless), com cópia dos GLB para o projeto de teste
mkdir -p tools/godot-glb-check/models && cp assets/roman-logistics/models/*.glb tools/godot-glb-check/models/
godot --headless --path tools/godot-glb-check --import        # com um binário Godot 4.7.x no PATH
godot --headless --path tools/godot-glb-check --script check.gd   # relatório em tools/godot-glb-check/report.json
```

O passo 6 falha se uma peça passar o orçamento, se um pivot sair do sítio, se aparecer um segundo material ou uma
extensão, se as contagens divergirem do manifesto, ou se o boi perder o esqueleto ou as ações `Idle`/`Walk`.

## Página de pré-visualização

`roman-logistics.html` na raiz, isolada do jogo (importa só `vendor/three`). Precisa de ser servida por HTTP:

```bash
python3 -m http.server 3000
# http://localhost:3000/roman-logistics.html
```

Tem vistas **Distant / Medium / Close**, seletor de peça (incluindo a **junta completa**: carro + jugo + dois bois e a
**cena de apresentação** da coluna), alternância LOD0/LOD1, wireframe, órbita com o rato, estados de carga (carregado /
parcial / vazio / abandonado), botão **Walk the team** com velocidade ajustável e contador de metros, e um painel com
triângulos, dimensões, material, textura, esqueleto e animações vindos do manifesto. Na cena de apresentação o painel
mostra ainda a caixa montada medida nos GLB e a diferença para o manifesto (hoje 0 mm).

## Cena de apresentação (convoy)

O primeiro item da lista de peças, **Presentation scene**, monta a coluna completa: três carros carregados, dois bois
por carro (seis no total) e uma escolta de oito legionários Sentinel atrás do último carro, em cima do campo O Vau.

- O chão, a estrada, o ribeiro, os bosques e as rochas vêm de `src/tactical/proto/field.js` e da função `heightAt` de
  `src/tactical/proto/view.js`, importados **só para leitura**: o protótipo tático não é alterado e o jogo não importa
  esta página. `src/roman-logistics/convoy.js` redesenha o campo com a mesma receita (mesmas cores, mesma vegetação).
- As equipas andam com os clips `Idle`/`Walk` do `ox.glb` e as rodas rodam `distância / 0.462` rad; a coluna segue o
  eixo da estrada por comprimento de arco, e cada carro assenta na altura do terreno.
- Vistas táticas: **Distant** 110 m / 54° / fov 38° (a câmara do O Vau), **Medium** 45 m / 36°, **Close** 15 m / 17°
  (enquadra o carro da retaguarda e a escolta, para leitura da escala).
- Estados de carga da coluna: **Loaded** (três cheios), **Partially loaded** (cheio / parcial / vazio), **Empty** e
  **Abandoned** (cheio / parcial / abandonado). O carro abandonado inclina-se 0,30 rad sobre o timão, perde o jugo e a
  junta, e a coluna pára. Só se escondem nós `cargo_*`: não há modelos duplicados.
- Os legionários usam a arte de personagem do próprio jogo (corpo Quaternius CC0, clips UAL, textura `body_roman_mail`)
  montada por `src/roman-logistics/legionary.js` com o `makeRig` do jogo, mais o kit republicano médio (Montefortino,
  scutum, gladius embainhado, pugio, ocrea, túnica).

### Dimensões montadas (medidas e publicadas no manifesto)

| LOD | Unidade: carro + timão + jugo + 2 bois | Coluna de 3 carros | Triângulos das equipas |
| --- | --- | --- | --- |
| LOD0 | 1.870 × 1.497 × 4.961 m | 1.870 × 1.497 × 22.961 m | 17 760 |
| LOD1 | 1.870 × 1.508 × 4.585 m | 1.870 × 1.508 × 22.585 m | 9 162 |

A unidade inclui o timão até à ponta (`z = 2.975`), o jugo no anel de engate e os dois bois com o focinho em
`z = 3.575`; a largura é a do jugo (1.870 m). A coluna é três unidades alinhadas com 9,0 m entre pivôs no chão; a
escolta segue 3,2 m atrás do último carro, em duas filas de quatro com 1,15 m entre homens.

### Transforms de engate (para o Codex)

Publicados em `assets/roman-logistics/manifest.json`; a página e qualquer motor que leia o manifesto usam os mesmos
números, com o carro na origem e virado para **+Z** (glTF):

| Chave | Valor | Significado |
| --- | --- | --- |
| `hitch.cart.drawbarTip` | `[0, 0.897, 2.975]` | ponta do timão, ponto de engate |
| `hitch.yoke.position` / `.rotation` | `[0, 0.897, 2.975]` / `[0, 0, 0]` | anel do jugo sobre a ponta do timão |
| `hitch.ox.left` / `.right` | `[-0.52, 0, 2.325]` / `[0.52, 0, 2.325]` | pivô no chão de cada boi (`facing: "+Z"`) |
| `hitch.cart.wheelRadius` / `wheelAxle` | `0.462` / `"X"` | rotação da roda = distância / raio, eixo local X |
| `convoy.spacing` | `9.0` | distância entre pivôs de carros na coluna |
| `convoy.escort` | `{count 8, files 2, ranks 4, gapBehindCart 3.2, fileGap 1.15, rankGap 1.15, firstRankBack 1.2}` | colocação da escolta |

`convoy.unit.LOD0/LOD1` repete a caixa montada (`bounds` e `size`) e `convoy.triangles` o total das três equipas; o
`node tools/logistics-assets.mjs --check` compara estes números com os GLB commitados.

## Validação (2026-11-30)

Verificado na página de pré-visualização servida por HTTP, em navegador com WebGL, a 1440×900:

- as oito peças carregam; a alternância LOD0/LOD1 muda triângulos e pixels em todas, o wireframe muda os pixels;
- órbita e as três vistas respondem; nenhum erro de consola ou de rede em nenhum passo;
- a junta monta-se pelo `hitch` do manifesto (3 110 triângulos no LOD1, 6 166 no LOD0) e os quatro estados de carga
  escondem só os nós `cargo_*`;
- **Walk** corre nos dois bois e as rodas rodam `distância / 0.462` rad;
- capturas: `production/qa/evidence/logistics/team/` (junta em três distâncias táticas, escala com o soldado,
  proporções O Vau, estados de carga e a página) e `production/qa/evidence/logistics/draft/` (boi).
- a cena de apresentação monta três carros, seis bois e oito legionários sobre o campo O Vau, com as equipas a andar e
  as rodas a rodar; a caixa montada medida nos GLB dá 1.870 × 1.497 × 4.961 m e coincide com o manifesto (Δ 0 mm);
  capturas em `production/qa/evidence/logistics/convoy/` (três distâncias táticas, escolta, LOD1 e os quatro estados).

### Godot 4

Importação verificada com Godot 4.7.2 headless (`tools/godot-glb-check/`, relatório em
`production/qa/evidence/logistics/godot/report.json`): os oito GLB importam como `PackedScene`; o carro mantém os nós
`wheel_L_L0`/`wheel_R_L0` e `cargo_*` (por LOD), o boi traz `Skeleton3D` com 20 ossos e as animações `Idle` e `Walk`, e
cada peça carrega um único material `M_logistica_atlas` com atlas de cor e normal (1024² no carro e no boi, 512² nos
restantes). As contagens de triângulos lidas pelo Godot batem com o manifesto (carro 3 560, jugo 592, boi 2 411,
roda 680, saco 188, ânfora 310, caixa 96, corda 176 — ambos os LOD).

Ainda não testado: aparência renderizada dentro do Godot (a sessão é headless, sem GPU), desempenho em jogo com
dezenas de juntas e a integração no simulador.

## Licença

Tudo **original, CC0**, feito para este projeto: geometria, atlas de cor e normal map gerados por
`art/blender/roman_logistics/src/logistics_build.py` e `draft_build.py`. Nenhum modelo, scan ou textura de terceiros
entra neste pack. Registo em `art/LICENSES.md` e `assets/CREDITS.md`.

## Fora do âmbito deste pack

- Mulas, carro coberto e carroça de duas mulas.
- Correm do sistema de junta: arreios de peito, comportamento dos animais, resposta ao terreno.
- Integração no simulador: colocação, colisão, LOD por distância e animação em jogo ficam para quando a arte for
  aprovada.
