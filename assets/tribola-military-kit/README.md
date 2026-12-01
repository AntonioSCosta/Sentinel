# Kit militar modular de Tribola — primeira geração

Sete peças independentes para o Tribola, em GLB, com origem e orientação
consistentes, manifesto de sockets e fontes reproduzíveis. A geometria e as
texturas PBR são geradas por código (Python/trimesh/Pillow), sem Blender.

Esta é a **primeira geração funcional**. As proteções opcionais (grevas,
braçais, cota de malha, etc.) não fazem parte desta entrega, por decisão de
âmbito.

## Conteúdo

| Peça | Ficheiro | Triângulos | AABB (m) | LOD |
|---|---|---:|---|---|
| Falcata lusitana | `models/falcata.glb` | 1176 | 0,110 × 0,194 × 0,745 | único |
| Gladius romano | `models/gladius.glb` | 728 | 0,110 × 0,054 × 0,830 | único |
| Pilum romano | `models/pilum.glb` | 358 | 0,037 × 0,043 × 1,675 | único |
| Lança lusitana | `models/spear.glb` | 732 | 0,037 × 0,060 × 2,300 | único |
| Caetra lusitana | `models/caetra.glb` | 1112 | 0,565 × 0,565 × 0,151 | LOD0 |
| Scutum oval republicano | `models/scutum.glb` | 1184 | 0,706 × 1,176 × 0,168 | LOD0 |
| Montefortino | `models/montefortino.glb` | 584 | 0,296 × 0,251 × 0,354 | LOD0 |

LOD1 disponível apenas para as peças grandes:

| Peça | LOD1 | Triângulos | Silhueta |
|---|---|---:|---|
| Caetra | `models/caetra_lod1.glb` | 544 | mesmo AABB |
| Scutum | `models/scutum_lod1.glb` | 616 | mesmo AABB |
| Montefortino | `models/montefortino_lod1.glb` | 432 | mesmo AABB |

Orçamento por guerreiro em LOD0 (sem contar corpo, cabelo e vestuário de demo):

- Lusitano: falcata + lança + caetra = **3020 triângulos**.
- Romano: gladius + pilum + scutum + montefortino = **2854 triângulos**.

As armas pequenas ficam num único LOD. Não há benefício significativo em
LODs adicionais para peças que ocupam poucos píxeis e cujo custo já é baixo.

## Eixos e origens

- Unidades: **metros**.
- Eixos: **Y para cima, +Z para a frente**.
- Armas: origem no **punho**, lâmina/haste ao longo de **+Z local**.
- Escudos: origem no **centro do punho**, tábua no plano **XY**, face para
  **+Z local**.
- Elmo: origem no **centro do osso Head**; a base do elmo sobe **+Y local**.
- O montefortino já inclui a escala 0,84 na geometria (não é um nó de escala).

## Sockets

O manifesto completo, com todos os campos, está em
[`kit_manifest.json`](kit_manifest.json). Resumo:

| Peça | Osso | Posição local | Observação |
|---|---|---|---|
| Falcata | `hand_r` | `(0, 0, 0)` | identidade; +Z ao longo da lâmina |
| Gladius | `hand_r` | `(0, 0, 0)` | identidade; +Z ao longo da lâmina |
| Pilum | `hand_r` | `(0, 0, 0)` | identidade; +Z ao longo da haste |
| Lança | `hand_r` | `(0, 0, 0)` | identidade; +Z ao longo da haste |
| Caetra | `hand_l` | calibração | offset de modelo `(-0,08, -0,16, 0,08)` na pose `Idle_Shield` |
| Scutum | `hand_l` | calibração | offset de modelo `(-0,30, -0,16, 0,13)` na pose `Idle_Shield` |
| Montefortino | `Head` | `(0, 0,02, 0)` | base do elmo em +Y |

Os escudos não usam uma posição local fixa e universal: a posição é calculada
a partir da **base global do `hand_l` na pose `Idle_Shield`, frame 1**. O
manifesto guarda o offset em espaço do modelo e o método
(`inverse(hand_l global basis at calibration)`). Ver
[`INTEGRATION.md`](INTEGRATION.md) para o código.

## Reproduzir

Requisitos: Python 3.10+, `numpy`, `trimesh`, `Pillow`, `shapely`.

```bash
python3 -m venv /tmp/tribola-kit-venv
/tmp/tribola-kit-venv/bin/pip install -r tools/tribola-kit/requirements.txt
/tmp/tribola-kit-venv/bin/python tools/tribola-kit/build_kit.py
```

O script escreve nos caminhos seguintes, sempre a partir da raiz do
repositório:

- `assets/tribola-military-kit/models/*.glb`
- `assets/tribola-military-kit/textures/*.png`
- `assets/tribola-military-kit/kit_manifest.json`

As texturas são geradas de forma determinística e embutidas nos GLB. Não há
downloads de rede no build. Ver [`tools/tribola-kit/README.md`](../../tools/tribola-kit/README.md).

## Validação

A validação tem duas partes separadas, que não devem ser confundidas:

1. **Estrutural** — self-test da demo isolada em Godot. Verifica presença das
   sete peças, contagem de triângulos contra o manifesto, silhueta LOD1,
   existência dos três clips, distância punho-arma, distância elmo-cabeça,
   orientação da face do escudo e uma única arma visível por mão.
   Resultado atual: `SELFTEST PASS failures=0 checks=116`.
2. **Visual** — inspeção das capturas renderizadas em
   [`experiments/tribola-military-kit/renders`](../../experiments/tribola-military-kit/renders):
   idle próximo, walk com lança/pilum, ataque, idle tático e lança/pilum
   tático. As observações e limitações estão no
   [README da demo](../../experiments/tribola-military-kit/README.md#validação).

O self-test prova seguimento e alinhamento numérico; **não** é aprovação
visual nem validação histórica. A inspeção visual foi feita sobre as capturas,
não sobre uma sessão interativa.

## Limitações conhecidas

- É um kit **estilizado**, construído sobre uma base Quaternius; não é uma
  reconstrução arqueológica exacta.
- O montefortino é uma simplificação (cúpula, aro e botão), sem placas de
  bochecha, para manter a silhueta legível no estilo do jogo.
- A falcata tem uma curva de lâmina estilizada; não reproduce todos os
  detalhes de uma peça arqueológica.
- As armaduras opcionais não estão incluídas.
- O demo usa LOD0; os LOD1 existem como ficheiros, mas não há troca em runtime.
- A túnica, a saia e o cinto são **vestuário da demo**, não fazem parte do kit.
- O cabelo longo e a barba do lusitano vêm dos assets Quaternius; a faixa
  clara na testa é da textura do corpo, não é um artefacto do cabelo.
- O render foi feito com Godot 4.7.2, Xvfb e llvmpipe (OpenGL), a 1280×800.

## Créditos

Geometria, texturas procedurais e manifesto: trabalho original deste
repositório. Base do corpo, cabelo e animações: Quaternius, CC0. Ver
[`assets/CREDITS.md`](../CREDITS.md).
