# Logística romana — pack 1: carro e carga

Conjunto independente de modelos para a coluna de abastecimento romana do jogo (Guerras Lusitanas, séc. II a.C.).
Este primeiro pack cobre **um carro carregado e as peças modulares que o compõem**. Não está integrado no simulador
tático: não toca no terreno, nas tropas, na flora nem na jogabilidade, e não é importado por nenhum módulo do jogo.

Estado: **aprovação visual pendente**. Animais e variantes de carro só depois de o primeiro modelo ser aprovado.

## O que está aqui

| Peça | GLB | LOD0 / LOD1 (triângulos) | Pivot |
|---|---|---|---|
| Carro de duas rodas carregado | `assets/roman-logistics/models/cart.glb` | 2 480 / 1 080 | centro da base, no chão |
| Roda raiada com aro de ferro (modular) | `.../wheel.glb` | 416 / 264 | centro do cubo |
| Saco de cereal | `.../sack_grain.glb` | 128 / 60 | centro da base, no chão |
| Ânfora Dressel 1A | `.../amphora_dressel1.glb` | 230 / 80 | centro da base, no chão |
| Caixote de tábuas | `.../crate.glb` | 84 / 12 | centro da base, no chão |
| Rolo de corda | `.../rope_coil.glb` | 126 / 50 | centro |

Cada GLB traz os dois LODs no mesmo ficheiro, como nós `log_<id>_LOD0` e `log_<id>_LOD1`. O carro carregado está
**dentro** do orçamento de 1 500–2 500 triângulos pedido (2 480 no LOD0); a soma de todas as peças é 3 464/1 546.

Ficheiros gerados (não editar à mão): `assets/roman-logistics/manifest.json` — medidas, LODs, materiais, texturas e
orçamentos medidos pelo próprio pipeline (`tools/logistics-assets.mjs`).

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

Decisões de encenação:

- **Três ânforas deitadas** atravessadas na caixa, duas em baixo e uma encaixada por cima. A Dressel 1A tem base em
  espigão e não se aguenta de pé durante a marcha; deitada e calçada é como aparece nas reconstruções.
- **Três sacos de cereal** atrás das ânforas, ~50 kg cada (um módio de trigo ≈ 6,5 kg; um saco de mercado leva 7–8).
- **Sem jugo nem animais**: o jugo pertence à junta, que fica para o pack seguinte.
- Carga amarrada apenas com o rolo de corda na caixa; as ligações com corda à carga foram retiradas por serem
  geometria invisível a esta escala.

## Escala e eixos

- Unidades: **metros**, escala 1:1. A caixa fica a 0,80 m do chão, o topo da carga a ~1,48 m.
- glTF: **+Y** para cima, **frente +Z** (o timão aponta para +Z), como nas peças do mapa. Em Blender a frente é −Y; os
  objetos são rodados 180° em Z à saída do gerador para manter a convenção.
- Pivots: centro da base no chão (y = 0), exceto a roda (centro do cubo) e o rolo (centro), para poderem ser
  pendurados ou rodados sem correção.
- Comprimento total com timão: 4,37 m; largura máxima 1,47 m.

## Materiais, texturas e LODs

Um único material, `M_logistica_atlas`, para todas as peças: um atlas de cor de 1024² e um normal map de 1024²
(512² nas peças pequenas), gerados em numpy pelo próprio construtor — sem scans nem texturas de terceiros.

| Tile | Conteúdo | Retângulo UV (x0, y0, w, h) |
|---|---|---|
| wood | madeira de tábua, veios finos | 0,006 / 0,506 / 0,488 / 0,488 |
| clay | barro cozido, engobe claro | 0,506 / 0,506 / 0,488 / 0,488 |
| linen | tecido de linho (sacos) | 0,006 / 0,006 / 0,321 / 0,488 |
| rope | corda de três cordões | 0,339 / 0,006 / 0,321 / 0,488 |
| iron | ferro forjado (aros, cravos) | 0,672 / 0,006 / 0,322 / 0,488 |

Os GLB finais são **GLB simples**, sem extensões: não precisam de meshopt, quantização nem descodificador KTX2 — o
`GLTFLoader` do Three.js carrega-os tal como estão. As texturas vão embutidas em JPEG q90 (`tools/logistics-assets.mjs`).

LOD1 usa a mesma silhueta com menos segmentos (rodas de 10 lados, sacos e ânforas de 6, caixote sem ripas). Serve para
a coluna vista a partir de ~40 m; o LOD0 é o que a página de pré-visualização mostra por omissão.

## Reconstruir

```bash
# 1. geometria, atlas, banco de ensaio e .blend
LD_LIBRARY_PATH=$HOME/opt/blender-libs/usr/lib/x86_64-linux-gnu LIBGL_ALWAYS_SOFTWARE=1 \
  blender -b --factory-startup -P art/blender/roman_logistics/src/logistics_build.py -- \
  art/blender/roman_logistics/roman_logistics.blend art/blender/roman_logistics/texturas

# 2. renders de revisão (3 vistas, 24 amostras)
blender -b art/blender/roman_logistics/roman_logistics.blend \
  -P art/blender/roman_logistics/src/render_logistics.py -- production/qa/evidence/logistics 24

# 3. GLB por peça (para uma pasta temporária)
blender -b art/blender/roman_logistics/roman_logistics.blend \
  -P art/blender/roman_logistics/src/export_logistics.py -- /tmp/logistics-raw

# 4. compressão de texturas, medição e manifesto
node tools/logistics-assets.mjs /tmp/logistics-raw

# 5. verificação dos GLB já commitados (orçamentos, pivots, materiais, texturas, extensões)
node tools/logistics-assets.mjs --check
```

O passo 5 falha se uma peça passar o orçamento, se um pivot sair do chão, se aparecer um segundo material ou uma
extensão, ou se as contagens divergirem do manifesto.

## Página de pré-visualização

`roman-logistics.html` na raiz, isolada do jogo (importa só `vendor/three`). Precisa de ser servida por HTTP:

```bash
python3 -m http.server 3000
# http://localhost:3000/roman-logistics.html
```

Tem vistas **Distant / Medium / Close**, seletor de peça, alternância LOD0/LOD1, wireframe, órbita com o rato e um
painel com triângulos, dimensões, material e textura vindos do manifesto.

## Licença

Tudo **original, CC0**, feito para este projeto: geometria, atlas de cor e normal map gerados por
`art/blender/roman_logistics/src/logistics_build.py`. Nenhum modelo, scan ou textura de terceiros entra neste pack.
Registo em `art/LICENSES.md` e `assets/CREDITS.md`.

## Fora do âmbito deste pack

- Mulas, bois, jugo e almofadas de carga (pack seguinte, após aprovação).
- Variantes de carro (carro de bagagem coberto, carroça de duas mulas).
- Integração no simulador: colocação, colisão, LOD por distância e animação ficam para quando a arte for aprovada.
