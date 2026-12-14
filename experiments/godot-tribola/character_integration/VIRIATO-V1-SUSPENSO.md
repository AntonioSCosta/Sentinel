# Viriato V1 · desenvolvimento 3D suspenso (2026-12-14)

Decisão do dono: o desenvolvimento 3D fica suspenso enquanto se avalia uma nova direção artística e estratégica. Não se corrigem os quatro clips em falta (throw, draw, reload, block) nem se fazem novas versões do equipamento. Créditos Meshy: 94 gastos, **42 preservados**. `main` não foi alterada.

O estado técnico e as revisões estão em `VIRIATO-V1-P1.md`.

## Onde está tudo, para retomar

**Repositório privado `sentinel-assets`, pasta `viriato_v1/`** (Git LFS). `P1_SHA256SUMS.txt` lista os ficheiros P1 com o hash de cada um.

| Pasta | Conteúdo |
|---|---|
| `reference/` | conceitos, prompts, referência em T-pose, `DIRECOES.md` |
| `source/` | modelo Meshy alto, remesh em quads, modelo com rig, animações Meshy |
| `source/ual/` | `ual1.glb`, `ual2.glb`: clips base UAL (Quaternius, CC0) usados pelo cook |
| `intermediate/` | `viriato_rig.blend`, `viriato_remesh_quad.blend`, texturas P0 |
| `intermediate/p1/` | `viriato_v1_p1.blend` (modelo P1 com rig, texturas e morphs), `kit/` (corpo P1 com kit `viriato_v1_kit.glb`, bainha, azagaia LUS-EQ-005, sockets, pré-visualizações), `body/` (passos corpo, pega e pesos, com relatórios), `textures/` |
| `intermediate/p1_wip/` | `clips_v1.json` (saída do cook), relatório de validação |
| `runtime_p1_wip/` | GLB animado com 13 clips, meta, sockets, bainha, azagaia |
| `review/p1_wip/`, `review/p1_closeups/` | demos MP4, folhas de frames, comparação com Heavy e Light, close-ups e renders |
| `MANIFEST.json`, `meshy_tasks.json` | manifesto P0 e registo das tarefas Meshy (sem URLs assinados) |

**Este repositório, ramo `feature/viriato-v1`:** ferramentas em `tools/viriato/` (bpy: `vtex.py`, `fix_body.py`, `fix_weights.py`, `build_kit.py`, `closeups.py`, `glb_to_blend.py`, `package_assets.py`, `export_contract.py`; Godot: `godot/cook_viriato.gd`, `validate_viriato.gd`, `vir_sockets.gd`; `vir_pipeline.sh` encadeia cook, injeção e preparação), a cena `viriato_review/`, e o contrato `data/viriato-integration.json`.

Para retomar a animação: copiar `intermediate/p1/kit/` e `source/ual/` para uma pasta de trabalho (`kit/` e `ual/`), e correr `VIR_WORK=<pasta> GODOT=<godot 4.7> tools/viriato/vir_pipeline.sh`. A injeção usa `tools/lusitanian_heavy/inject_clips.py`.

## Possibilidade futura: sprites 2D a partir dos modelos 3D

Os modelos existentes (Viriato, Lusitanian Heavy e Light, legionários, boi e carroça) já têm rig e clips, por isso podem gerar sprites 2D sem nova modelação nem créditos Meshy:

1. **Cena Blender sem interface (bpy):** importar o GLB animado, câmara **ortográfica** (escala fixa em pixels por metro, igual para todas as personagens), ângulo fixo (por exemplo isométrico 30° ou vista lateral), luz fixa e fundo transparente (`film_transparent`).
2. **Direções:** rodar o modelo, não a câmara, em 8 (ou 4) direções de 45°.
3. **Frames:** amostrar cada clip a 8–12 fps; os loops fecham sem repetir o primeiro frame.
4. **Saída:** PNG com alfa, depois juntar em sprite sheets com um JSON de frames (ponto de pivô nos pés, eventos como o golpe ou o lançamento, vindos do contrato).
5. **Estilo:** EEVEE ou Workbench com contorno (Freestyle ou casca invertida) e redução da paleta dão um aspeto ilustrado; o Cycles dá um aspeto pintado mas demora mais.

Cuidados: os clips com defeitos (throw, draw, reload, block) passam os defeitos para os sprites; os modelos Meshy são privados, por isso os sprites também ficam no `sentinel-assets`; tamanho alvo e direções dependem da nova direção artística, por decidir.
