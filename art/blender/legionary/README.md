# Legionário romano republicano, c. 147 a.C. — modelo estilizado

Personagem low-poly/semi-estilizado para o Sentinel, com direção artística intencionalmente
simples: silhueta forte, equipamento reconhecível e materiais distintos, ao nível de
simplicidade de *Mount & Blade: Warband*. **Estado: aguarda aprovação visual.**
Sem rig, sem LOD e sem integração no Godot.

A tentativa anterior, realista e assente na base anatómica CC0, está no commit `6df9399`
e foi rejeitada. O modelo atual não a reutiliza: é gerado de raiz por `src/stylized.py`.

## Ficheiros

| Caminho | Conteúdo |
| --- | --- |
| `models/legionary_stylized.blend` | Personagem completo, com as texturas de malha empacotadas. |
| `textures/chainmail_colour.png` | Mapa de cor da cota de malha (tile 512 px, sem emenda). |
| `textures/chainmail_normal.png` | Normal map correspondente. |
| `evidence/renders/01_full_no_shield.png` | Corpo inteiro sem escudo. |
| `evidence/renders/02_threeq_equipped.png` | Três quartos com equipamento. |
| `evidence/renders/03_thirdperson_game.png` | Câmara de gameplay, atrás do personagem (45 mm, 3,6 m). |
| `src/stylized.py` | Gerador completo do personagem e das três vistas. |
| `src/lib/chainmail.py` | Gera os tiles de malha (cor + normal) com numpy. |

Os `.blend` vão em Git LFS. O ficheiro entregue é autocontido: as duas imagens de malha ficam
empacotadas e `tools/verify_blend.py` devolve `NO_EXTERNAL_FILES`.

## Como é construído

Tudo é geometria paramétrica simples, com sombreamento suave:

- **Corpo**: tubos elípticos (`loft`) para tronco, pescoço e membros, cápsulas afuniladas nas
  articulações e esferas nos ombros e joelhos, para não haver descontinuidades. Cabeça esférica
  com olhos simples; sem anatomia realista.
- **Túnica**: tubo de linho que fica sempre ≥10 mm dentro da cota, para as camadas nunca se
  atravessarem; só a bainha, abaixo da malha, abre.
- **Lorica hamata**: tubo com UV cilíndrico e um material que usa o mapa de cor e o normal map
  da malha (escala 18×11), em vez de milhares de anéis. Ombros arredondados e gola justa.
- **Escudo**: oval republicano (0,60 × 1,08 m) curvado, com face pintada, aro de bronze, placa
  de madeira atrás, umbo de ferro e anel pintado. A pega é colocada a partir dos vértices do
  braço: o script imprime `SHIELD_CLEARANCE` (≥14 mm) para garantir que a mão não atravessa o
  tabuleiro.
- **Elmo**: Montefortino assente na testa (aro a 1,62 m), com guarda-nuca, peças de face e
  crista sagital simples.
- **Caligae**: sola fina e três tiras baixas assentes no peito do pé.
- **Cinto**: banda de couro única com fivela de bronze.

## Reprodução

Precisa de **Blender 4.2.9 LTS** e de Pillow (só para a folha de contactos, se a quiser).

```sh
export BLENDER=$HOME/tools/blender-4.2.9-linux-x64/blender
./build.sh stylized          # gera modelos, texturas, as três vistas e o .blend
```

`build.sh` respeita `LEGIONARY_OUT` (por omissão `./build`) e `LIBS` (bibliotecas X11 extraídas
sem root por `tools/fetch_libs.py`). As duas imagens de malha são regeneradas por
`src/lib/chainmail.py` apenas se ainda não existirem em `textures/`.

O pipeline realista anterior (`src/stage_*.py`, `src/lib/tailor.py`, `src/lib/body.py`) fica no
repositório como registo; não é usado por este modelo e continua a exigir o bundle CC0
[Human Base Meshes v1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/human-base-meshes-bundle-v1.4.1.zip)
(CC0 1.0) para correr.

## Licenças

- Geometria, materiais, texturas e scripts: originais deste repositório, licença do projeto.
- Blender 4.2.9 LTS: GPL, apenas ferramenta de construção; não é redistribuído.
- O bundle CC0 da Blender Studio só é necessário para o pipeline realista antigo; não é
  redistribuído aqui.
