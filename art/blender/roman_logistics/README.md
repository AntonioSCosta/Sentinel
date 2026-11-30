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

# 6. verificação dos GLB já commitados (orçamentos, pivots, materiais, texturas, extensões, esqueleto)
node tools/logistics-assets.mjs --check
```

O passo 6 falha se uma peça passar o orçamento, se um pivot sair do sítio, se aparecer um segundo material ou uma
extensão, se as contagens divergirem do manifesto, ou se o boi perder o esqueleto ou as ações `Idle`/`Walk`.

## Página de pré-visualização

`roman-logistics.html` na raiz, isolada do jogo (importa só `vendor/three`). Precisa de ser servida por HTTP:

```bash
python3 -m http.server 3000
# http://localhost:3000/roman-logistics.html
```

Tem vistas **Distant / Medium / Close**, seletor de peça (incluindo a **junta completa**: carro + jugo + dois bois),
alternância LOD0/LOD1, wireframe, órbita com o rato, estados de carga (carregado / parcial / vazio / abandonado),
botão **Walk the team** com velocidade ajustável e contador de metros, e um painel com triângulos, dimensões, material,
textura, esqueleto e animações vindos do manifesto.

## Validação (2026-11-30)

Verificado na página de pré-visualização servida por HTTP, em navegador com WebGL, a 1440×900:

- as oito peças carregam; a alternância LOD0/LOD1 muda triângulos e pixels em todas, o wireframe muda os pixels;
- órbita e as três vistas respondem; nenhum erro de consola ou de rede em nenhum passo;
- a junta monta-se pelo `hitch` do manifesto (3 110 triângulos no LOD1, 6 166 no LOD0) e os quatro estados de carga
  escondem só os nós `cargo_*`;
- **Walk** corre nos dois bois e as rodas rodam `distância / 0.462` rad;
- capturas: `production/qa/evidence/logistics/team/` (junta em três distâncias táticas, escala com o soldado,
  proporções O Vau, estados de carga e a página) e `production/qa/evidence/logistics/draft/` (boi).

Não testado: importação no Godot (só glTF 2.0 simples, sem extensões, mas o importador não foi corrido nesta sessão);
desempenho em jogo com dezenas de juntas.

## Licença

Tudo **original, CC0**, feito para este projeto: geometria, atlas de cor e normal map gerados por
`art/blender/roman_logistics/src/logistics_build.py` e `draft_build.py`. Nenhum modelo, scan ou textura de terceiros
entra neste pack. Registo em `art/LICENSES.md` e `assets/CREDITS.md`.

## Fora do âmbito deste pack

- Mulas, carro coberto e carroça de duas mulas.
- Correm do sistema de junta: arreios de peito, comportamento dos animais, resposta ao terreno.
- Integração no simulador: colocação, colisão, LOD por distância e animação em jogo ficam para quando a arte for
  aprovada.
