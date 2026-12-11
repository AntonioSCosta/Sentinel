# Lusitanian Heavy V1 — guerreiro pesado veterano (147 a.C.)

Quarta personagem do pipeline Meshy → Blender → Godot, feita com o método da Roman Light V1.1
(`ROMAN-LIGHT-V1.1-ENCERRAMENTO.md`, commit `ff99905`). **Aguarda aprovação visual: não está integrada no jogo.**
Não altera nenhuma personagem aprovada, nem o CP5.1.

> **V1.1** (afinação de postura, caetra e ataque, sem novo modelo): ver `LUSITANIAN-HEAVY-V1.1.md`. Esta V1 fica como
> checkpoint recuperável.

| | |
|---|---|
| Branch | `art/lusitanian-heavy-v1`, cortada de `ff99905` (o `main` não tem `experiments/godot-tribola`) |
| Recursos | repositório privado `AntonioSCosta/sentinel-assets` (Git LFS), pasta `lusitanian_heavy_v1/` |
| Publicação | `sentinel-assets` `main` @ `8707631` (31 objetos LFS confirmados no servidor); backup ZIP no ramo `backup/lusitanian-heavy-v1-zip` @ `6f10b90`; restauro 33/33 num checkout limpo e numa sessão cloud separada |
| Manifesto | [`data/lusitanian-heavy-v1-manifest.json`](data/lusitanian-heavy-v1-manifest.json): 33 ficheiros com tamanho e SHA-256, tarefas Meshy, licenças, encaixes |
| Validação Godot | `tools/lusitanian_heavy/godot/validate.gd`: 37/40 a passar, 5 avisos (secção 5) |
| Créditos Meshy | **58 de 60** (saldo 1 099 → 1 041) |

## 1. Personagem

Homem de 35 anos, 1,76 m, robusto e musculado, cabelo e barba curtos castanho-escuros, sem elmo. Corselete de linho
estratificado em branco-sujo e ocre, com abas de ombro atadas ao peito, debrum de couro e rebites de bronze; túnica
curta de lã castanho-ocre com a bainha desfiada; cinto largo de couro com fivela de bronze; torques de bronze; sapatos
de couro atados. Joelhos e canelas descobertos. Desgaste, pó e lama nos materiais.

Fundamento histórico: Estrabão (III, 3, 6) descreve os lusitanos com couraças de linho na maioria e poucos com cota de
malha. O corselete distingue esta personagem do lusitano ligeiro (só túnica) e do legionário (cota, túnica vermelha,
Montefortino). Sem elementos medievais, de fantasia ou de gladiador. O equipamento é modular, fora da malha do corpo.

## 2. Produção

| # | Etapa | Ferramenta | Tarefa Meshy | Créditos | Resultado |
|---|---|---|---|---|---|
| 1 | Referência, text-to-image `nano-banana-pro`, `t-pose` | Meshy | `01a2666c-7c1b-71ef-a914-056a06c4f494` | 9 | `reference/lusheavy_v1_reference.png`. O prompt está em `reference/prompt_reference.txt` |
| 2 | Image-to-3D standard (meshy-7), PBR 2K, `a-pose` | Meshy | `01a2666d-2c33-73ed-a1fb-711fa1b9b519` | 30 | `source/lusheavy_v1_source.glb`, 1 088 022 triângulos |
| 3 | Remesh quad, alvo de 10 000 | Meshy | `01a2666f-da60-7614-ba98-9acd61c4acdd` | 5 | `source/lusheavy_v1_remesh_quad.glb`, 19 570 triângulos, 1 material, 3 mapas 2K |
| 4 | Rig automático, 1,76 m (com marcha e corrida) | Meshy | `01a26671-cacc-72bb-8561-c892758078d3` | 5 | `source/lusheavy_v1_meshy_rigged.glb`, 24 ossos, pose A, cm |
| 5 | Guarda (ação 89), bloqueio (146), ataque (240): as ações validadas na V1.1 | Meshy | `01a26672-dbd7-…`, `01a26673-2130-…`, `01a26673-2423-…` | 9 | `source/anims/` |
| 6 | Conversão do rig: 28 ossos `mixamorig:*`, pose T, metros. Transferência exata dos 5 clips Meshy e retarget em espaço mundo de 2 clips UAL (CC0) | Blender 5.3.1 | — | 0 | `convert_rig.py` |
| 7 | Morphs de pega `Grip_Left`/`Grip_Right` com o script aprovado da V1.1, sem alterações | Blender | — | 0 | `build_velite_grip_curl.py` através de `grip_30fps.py` |
| 8 | Validação, capturas, GIF | Godot 4.7.2, Blender, ffmpeg | — | 0 | `validate.gd`, `render_views.py`, `clip_sheet.py` |

