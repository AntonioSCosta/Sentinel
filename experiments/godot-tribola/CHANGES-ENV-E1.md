# Tribola Environment E1 — Alterações (Etapa C)

## Resumo
Export executável Windows e 3 correções de shaders aplicadas ao ambiente 3D Godot em `experiments/godot-tribola/`. Nenhuma alteração em `src/` (Three.js), personagens, animações, combate ou comando de tropas.

## Correções de shaders (3)

### 1. ground.gdshader:79 — Detalhe de proximidade do terreno
- **Antes:** `length(VERTEX)` (distância da origem do mundo)
- **Depois:** `distance(VERTEX, CAMERA_MATRIX[3].xyz)` (distância da câmara)
- **Efeito:** o ruido/detalhe de proximidade do solo agora mede distância à câmara, não à origem do mundo, eliminando padrões estáticos quando o jogador se move.

### 2. stream.gdshader:32 — Espessura da água
- **Antes:** `VERTEX.z - vb.z` (diferença em Z, irrelevante para profundidade vertical)
- **Depois:** `VERTEX.y - vb.y` (diferença em Y, profundidade vertical correta)
- **Efeito:** a espessura/transparência da água calcula profundidade no eixo vertical correto.

### 3. foliage_card.gdshader — AO/retroiluminação da folhagem
- Adicionado `varying float vheight`, definido em `vertex()` via `clamp(VERTEX.y / sway_height, 0.0, 1.0)` (espaço objeto)
- `fragment()` usa agora `vheight` para `ao` e `BACKLIGHT` em vez de `VERTEX.y / max(sway_height, 0.01)` (espaço mundo)
- **Efeito:** plantas elevadas recebem AO e retroiluminação corretos, independentemente da posição mundial.

## Configuração de exportação

### export_presets.cfg
- `custom_template/debug` e `custom_template/release` vazios: o Godot usa os modelos 4.7.2 da pasta normal (`%APPDATA%\Godot\export_templates\4.7.2.stable\`)

## Build

- Executável: `builds/` (fora do Git) ou a pasta de entrega no ambiente de trabalho
- Templates: `%APPDATA%\Godot\export_templates\4.7.2.stable\`
- Editor Godot: 4.7.2 stable (console)

## Escopo
Confidado a `experiments/godot-tribola/`. Sem push, sem merge, sem alterações ao motor Three.js principal.
