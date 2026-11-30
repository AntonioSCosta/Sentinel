# Ambiente lusitano — protótipo de direção de arte

Seis peças de vegetação e granito para o ambiente tático de Sentinel, mais uma cena de apresentação de 60 × 60 m.
Tudo é original, gerado em Blender 5.3 com texturas sintetizadas em numpy; não há scans nem texturas de terceiros.

O ramo é `art/lusitanian-environment`. Não altera mapas, simulação, jogabilidade nem o pacote logístico romano.

## Peças

| Peça | Ficheiro | LOD0 / LOD1 (tri) | Pegada (m) | Altura (m) | Materiais |
|---|---|---|---|---|---|
| Sobreiro (*Quercus suber*) | `cork_oak.glb` | 1 503 / 404 | 8,12 × 8,38 | 10,23 | `M_env_bark_cork`, `M_env_leaves` |
| Carvalho-cerquinho (*Quercus faginea*) | `iberian_oak.glb` | 828 / 336 | 7,57 × 5,86 | 5,72 | `M_env_bark_oak`, `M_env_leaves` |
| Urze (*Erica / Calluna*) | `heather.glb` | 540 / 160 | 1,77 × 1,42 | 1,21 | `M_env_understory` |
| Feto-água (*Pteridium aquilinum*) | `fern.glb` | 240 / 96 | 1,16 × 1,24 | 0,76 | `M_env_understory` |
| Bloco de granito | `granite_boulder.glb` | 1 280 / 320 | 1,43 × 1,81 | 1,73 | `M_env_granite` |
| Afloramento de granito | `granite_outcrop.glb` | 2 240 / 560 | 4,40 × 2,96 | 2,56 | `M_env_granite` |

Total: 6 631 triângulos em LOD0, 1 876 em LOD1, 2,31 MiB de GLB, 5 materiais e 10 texturas partilhadas.

As medidas são do manifesto (`assets/lusitanian-environment/manifest.json`), não estimativas.

## Como reconstruir

```bash
export LD_LIBRARY_PATH=$HOME/opt/blender-libs/usr/lib/x86_64-linux-gnu
BLENDER=$HOME/opt/blender-5.3.0-linux-x64/blender

# 1. malhas + texturas + .blend com o banco de ensaio
$BLENDER -b --factory-startup -P src/environment_build.py -- \
  lusitanian_environment.blend texturas

# 2. GLB por peça, com as duas LODs no mesmo ficheiro
$BLENDER -b lusitanian_environment.blend -P src/export_environment.py -- /tmp/env-raw

# 3. pós-processamento, medição e manifesto
node ../../../tools/lusitanian-assets.mjs /tmp/env-raw
node ../../../tools/lusitanian-assets.mjs --check

# 4. textura de chão da cena de apresentação (cor + normal, repetível)
$BLENDER -b --factory-startup -P src/ground_texture.py -- texturas

# 5. renders de evidência (Cycles, CPU; ~35 s por imagem a 24 amostras)
$BLENDER -b lusitanian_environment.blend -P src/render_environment.py -- /tmp/env-render 24
```

O passo 3 escreve `assets/lusitanian-environment/models/*.glb` e o manifesto. `--check` volta a medir e falha se
alguma peça sair do orçamento de triângulos, tiver pivô fora do chão ou perder materiais.

## Convenções

- **Metros reais.** Todas as peças são modeladas à escala 1:1 a partir de referências ibéricas: sobreiro 10 m,
  cerquinho 5,7 m, urze 1,2 m, feto 0,76 m, bloco 1,7 m, afloramento 2,6 m.
- **Pivô no chão**, no centro da pegada (y = 0). As peças assentam sem correção de altura.
- **+Z para a frente** no Blender (= +Z glTF, +Y para cima). Só a orientação de colocação usa o yaw.
- **LOD0 e LOD1 no mesmo GLB**, como nós `env_<id>_LOD0` e `env_<id>_LOD1`. O importador escolhe; não há ficheiros
  separados por nível.
- **Sem extensões glTF** (sem meshopt, quantização ou KTX2). Abre em Godot 4.7 e Three.js sem decoders extra.
- **Instancing.** Um ou dois materiais por malha, sem dados por instância: pronto para `MultiMesh` (Godot) ou
  `InstancedMesh` (Three.js).

## Materiais e texturas

Cinco materiais, dez texturas, partilhadas por família:

| Material | Superfícies | Cor | Normal | Alpha |
|---|---|---|---|---|
| `M_env_bark_cork` | tronco e ramos do sobreiro | 512² JPEG | 512² JPEG | opaco |
| `M_env_bark_oak` | tronco e ramos do cerquinho | 512² JPEG | 512² JPEG | opaco |
| `M_env_leaves` | folhagem dos dois carvalhos | 1024×512 PNG | 1024×512 JPEG | MASK 0,4, dupla face |
| `M_env_understory` | urze e feto | 1024×512 PNG | 1024×512 JPEG | MASK 0,4, dupla face |
| `M_env_granite` | blocos e afloramentos | 1024² JPEG | 1024² JPEG | opaco |

As cartas de folhagem e de sub-bosque são geometria dupla (frente e verso), para que qualquer motor ilumine os dois
lados sem depender do `doubleSided` do material. O corte é feito no alpha, não em transparência ordenada.

As texturas são sintetizadas em numpy no próprio gerador (`src/environment_build.py`): casca com fendas e ritidoma,
folhas com nervuras e manchas, urze com agulhas e flores, feto com pínulas, granito com grão, mica e líquenes. O
pós-processamento converte a cor com alpha para PNG (paleta) e as restantes para JPEG de qualidade alta.

## Cena de apresentação

`lusitanian-environment.html` na raiz do repositório (Three.js vendorizado, sem build). Estrada de terra, bosque de
sobreiros, afloramentos de granito, urzal, soldados romanos e lusitanos existentes e uma equipa de tiro romana
(carro, jugo e dois bois) do pacote logístico, tudo lido em modo só-leitura.

- Três vistas táticas equivalentes a O Vau: **Distant** 78 m / 54°, **Medium** 45 m / 36°, **Close** 15 m / 17°, fov 38°.
  O Vau enquadra um vale a 110 m; aqui o diorama tem 60 m, por isso a vista distante foi aproximada para encher o quadro.
- **Comparação O Vau** troca as mesmas colocações pela receita atual (tronco cilíndrico, copa de icosaedro, rocha de
  dodecaedro) e pelo chão liso da paleta antiga.
- Seletor LOD0/LOD1, wireframe, órbita e zoom com o rato.

Ver `docs/lusitanian-environment-art-direction.md` para a validação (contagens, LODs, custo de alpha/sombras, import
Godot, leituras medidas vs. assumidas) e `production/qa/evidence/lusitanian-environment/` para as imagens.

## Limitações conhecidas

- A apresentação nativa em Godot não foi possível nesta VM (sem GPU nem display). O import Godot 4.7 foi verificado
  sem interface; a cena de apresentação é Three.js.
- As copas dos carvalhos são variações da mesma silhueta; a urze lê bem a média distância, mas a carta aparece a
  curta distância.
- Os renders de Blender são do banco de ensaio de cada peça, não da cena de 60 m.

## Licença

Original, CC0, como o resto da arte do projeto. Ver `art/LICENSES.md`.