Avaliação da referência:
- **Aceite:** anatomia, proporções, mãos de cinco dedos, materiais e silhueta.
- **Desvios:**
  - Saiu em pose A (cerca de 40°), não em pose T. É a pose que a V1.1 também usou: o Blender converte-a para pose T.
  - Os dedos estão juntos. A pega é procedural e não depende deles.
- **Decisão:** não regenerar, porque custava 9 créditos e o orçamento ficava sem margem para as animações.

Os scripts estão em `tools/lusitanian_heavy/` (no Git, sem caminhos pessoais nem credenciais).

## 3. Rig e animações

### Esqueleto

**Convenção** (V1.1, secção 2 do encerramento):
- 28 ossos: os 24 do Meshy mais as folhas `HandMiddle4` e `Toe_End`, colocadas na ponta do dedo e do pé;
- nomes `mixamorig:*` (no Godot: `mixamorig_*`);
- `head_end` passa a `HeadTop_End` e `headfront` a `HeadFront`;
- pose T, metros, armadura na identidade;
- anca a 1,00 m, topo da cabeça a 1,75 m.

**Diferença em relação à V1.1:** os rolls são os do próprio Meshy.
- A pose T obtém-se posando os braços e aplicando essa pose como repouso. Assim cada clip Meshy é copiado em espaço da
  armadura sem erro (K = I).
- Os recursos do Roman Heavy V2 e do Lusitanian Light só existem no disco local D:, por isso **o rest não foi comparado
  com o do Heavy**: diferença máxima de rolls desconhecida.
- Os nomes e a hierarquia coincidem. Antes de partilhar bibliotecas `.res` do Heavy sem retarget, comparar os rests no
  Godot, como a V1.1 fez.

### Clips

| Estado | Clip | Origem | Duração | Loop |
|---|---|---|---|---|
| Repouso | `LH_idle` | UAL `Idle_Loop` (CC0), retarget | 2,50 s | sim |
| Marcha | `LH_walk` | Meshy (rig) | 1,03 s | sim, 1,50 m/s no pé apoiado |
| Corrida | `LH_run` | Meshy (rig) | 0,63 s | sim, 5,15 m/s no pé apoiado |
| Guarda | `LH_guard` | Meshy 89 Combat Idle | 1,67 s | sim |
| Bloqueio | `LH_block` | Meshy 146 Block10 | 0,53 s | não |
| Ataque | `LH_attack` | Meshy 240 Thrust Slash | 3,00 s | não |
| Ataque 2 | `LH_attack2` | UAL `Sword_Attack` (CC0), retarget | 1,53 s | não |

Os clips estão em sítio (in place): a velocidade de solo é a do pé apoiado, como na V1.1 (`_measure_loop`).

**Retarget UAL:** `R_alvo(t) = Δ_origem(t) · R_alvo_rest`, com `Δ_origem(t) = R_origem(t) · R_origem_rest⁻¹` em espaço
mundo. Os dois esqueletos estão em pose T. A anca é escalada pela razão das alturas de repouso (1,00 / 0,917).

**Armadilha encontrada (corrigida):** o importador glTF do Blender põe a cena a 24 fps, e uma reexportação a 24 fps
corta a última fração de fotograma de cada clip. Isto partia o loop da marcha em 15°.
- `convert_rig.py` exporta a 30 fps.
- `grip_30fps.py` corre o script de pega da V1.1 sem o alterar, com a cena presa a 30 fps.
- **A confirmar nos ficheiros da V1.1:** o script de pega da V1.1 pode ter o mesmo efeito.

### Pesos

