# `tribola-kit` — gerador do kit militar

Fonte reproduzível das sete peças e dos três LOD1. Não usa Blender, não faz
downloads e não depende do motor do Tribola.

## Ficheiros

- `kitlib.py` — geometria partilhada (perfis, lathe, tábuas curvas, UVs),
  texturas PBR determinísticas e exportação GLB.
- `build_kit.py` — as sete peças, sockets, LOD1, contagens e manifesto.
- `requirements.txt` — versões usadas no build.

## Requisitos

Python 3.10+ e as versões de `requirements.txt`:

```text
numpy==2.5.5
trimesh==5.2.2
Pillow==13.0.0
shapely==2.2.0
```

Instalação isolada:

```bash
python3 -m venv /tmp/tribola-kit-venv
/tmp/tribola-kit-venv/bin/pip install -r tools/tribola-kit/requirements.txt
```

## Build

A partir da raiz do repositório:

```bash
/tmp/tribola-kit-venv/bin/python tools/tribola-kit/build_kit.py
```

Saída:

```text
assets/tribola-military-kit/models/falcata.glb
assets/tribola-military-kit/models/gladius.glb
assets/tribola-military-kit/models/pilum.glb
assets/tribola-military-kit/models/spear.glb
assets/tribola-military-kit/models/caetra.glb
assets/tribola-military-kit/models/caetra_lod1.glb
assets/tribola-military-kit/models/scutum.glb
assets/tribola-military-kit/models/scutum_lod1.glb
assets/tribola-military-kit/models/montefortino.glb
assets/tribola-military-kit/models/montefortino_lod1.glb
assets/tribola-military-kit/textures/*.png
assets/tribola-military-kit/kit_manifest.json
```

O script imprime o AABB e a contagem de triângulos de cada peça no fim. O
manifesto é a fonte de verdade para o demo e para a documentação de
integração; se mudares uma peça, copia o manifesto e os GLB para
`experiments/tribola-military-kit/`.

## Convenções

- Metros; Y up; +Z frente.
- Armas: origem no punho, geometria em +Z.
- Escudos: origem no centro do punho, tábua em XY, face +Z.
- Elmo: origem no centro da cabeça; a base sobe em +Y.
- `SOCKETS` em `build_kit.py` define os sockets do manifesto. As armas usam
  `hand_r` com transform identidade; os escudos usam `hand_l` com
  `calibration.world_offset_m` e base inversa; o elmo usa `Head` com
  `(0, 0,02, 0)`.

## Texturas

`kitlib.build_materials()` gera mapas de cor e normal para bronze, ferro,
madeira, couro, pluma e faces de escudo. As texturas são determinísticas e
embutidas no GLB. As PNG em `textures/` são a fonte externa para inspecção.

## Adicionar uma peça

1. Cria uma função `build_<peça>(lod=0)` em `build_kit.py`, devolvendo um
   dicionário de partes com `add(parts, nome, mesh, material, uv=...)`.
2. Adiciona a peça a `PIECES` e ao bloco `pieces` do manifesto.
3. Se for uma peça grande com LOD1, adiciona `build_<peça>(1)` ao bloco
   `lod1` e mantém o mesmo AABB e o mesmo socket.
4. Corre o build; verifica o AABB e os triângulos impressos.
5. Copia os GLB e o manifesto para o demo e corre `-- --selftest`.

As armas pequenas devem ficar num único LOD; só cria LOD1 quando houver um
ganho mensurável e sem popping de silhueta.

## Limitações do gerador

- As texturas são procedurais e estilizadas; não são digitalizações.
- O build depende das versões fixadas de trimesh/shapely; versões diferentes
  podem alterar a triangulação e as contagens.
- O elmo é uma simplificação deliberada; não é um modelo arqueológico.
