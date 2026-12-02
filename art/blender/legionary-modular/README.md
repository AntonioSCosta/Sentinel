# Sentinela — Pipeline modular de personagens (M0)

Prova de conceito de personagens modulares para a República Romana, c. 147 a.C., sobre uma base
externa rigged. **Estado: aguarda aprovação da direção artística.** Nada aqui está integrado no
jogo, no combate ou na campanha; o legionário estilizado anterior (`art/blender/legionary`, commit
`7204646`) fica intacto.

## 1. Base escolhida e justificação

**Quaternius — Universal Base Characters + Universal Animation Library**, com o rig Universal
(estilo Unreal: `pelvis`, `spine_01`, … `head`, 65 ossos).

| Critério | Resultado |
| --- | --- |
| Origem | [quaternius.com/packs/universalbasecharacters](https://quaternius.com/packs/universalbasecharacters.html), [animação](https://quaternius.com/packs/universalanimationlibrary.html) |
| Licença | **CC0 1.0** — uso comercial livre, sem atribuição obrigatória |
| Formatos | glTF/GLB, FBX, OBJ, .blend |
| Topologia | Malha limpa, quads na maior parte, ~7,3k tris de corpo, 14,4k tris com olhos/sobrancelhas |
| Esqueleto | Humanoid/Universal, 65 ossos, T-pose, escala métrica (1,81 m) |
| Animações | 120+ clips CC0 (UAL), retargetáveis por nome de osso; 86 chegaram a esta cena |
| Modularidade | 20 penteados + 62 peças de outfit com o mesmo rig; cabeças e corpos intercambiáveis |
| Custo | 0 € |

Motivo da escolha: é o único pacote gratuito que combina **proporções humanas adultas** (8 cabeças,
não chibi), **rig universal partilhado por todo o ecossistema** e **biblioteca de animações com
clips de combate e locomoção**, sem paywall. O rig único é o que permite cumprir o requisito de
"todos partilham o mesmo sistema de rigging" sem retargeting manual.

### Alternativas consideradas

| Opção | Licença | Porque não |
| --- | --- | --- |
| **KayKit — Character Pack: Adventurers** (Kay Lousberg; [GitHub oficial](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0)) | CC0 | Excelente qualidade e addon Godot, mas ~4,5 cabeças de altura: lê como infantil, o que o briefing exclui |
| **Quaternius — Modular Character Outfits (Fantasy)** | CC0 | Compatível e útil como referência de pipeline, mas as peças são de fantasia medieval; não servem romanos |
| **Mixamo** | Adobe, gratuito com conta | Sem CC0, redistribuição dos clips restrita; retargeting adicional |
| **Synty POLYGON** | Pago | Sem autorização de compra |
| **Blender Studio Human Base Meshes** | CC0 | Realista, sem rig e sem roupa — foi a tentativa anterior, rejeitada por estilo |

### Fontes usadas

Os GLB foram obtidos do espelho CC0 [Dallolz/moorfall-assets](https://github.com/Dallolz/moorfall-assets)
(ver `LICENSE.md` do repositório: modelos e animações de Quaternius, CC0). O download é
reproduzível com `tools/fetch_assets.sh`; `assets/` não é versionado.

## 2. Como os três soldados são construídos

O que vem do pacote: **corpo, cabeça, olhos, sobrancelhas, cabelo/barba e todas as animações**.
Não há anatomia gerada por primitivas.

O que é autoral (`src/lib/gear.py`): túnica, cota de malha, capacete Montefortino, cinto, caligae,
escudo oval e gládio.

Cada peça de vestuário é ajustada ao corpo real por **ray-cast**: para cada anel de altura,
disparam-se raios contra a malha do corpo e o anel é colocado a *distância + folga*. Os raios que
raspam num braço são limitados pela mediana do anel (evita picos). Depois:

- **Ponderação**: cada vértice da peça copia os pesos do vértice do corpo mais próximo
  (KD-tree) — as peças deformam com o corpo porque herdam a pele do corpo que envolvem.
- **Rígidos**: cabelo/barba → osso `Head`; escudo → `hand_l`; gládio → `hand_r`.
- **Orientação**: o escudo e o gládio recebem uma compensação de rotação em torno da mão para
  ficarem verticais no idle (a posição continua a seguir a mão em qualquer clip).

Soldados: **A** legionário com hamata, barba e cabelo rapado; **B** legionário com hamata, crista
e cabelo parted (corpo 3% mais largo, 1,5% mais baixo); **C** infante ligeiro (sem malha), corpo
feminino da base, cabelo comprido.

## 3. Resultados técnicos

| | A | B | C |
| --- | --- | --- | --- |
| Triângulos | 24 338 | 24 811 | 23 282 |
| Malhas (draw calls) | 34 | 35 | 30 |
| Materiais | 12 | 12 | 10 |
| Ossos | 65 | 65 | 65 |
| Clips | 5 | 5 | 5 |
| GLB | 2,77 MB | 2,79 MB | 3,09 MB |

- **Esqueleto**: idêntico nos três (65 ossos, mesmos nomes) — um clip serve os três.
- **Godot 4.4.1 headless**: importação `--import` sem erros; cada GLB instancia com `Skeleton3D`
  de 65 ossos e `AnimationPlayer` com `["attack","guard","idle","run","walk"]`.
- **Clips**: `Idle_Loop` (60 f), `Walk_Loop` (32 f), `Sprint_Loop` (16 f), `Sword_Attack` (36,8 f),
  `Sword_Idle` (40 f), exportados como animações separadas.
- **Estrutura GLB** (`tools/check_glb.py`): 1 skin, 65 joints, sem transformações externas.

## 4. Limitações identificadas (inspeção visual feita nos renders)

1. **Saia da túnica**: os pesos vêm do corpo por baixo; nas animações de corrida/ataque a perna
   atravessa o pano. É o problema nº 1 a resolver — precisa de pesos próprios (pélvis + coxas com
   máscara angular) ou de um osso de saia.
2. **Escudo e gládio** seguem a mão de clips genéricos (sem escudo). Ficam plausíveis em idle, mas
   rodam demasiado em `Sword_Attack`. Solução: sockets de arma + clips autorais ou retarget de um
   pack com escudo.
3. **Ombros da cota**: sem *shoulder doubling*. A geometria existe (`shoulder_plate`) mas nesta
   densidade lê como capa, por isso ficou desligada.
4. **Elmo**: Montefortino simplificado (calota, aro, guarda-nuca, botão, crista opcional); a guarda
   de nuca ainda se lê como "orelhas" de perfil.
5. **Cabelo e barba**: para não atravessar a calota, o cabelo é comprimido sob o elmo (nos
   soldados com elmo quase não se vê); a barba da base assenta com pequenas falhas na cara. Num
   kit final isto resolve-se com penteados próprios cortados para o elmo.
6. **Rostos**: a base é semi-realista, não estilizada como os *kits* comerciais. Dá diversidade
   (dois corpos, quatro cabelos, barba, tons de pele) mas não a identidade caricatural pretendida.
7. **Materiais**: cores chapadas, sem atlas nem texturas de tecido; a malha usa o tile de anéis em
   UV cilíndrico.
8. **Sem LODs** construídos nem teste de instanciação em cena Godot (só importação).
9. **Não testei** o comportamento em Android/low-end; os 24k tris por soldado são confortáveis para
   dezenas de unidades, mas não medi 100 instâncias em GPU.

## 5. Ficheiros

```
art/blender/legionary-modular/
  src/build.py              # montagem dos três soldados, animações, renders e export
  src/lib/gear.py           # túnica, malha, Montefortino, cinto, caligae, escudo, gládio
  src/lib/render.py         # iluminação estúdio/jogo e câmaras
  tools/fetch_assets.sh     # descarrega as fontes CC0
  tools/check_glb.py        # relatório estrutural de GLB
  models/legionary_[ABC].glb
  renders/01..05, pose_idle/walk/run/attack.png
```

Reproduzir: `./tools/fetch_assets.sh` e depois

```sh
export LD_LIBRARY_PATH=$HOME/tools/libs/usr/lib/x86_64-linux-gnu:$HOME/tools/blender-4.2.9-linux-x64/lib/mesa
MOD_OUT=$PWD/build $HOME/tools/blender-4.2.9-linux-x64/blender -b --factory-startup --python src/build.py
```

## 6. Recomendações para a pipeline romano/lusitano

1. **Um rig, um esqueleto de sockets**: manter o Universal rig e acrescentar ossos vazios
   `socket_shield`, `socket_weapon`, `socket_cape`, `skirt_l/r`, `socket_helmet`. Resolve escudo,
   armas e saia de uma vez.
2. **Camada de vestuário com pesos autorais**: gerar as peças por ray-cast (já feito) mas atribuir
   pesos por regra (pélvis/coxas na saia, ombro no topo), não por vizinho mais próximo.
3. **Biblioteca de peças por cultura**: tronco/túnica comuns; elmos, escudos e armas separados por
   facção. Lusitanos: caetra redonda, falcata, túnica curta, cabelo comprido — o mesmo pipeline.
4. **Atlas de textura por kit** (1 material para várias peças) para baixar draw calls de ~34 para
   ~6 por soldado; hoje cada peça é uma malha e um material.
5. **LOD 0/1/2** por decimação com o mesmo esqueleto; LOD2 sem dedos nem olhos.
6. **Clips autorais** (ou pack com escudo) para idle/guard/attack com escudo à frente, e um
   `MultiMeshInstance3D`/`AnimationTree` para centenas de unidades.
7. **Gate de estilo**: antes de escalar, decidir se a base semi-realista é aceitável ou se se
   encomenda/adapta uma base mais estilizada (KayKit com proporções adultas não existe; a
   alternativa seria modelar cabeças próprias sobre este corpo).

## Licenças

- Base, cabelos e animações: Quaternius, **CC0 1.0** (domínio público), via espelho CC0 Moorfall.
- Todas as peças de equipamento, materiais e scripts: originais deste repositório.
- Blender 4.2.9 e Godot 4.4.1: ferramentas GPL/MIT, não redistribuídas.