Os pesos são os do auto-rig do Meshy, sem correções.
- Close-ups a 480 px nas poses extremas, sem rasgos nem colapsos visíveis:
  - ombros com os braços acima de 90°;
  - cotovelo totalmente fletido no bloqueio;
  - anca e joelhos na estocada funda do `LH_attack2`;
  - corrida e marcha.
- As abas de ombro do corselete seguem o braço.
- As correções da V1.1 (elmo rígido, mangas, gola) não se aplicam: esta personagem não tem elmo nem mangas soltas.

## 4. Equipamento e encaixes

Os itens são do kit militar de Tribola (`assets/kit/models/`, original do projeto). Os LUS-EQ-001…003 aprovados no M3.5
estão só no D: e não foram usados. O padrão é o da V1.1: `BoneAttachment3D` → `pivot` → item, com o pivot colocado
sobre a linha da pega do punho procedural.

| Item | Mão | Encaixe |
|---|---|---|
| Falcata | Direita | origem do item na linha da pega; base rodada 180° em Z (lâmina +Z do lado do polegar, gancho do pomo sobre os dedos) |
| Lança | Direita | origem na linha da pega; base identidade |
| Caetra | Esquerda | pega da caetra (z = −0,06 m) na linha da pega; face ao longo do antebraço (pega central) |

Linhas da pega, no espaço glTF do modelo, em pose T:
- esquerda: (0,8069, 1,3667, −0,0352);
- direita: (−0,8121, 1,3607, −0,0641);
- eixo (0, 0, −1).

## 5. Validação (Godot 4.7.2, `validate.gd`, 60 fps)

**37 de 40 verificações passam, com 5 avisos.** Relatório completo: `review/godot_report.json`, no repositório privado.

Passam:
- **Rig:** 28 ossos `mixamorig_*`; braços horizontais a 0,00°; altura 1,747 m.
- **Malha:** 19 570 triângulos; morphs de pega; PBR 2K (albedo, normal, metal/rugosidade).
- **Clips:** os 7 presentes e os pés no chão em todos (ponto mais baixo do pé entre 0,00 e 0,06 m).
- **Loops** sem salto entre o primeiro e o último fotograma: repouso 0,5°, marcha 0,0°, corrida 0,0°, guarda 0,1°.
- **12 transições** sem estalos: cada uma está abaixo de 1,25 vezes a velocidade dos próprios clips ou de 25° por
  fotograma. Tempos de mistura:
  - repouso ↔ guarda: 0,4 s;
  - guarda → bloqueio: 0,12 s;
  - marcha ↔ corrida: 0,2 s.
- **Falcata:** lâmina para a frente na guarda (ponta 0,36 m à frente da mão) e livre do corpo na guarda.
- **Lança:** livre do corpo no repouso, na marcha e na guarda (folga mínima de 0,14 m).

**Falham (3):** a lâmina da falcata atravessa o corpo em parte de três clips:
- bloqueio: 27 de 33 fotogramas;
- ataque: 40 de 181;
- ataque 2: 31 de 92.

A causa é que estes clips não foram feitos com arma: no bloqueio a mão leva a lâmina para trás da cabeça. Com a pega
invertida a lâmina fica livre em todos os clips, mas aponta para trás na guarda, o que é errado para a falcata. Por isso
mantém-se a pega correta. **Correção prevista:** é a da V1.1 para o gládio (`carry_right`: braço da arma a seguir a
guarda no bloqueio e a preparar e recuperar a partir da guarda no ataque), feita na cozedura dos clips durante a
integração.

**Avisos (5):** a colocação da caetra num encaixe fixo de mão:
- no repouso e na marcha fica deitada sob a mão;
- no bloqueio e no ataque roça o tronco.

A V1.1 resolveu o mesmo problema com a IK de transporte do escudo (`_carry_parma`, `PARMA`, `PARMA_CARRY`,
`PARMA_ACTION`), que "serve a caetra só com novos valores". É trabalho de integração: fica para depois da aprovação.

Também não testado aqui: a IK dos pés (`FootPlanner`), que exige a classe `Unit` da V1.1.

