# Evidência — ambiente lusitano (protótipo)

Ramo `art/lusitanian-environment`. Tudo aqui foi gerado nesta máquina, sem GPU: os renders de Blender são Cycles em
CPU e as imagens da cena são o resultado do renderer Three.js da página de apresentação.

## Imagens

| Ficheiro | O que mostra |
|---|---|
| `assets/contact-sheet.jpg` | As seis peças no banco de ensaio (ordem: sobreiro, cerquinho, afloramento / urze, feto, bloco) |
| `assets/cork_oak.jpg`, `iberian_oak.jpg`, `heather.jpg`, `fern.jpg`, `granite_boulder.jpg`, `granite_outcrop.jpg` | Render de cada LOD0, 900×700, 24 amostras |
| `assets/*-lod1.jpg` | LOD1 de sobreiro, cerquinho e afloramento, no mesmo enquadramento |
| `assets/lineup.jpg` | As seis peças à escala real, lado a lado |
| `scene-distant.jpg` | Vista tática distante (78 m, 54°, fov 38°), LOD0 |
| `scene-medium.jpg` | Vista média (45 m, 36°), LOD0 |
| `scene-close.jpg` | Vista aproximada da equipa de tiro (15 m, 17°), LOD0 |
| `scene-ovau-comparison.jpg` | A mesma vista distante com a receita O Vau (tronco cilíndrico, copa de icosaedro, rocha de dodecaedro) |
| `scene-lod1-distant.jpg` | A mesma vista distante em LOD1 |
| `godot/godot-report.json` | Relatório do import Godot 4.7.2 headless |

As imagens da cena foram exportadas do próprio canvas WebGL a 1600×900 (`canvas.toDataURL`) para não depender da
captura do browser; a vista aproximada foi exportada a 1024×576 por ser a mais pesada em software GL.

## Números medidos

- 6 GLBs, 6 631 triângulos em LOD0, 1 876 em LOD1, 2 417 064 bytes, 5 materiais, 10 texturas.
- Cena: 294 chamadas de desenho, 732 601 triângulos no quadro (415 715 vegetação, 246 939 figuras e equipa).
- Godot 4.7.2: 6/6 importados, 5 `StandardMaterial3D`, folhagem em `alpha_scissor` com `cull_mode = disabled`.

## Não medido

- Tempo de GPU, overdraw e custo real das sombras: o render é software (llvmpipe/SwiftShader), os números não servem.
- Aparência renderizada em Godot: sem GPU/display nesta VM; o import foi verificado, não a imagem.
- Transição de LOD percebida: só a diferença de AABB foi medida.
