# Legionário romano republicano, c. 147 a.C.

Personagem de jogo em *contained realism* (linha A, via 1 — autónoma nesta VM), construído
de raiz a partir da base anatómica CC0 da Blender Studio. **Estado: aguarda aprovação visual.**
Não há rig, LOD, exportação ou integração no Godot nesta fase.

## Entregáveis

| Ficheiro | Conteúdo |
| --- | --- |
| `models/legionary_147bc.blend` | Personagem final: corpo, túnica, lorica hamata, elmo Montefortino, scutum, gládio, caligae, cingulum e pteruges. 96 objetos, 13 materiais. |
| `models/01_body.blend` | Checkpoint 1 — anatomia, pele e olhos. |
| `models/02_garments.blend` | Checkpoint 2 — túnica e cota de malha simuladas. |
| `models/03_gear.blend` | Checkpoint 3 — equipamento completo. |
| `evidence/comparison.png` | Frente, perfil, costas, três quartos e corpo inteiro sem escudo. |
| `evidence/renders/` | Os nove renders de aprovação, ver tabela abaixo. |

Todos os `.blend` vão em **Git LFS** (regra `art/blender/**/*.blend`). O `legionary_147bc.blend`
está empacotado e verificado sem dependências externas (`tools/verify_blend.py` →
`NO_EXTERNAL_FILES`).

## Renders de aprovação

760 × 1080 px, Cycles, 16 amostras com denoise, exposição −0,35.

| # | Ficheiro | Câmara | Luz | Escudo |
| --- | --- | --- | --- | --- |
| 01 | `01_front_neutral.png` | frente, 75 mm, (0; −4,8; 1,02) | neutra | visível |
| 02 | `02_profile_neutral.png` | perfil, 75 mm, (4,8; 0; 1,02) | neutra | visível |
| 03 | `03_back_neutral.png` | costas, 75 mm, (0; 4,8; 1,02) | neutra | visível |
| 04 | `04_threeq_neutral.png` | três quartos, 75 mm, (−3,4; −3,6; 1,18) | neutra | visível |
| 05 | `05_close_equipment_neutral.png` | aproximação, 85 mm, (−0,80; −1,70; 1,16) | neutra | visível |
| 06 | `06_full_no_shield_neutral.png` | frente, 75 mm | neutra | oculto |
| 07 | `07_front_tribola.png` | frente, 75 mm | Tribola | visível |
| 08 | `08_threeq_tribola.png` | três quartos, 75 mm | Tribola | visível |
| 09 | `09_thirdperson_neutral.png` | terceira pessoa, 58 mm, (0; −6,8; 1,55) | neutra | visível |

Alvo de enquadramento em (0; 0; 0,94), salvo a vista de terceira pessoa (0; 0; 0,90).
O fundo é um ciclorama (cilindro aberto de 16 m) sobre o chão, por isso todas as câmaras
veem o mesmo cinza neutro.

A luz neutra é um três pontos (key 300 W a 50°/38°, fill 130 W, rim 260 W, mundo 0,28); a luz
Tribola é um sol ténue de fim de tarde (360 W a 42°/58°), céu frio de 95 W e bounce de 120 W,
mundo 0,36/0,34/0,31. Cada render limpa as luzes anteriores, pelo que as energias não acumulam.

## Reprodução

Pré-requisitos: **Blender 4.2.9 LTS** (o `.blend` não abre em versões anteriores) e o
[Human Base Meshes Bundle v1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/human-base-meshes-bundle-v1.4.1.zip)
da Blender Studio (`human_base_meshes_bundle.blend`, 48 MB,
sha256 `3c121505651140ceb4d69fd1d8923f77…`).

```sh
export BLENDER=$HOME/tools/blender-4.2.9-linux-x64/blender
export LEGIONARY_BUNDLE=$HOME/data/base/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend
./build.sh            # etapas 1-3 e os nove renders
./build.sh stages     # só os checkpoints e o .blend final
./build.sh renders    # só os renders (três lotes, ~3 min cada)
```

`build.sh` respeita `LEGIONARY_OUT` (por omissão `./build`) e `LIBS` (bibliotecas X11 extraídas
sem root por `tools/fetch_libs.py`, necessário quando o sistema não tem `libX11`, `libGL`, etc.).
O `montage.py` gera a folha de comparação e precisa de Pillow.

As etapas são independentes e cada uma abre o checkpoint anterior:

1. `src/stage_body.py` — corpo CC0, centragem, pose natural, pele, olhos, luz e câmara.
2. `src/stage_garments.py` — túnica e cota de malha cortadas sobre um clone sem braços (para a
   colisão não ser deformada pelos braços) e simuladas com pinos.
3. `src/stage_gear.py` — elmo, scutum, gládio, caligae, cingulum, pteruges e mangas de malha.
4. `src/stage_render.py` — as nove vistas; aceita índices (`-- 0 1 2`) para lotes.

`src/lib/` contém a geometria (`body.py`, `gear.py`, `tailor.py`), os materiais procedurais
(`mats.py`), a iluminação (`render.py`) e a I/O (`io.py`).

## Fontes e licenças

- **Anatomia**: Blender Studio, *Human Base Meshes* v1.4.1, mesh `GEO-body_male_realistic`.
  Licença **CC0 1.0** (domínio público); redistribuível, sem atribuição obrigatória. A base não é
  redistribuída neste repositório — é descarregada do endereço acima.
- **Geometria, materiais, iluminação e scripts**: originais deste repositório, criados nesta
  tarefa; seguem a licença do projeto Sentinel.
- **Materiais**: todos procedurais (Principled BSDF + nós). Não há mapas de textura, imagens
  externas nem ficheiros de biblioteca ligados; por isso não há texturas para preservar além dos
  próprios `.blend`, e por isso a entrega é reproduzível só com o repositório e o bundle CC0.
- **Blender**: 4.2.9 LTS, GPL — apenas ferramenta de construção, não é redistribuído.

## Correções desta revisão

- **Material da cota de malha.** `lib/mats.py::_new()` reutiliza o datablock em vez de o remover,
  que era o que desatribuía `MailIron` da `Lorica_Hamata` quando a etapa 3 recriava o nome.
  A cota mantém o material em todas as etapas e a malha lê-se escura.
- **Mão e scutum.** O escudo é agora posicionado a partir dos vértices medidos do braço: o punho
  assenta na palma e o tabuleiro fica pelo menos 12 mm atrás da mão e do antebraço. O script
  imprime `SHIELD_CLEARANCE` para provar a folga em cada construção.
- **Caligae.** Sola centrada no pé (x ±0,211) e três tiras assentes na superfície superior do pé,
  a alturas medidas, em vez de arcos a flutuar à frente dos dedos.
- **Fundo.** Ciclorama aberto de 16 m em vez de uma parede única, pelo que perfil e costas têm o
  mesmo fundo neutro da frente.

## Limitações restantes

- Sem rig, sem UVs, sem LOD e sem animação. As peças de equipamento continuam separadas, prontas
  para *skinning* com o esqueleto do Tribola.
- Materiais procedurais: a malha lê como metal escuro a distância de jogo, mas não tem anéis
  modelados nem mapa de normais.
- As penas do elmo são planos finos e quase desaparecem em perfil.