**Revisão visual:**
- vistas de frente, de lado e de trás;
- folhas de clips;
- close-ups de deformação e das mãos;
- capturas Godot com equipamento;
- 8 GIF e um MP4.

Ficam em `review/`, no repositório privado.

## 6. Licenças

| Recurso | Licença | Onde pode estar |
|---|---|---|
| Modelo, texturas, rig e referência (Meshy, plano pago) | Customer Output do cliente (Termos de 2026-12-04, §3.2) | repositório privado |
| Animações Meshy | Service Assets (§3.1): só aplicadas à personagem, nunca soltas | repositório privado |
| `LH_idle` e `LH_attack2` | Quaternius UAL 1, CC0 1.0 | livre |
| Falcata, lança, caetra | kit de Tribola, original do projeto | livre |
| Scripts e este documento | código do projeto | repositório público |

Os Termos não foram relidos hoje: `www.meshy.ai` está bloqueado neste ambiente. Vale a leitura da V1.1 (2026-12-07),
com as mesmas recomendações antes da publicação comercial (confirmação escrita do Meshy, provas do plano, opt-out de
treino).

Nada do Meshy entrou no Git público:
- nem os modelos;
- nem as texturas;
- nem as imagens da personagem;
- nem os snapshots das tarefas, que têm URLs assinados.

## 7. Restauro dos recursos (checkout limpo)

```sh
git clone -b art/lusitanian-heavy-v1 https://github.com/AntonioSCosta/Sentinel.git
cd Sentinel/experiments/godot-tribola/character_integration
python tools/lusitanian_heavy/restore_assets.py
```

Requisitos:
- `git-lfs` instalado;
- acesso de leitura ao repositório privado `AntonioSCosta/sentinel-assets`. Numa sessão cloud, o repositório tem de
  estar ligado à sessão (`add_repo` ou definições do ambiente).

O que o script faz:
1. Clona o repositório privado para `local/sentinel-assets/`, ignorado pelo Git.
2. Descarrega os objetos LFS.
3. Confere tamanho e SHA-256 de cada um dos 33 ficheiros com o manifesto público.

Sai com código 0 só se todos coincidirem. Se aparecer `MISMATCH` com um ficheiro pequeno, o LFS não descarregou o
objeto: correr `git lfs pull`.

Para refazer a validação:
1. Instalar Blender 5.3.1 (`pip install bpy==5.3.1`) e Godot 4.7.2.
2. Correr:

   ```sh
   godot --headless --path tools/lusitanian_heavy/godot -s validate.gd -- \
     --glb local/sentinel-assets/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb \
     --kit ../assets/kit/models --report /tmp/report.json
   ```

3. Para as capturas: acrescentar `--capture <pasta>` e correr com
   `xvfb-run -a godot --rendering-driver opengl3 …`.

Para refazer a personagem a partir das fontes, sem créditos Meshy:

```sh
python tools/lusitanian_heavy/convert_rig.py <meshy_rigged.glb> <rig.glb> \
  --meshy LH_walk=<walking.glb> LH_run=<running.glb> LH_guard=<89.glb> LH_block=<146.glb> LH_attack=<240.glb> \
  --ual Idle_Loop=LH_idle Sword_Attack=LH_attack2 --ual-file ../assets/chars/anim_ual1.glb
python tools/lusitanian_heavy/grip_30fps.py build_velite_grip_curl.py <rig.glb> lusitanian_heavy_v1.glb
python tools/lusitanian_heavy/package_assets.py <checkout de sentinel-assets>   # copia, hashes, manifesto
```

## 8. Próximos passos (depois da aprovação visual)

1. Comparar o rest com o do Roman Heavy V2 no Godot. Exige os recursos do D:, ou que os ponhas também no repositório
   privado.
2. Integração no demo, com as classes da V1.1:
   - `Unit` com `UNITS["lusitanian_heavy"]`;
   - `carry_right` para a falcata no bloqueio e nos ataques;
   - `_carry_parma` com valores para a caetra;
   - `FootPlanner`.
3. Decidir o `LH_attack2`: manter, só sem escudo, ou trocar por uma ação Meshy (3 créditos, fora deste orçamento).
4. LODs e atlas, como na secção 7 do encerramento da V1.1.
