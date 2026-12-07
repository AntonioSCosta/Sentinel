# Roman Light V1.1 — encerramento da milestone

Milestone encerrada a 2026-12-07, depois de o utilizador a ter testado e aprovado visualmente. A personagem fica
congelada: este documento não altera nenhum modelo, animação, textura ou equipamento.

| | |
|---|---|
| Branch | `art/roman-light-v1` (local, sem push) |
| Commit aprovado | `7e78d91` (V1.1); checkpoint da V1 em `2c2b84d` |
| Executável aprovado | `SENTINEL-Roman-Light-V1.1.exe`, build `ROMAN-LIGHT-V1.1 · 7e78d91`, entregue na pasta `SENTINEL-ROMAN-LIGHT-V1.1` do Ambiente de trabalho |
| Regressão | `test_roman_light.gd`: 119/119 a passar a 2026-12-07, no projeto e sobre o pack do executável |
| Recursos aprovados | `data/roman-light-v1.1-battle-manifest.json`: SHA-256 de cada ficheiro, conferidos com os ficheiros em `local/` a 2026-12-07 |
| Histórico das decisões | `ROMAN-LIGHT-V1.md` (V1 e V1.1) |

## 1. Pipeline de produção

### Ferramentas

| Ferramenta | Versão | Para quê |
|---|---|---|
| Meshy (API, via `meshy-cli`) | CLI 0.4.0, plano pago com API | imagem de referência, modelo 3D, remesh, rig automático, 10 animações da biblioteca |
| Blender | 5.3, sempre em `-b --factory-startup` | conversão do rig, pesos, morphs da mão, equipamento, renders de revisão |
| Godot | 4.7.2 (consola para os testes, modelos de exportação para o `.exe`) | cozedura dos clips, IK, encaixes, demo, testes, vídeos, exportação |
| Python | 3, com Pillow | folhas de contacto e scripts de apoio |

As credenciais Meshy ficam no perfil do utilizador, fora do repositório; nenhum script as lê ou guarda.

### Etapas

| # | Etapa | Onde | Script |
|---|---|---|---|
| 1 | Imagem de referência no estilo do Heavy V2 (image-to-image) | Meshy | prompt em `ROMAN-LIGHT-V1.md` |
| 2 | Modelo 3D, PBR 2K, pose A (image-to-3D, 750 812 triângulos) | Meshy | — |
| 3 | Malha de jogo: remesh quad para 19 096 triângulos. A dizimação local, mais barata, foi rejeitada por gerar triângulos finos que deformam mal | Meshy / Blender | `decimate_velite.py`, `check_decimation.py` (silhueta IoU 0,98) |
| 4 | Rig automático, com marcha e corrida | Meshy | — |
| 5 | Conversão para a convenção do Roman Heavy V2: 28 ossos `mixamorig:*`, pose T, metros | Blender | `convert_velite_rig.py`, `inspect_rigs.py`, `pose_compare.py` |
| 6 | Correção de pesos: elmo rígido na cabeça, mangas a seguir o braço, gola presa ao peito | Blender | `fix_head_weights.py`, `fix_sleeves.py`, `fix_collar.py`, `weights_report.py`, `stress_pose.py`, `closeups.py` |
| 7 | Morphs de pega `Grip_Left` / `Grip_Right` (punho procedural) | Blender | `build_velite_grip_curl.py` (no Git) |
| 8 | Animações: 10 da biblioteca Meshy, mais o retarget dos clips do lusitano e do rig | Meshy / Blender | `retarget.py`, `render_review.py` |
| 9 | Equipamento próprio: parma ROM-EQ-004 e hasta velitaris ROM-EQ-005, com PBR cozido e manifesto | Blender | `build_velite_equipment.py`, `add_velite_equipment_manifest.py` (no Git) |
| 10 | Integração no Godot: cozedura dos clips, IK dos pés, transporte da parma, lançamento, encaixes | Godot | `roman_light_demo.gd` (no Git) |
| 11 | Validação: testes automáticos, vídeos de revisão e revisão por especialistas sobre sequências completas | Godot | `test_roman_light.gd`, `roman_light_video.gd`, `avi_frames.py` |
| 12 | Exportação Windows, com o build carimbado e verificação dos recursos obrigatórios | Godot | `export_demo.py --milestone ROMAN-LIGHT-V1.1` (no Git) |

Os scripts sem a nota "(no Git)" estão em `local/roman_light_v1/scripts/`, fora do Git (ver secção 4).

Custo Meshy: 79 créditos (teto aprovado: 80). A V1.1 não gastou créditos.

## 2. Técnicas, e o que pode ser reutilizado nas próximas personagens

### Rigging

- **Um só esqueleto para todos os Meshy.** O rig automático do Meshy (24 ossos, pose A, centímetros) é reconstruído no
  Blender com os nomes, as direções e os rolls do Roman Heavy V2: 28 ossos em pose T, em metros. O erro de direção
  fica abaixo de 2e-05, e no Godot o rest difere do do Heavy no máximo 0,04°.
  - Resultado: todos os clips e bibliotecas do Heavy servem sem retarget.
  - Só a anca muda: a biblioteca `.res` guarda-a em absoluto, por isso escala-se pela razão das alturas de repouso.
  - **Reutilizável tal como está.** Mudar o mapa `MAP` de `convert_velite_rig.py` só se o Meshy alterar os nomes.
- **Retarget em espaço mundo:** `R_alvo(t) = R_origem(t) · R_origem_rest⁻¹ · R_alvo_rest`. Leva clips de um rig para
  outro de proporções diferentes. **Reutilizável.**
- **Pesos.** Três correções parametrizadas sobre o auto-rig do Meshy:
  - elmo e tudo acima da articulação da cabeça a 100 % `Head`;
  - mangas numa rampa de 12 cm em volta do ombro;
  - gola limitada a 25 % pescoço/cabeça.

  **Reutilizável:** são os defeitos típicos do auto-rig. Os limiares por cor (elmo, túnica) têm de ser revistos para
  cada personagem.
- **Pega procedural.** Os dedos para lá da linha dos nós enrolam-se num cilindro sob a palma, e o polegar passa por
  baixo. O script imprime a linha da pega, que serve de encaixe. **Reutilizável** em qualquer topologia de mão. A
  transferência por dador, usada no lusitano, amarrotava esta mão.

### Correções de animação (feitas na cozedura dos clips, em runtime)

Cada tipo de unidade coze os seus clips uma vez, na primeira instância (`Unit._cook_all`). As outras instâncias
partilham o resultado através de `_cache`. Nenhuma destas correções custa IK por fotograma.

| Técnica | Função | Reutilizável |
|---|---|---|
| Loops no sítio e one-shots com root motion; pés assentes à altura de repouso; velocidade de solo medida no pé apoiado | `_flatten_hips`, `_ground`, `_measure_loop` | sim, para qualquer clip Meshy/Mixamo |
| Mudança de marcha em fase: o contacto do pé de um clip passa para o mesmo contacto do seguinte | `play()` | sim |
| Mistura parcial com a guarda (ombro→mão), em rampas no tempo, para clips emprestados sem escudo | `_carry`, `carry`, `carry_right` | sim |
| **Transporte do escudo por IK.** Define-se onde o escudo deve estar (centro, orientação e inclinação no referencial do peito, parte do balanço do clip, preferência do cotovelo) e o braço é resolvido a 30 Hz. O cotovelo fica no círculo dos dois ossos onde o pulso dobra menos, metade da torção vai para o antebraço e a mão mantém-se na pega. Há ainda dois modos: `to_own` sobe em linha reta até à pose mantida do clip, e `then` faz a colocação em duas fases à volta de um evento | `_carry_parma`, `PARMA`, `PARMA_CARRY`, `PARMA_ACTION` | **sim, é o principal ganho da V1.1**: serve a caetra do lusitano e o scutum só com novos valores |
| Lançamento: soltura no ponto mais rápido da mão acima do ombro; clip rodado para o dardo sair em frente; follow-through amortecido; teto suave no pé de trás; punho a alinhar o dardo com o voo; projétil assenta na trajetória em 0,1 s | `_overhead_release`, `_release_heading`, `_turn`, `_lower_foot`, `_aim_fist`, `ThrownJavelin` | sim, para qualquer arremesso por cima (pilum, funda com ajustes) |
| Punho rodado na marcha para a arma não apontar ao escudo | `_turn_fist`, `turn_right` | sim |
| Inclinação extra do tronco com o pescoço a compensar | `Lean` | sim |

### IK dos pés

`FootPlanner` (um `SkeletonModifier3D`) mais um `TwoBoneIK3D` por perna:

- O ponto de contacto é o calcanhar ou a planta, conforme qual estiver mais baixo. Numa corrida o pé aterra na planta.
- O pé prende-se quando o clip o tem a menos de 3 cm do chão e a menos de 1,5 m/s.
- Solta-se quando o clip o levanta 5 cm ou quando a âncora fica 8 cm para trás.
- Agarra em 0,04 s e larga em 0,12 s. O polo segue o joelho do próprio clip.
- O deslize mediano a 60 fps fica em 0,02 (marcha), 0,11 (corrida) e 0,12 m/s (sprint).

**Reutilizável tal como está**, em qualquer rig `mixamorig_*` sobre chão plano. Para terreno é preciso trocar
`floor_y` por um raycast (ver secção 7).

### Encaixes (attachments)

O equipamento é colocado assim: `BoneAttachment3D` no osso da mão, depois um `pivot`, depois o GLB do item.

- **Heavy:** o encaixe vem de `attachment-profiles.json`, medido por item (translação, rotação YXZ, eixo da ponta).
- **Vélite:** o encaixe é a linha da pega do punho procedural (`_profile`), com uma base por tipo de item (arma ou
  escudo).

Mais pormenores:
- Os itens são lidos com `ResourceLoader.list_directory`, que também funciona dentro do pack exportado.
- Os dardos de reserva são filhos fixos da parma.
- Na morte, o equipamento cai plano no chão e volta à mão no reset.

**Reutilizável:** o padrão do pivot e o perfil JSON. A pega procedural dá o encaixe sem medição manual.

### Validação (método)

- **Testes a 60 fps sobre ciclos completos**, que medem:
  - a folga entre o escudo e o corpo e entre a arma e o escudo, com cápsulas por segmento e tolerância de −1,5 cm;
  - a orientação do escudo;
  - o deslize dos pés em condução livre;
  - a soltura e o voo do dardo;
  - a troca de arma.
- **Revisão por especialistas sobre sequências completas:** folhas a 10 fps, vídeos antes/depois e um executável de
  alternativas com uma tecla para alternar (P).
- **Armadilhas encontradas:**
  - O teste tem de correr com `--fixed-fps 60`.
  - O executável de release ignora `-s`. Para testar o pack, usa-se o Godot de consola com
    `--main-pack <exe> -s res://character_integration/test_roman_light.gd --fixed-fps 60`.
  - Os nomes das ações Meshy nem sempre descrevem o movimento: a ação 9, "defensive run", é o melhor sprint.

## 3. Manifesto para integração nas batalhas

Ficheiro: [`data/roman-light-v1.1-battle-manifest.json`](data/roman-light-v1.1-battle-manifest.json). Os caminhos
são relativos a `character_integration/local/`. O manifesto lista:

- a personagem (`humanoids/roman_light_v1.glb`):
  - 19 096 triângulos, 1 material, 3 mapas 2K, 28 ossos;
  - morphs `Grip_Left` e `Grip_Right`;
- os 11 estados com o clip, a escala de velocidade, o loop, o transporte da parma e a velocidade de solo;
- o equipamento:
  - ROM-EQ-004 parma;
  - ROM-EQ-005 hasta velitaris, 3 unidades a 21 m/s;
  - ROM-EQ-002 gládio, partilhado com o Heavy;
- os encaixes;
- as dependências partilhadas com o Heavy V2.

Cada ficheiro leva o seu SHA-256.

O que a batalha tem de levar do código:
- as classes `Unit`, `Lean`, `FootPlanner` e `ThrownJavelin`;
- os dados `UNITS["light"]`, `PARMA`, `PARMA_CARRY` e `PARMA_ACTION`, que hoje estão dentro de
  `roman_light_demo.gd`.

A interface que o demo já usa é esta:
- `build(id, data)`;
- `play(estado)` e `can(estado)`;
- `tick()`, que devolve o root motion do fotograma e o dardo a lançar no momento da soltura;
- `ground_speed(estado)` e `travel_yaw()`;
- `reset()`.

A primeira tarefa da integração é extrair estas classes para um script próprio, sem mudar o comportamento. O teste
atual serve de rede de segurança.

## 4. Dependências locais fora do Git

`character_integration/local/` está no `.gitignore` e tem cerca de 1,1 GB. Não existe outra cópia desta pasta: o
Meshy apaga as saídas da API ao fim de 3 dias (Termos §2.5), e o executável só leva os ficheiros de runtime
empacotados.

| Pasta / ficheiro | Tamanho | Conteúdo | Necessário para |
|---|---|---|---|
| `humanoids/roman_light_v1.glb` + 3 PNG 2K | 21 MB | vélite aprovado (Meshy, convertido) | **jogo** |
| `runtime/equipment/ROM-EQ-004`, `ROM-EQ-005` | 1,4 MB | parma e dardo (originais do projeto, recriáveis com `build_velite_equipment.py`) | **jogo** |
| `runtime/equipment/ROM-EQ-001..003` | 23 MB | scutum, gládio e pilum (pacote M3.5, instalado por `stage_local.py`) | **jogo** (gládio) / Heavy |
| `humanoids/roman_heavy_v2_smooth_grip.glb` + PNG, `heavy_v2s_m22_anims.res`, `attachment-profiles.json` | 34 MB | Roman Heavy V2 (handoff M3.4B / Character Lab, via `stage_local.py`) | demo e Heavy |
| `humanoids/lusitan_*` | 49 MB | Lusitanian Light (M4.x) | outros demos |
| `authoring/ROM-EQ-004`, `ROM-EQ-005` | 2,6 MB | `.blend` do equipamento | edição |
| `roman_light_v1/source/` | 52 MB | modelo Meshy original (750 k triângulos) e texturas | refazer o remesh ou cozer LODs |
| `roman_light_v1/reference/` | 1,5 MB | imagem de referência aprovada e captura do Heavy | arte |
| `roman_light_v1/anims/` | 97 MB | 10 GLB de animação Meshy e o JSON das tarefas | refazer a conversão |
| `roman_light_v1/rig/` | 370 MB | rig Meshy, conversões intermédias (`mixamo_*`, `vl1..14`, `grip`) | histórico; só `velite_v1_grip.glb` e `velite_v1_rigged.glb` são pontos de partida úteis |
| `roman_light_v1/game/` | 36 MB | remesh quad aprovado e dizimação rejeitada | histórico |
| `roman_light_v1/scripts/` | 72 KB | **14 scripts Blender/Python do pipeline** (código do projeto, sem caminhos pessoais nem credenciais) | **refazer o pipeline** |
| `roman_light_v1/meshy_output/` | 73 KB | registo das tarefas Meshy. **Contém URLs assinados de download (já expirados): nunca publicar** | auditoria de custos |
| `roman_light_v1/review/` | 327 MB | renders, folhas e vídeos de diagnóstico | nada; arquivo |
| `roman_light_v1/backup/` | 52 MB | recursos do executável V1 | reverter para a V1 |

Fora do repositório:
- os executáveis e os vídeos de revisão entregues na pasta `SENTINEL-ROMAN-LIGHT-V1.1` do Ambiente de trabalho
  (`revisao/`, `alternativas-parma/`);
- as ferramentas da tabela da secção 1;
- os modelos de exportação do Godot.

Riscos:
- Perder o disco perde os recursos aprovados.
- O disco C: tem apenas 4,6 GB livres (2026-12-07).

Ver a proposta de cópia de segurança na secção 6.

## 5. Licenças e condições de distribuição dos recursos Meshy

Fontes lidas a 2026-12-07:
- [Terms of Use](https://www.meshy.ai/terms-of-use), "Last Updated: December 4, 2026" (a mesma versão citada na V1);
- [Pricing](https://www.meshy.ai/pricing).

Isto é um resumo de leitura, não aconselhamento jurídico.

| Pergunta | Resposta dos Termos |
|---|---|
| De quem são os modelos e texturas? | Num plano pago, "to the extent possible under applicable law", do cliente (§3.2). Num plano gratuito ficariam do Meshy, em CC BY 4.0 com crédito. A página de preços diz "Private & Customer owned" para o Pro e os planos acima |
| Uso comercial (vender o jogo com os modelos dentro)? | Permitido na prática pela titularidade de §3.2 e pela "Commercial-ready private license" anunciada. Os Termos não falam de jogos em concreto |
| Animações da biblioteca e rigs? | São "Service Assets" (§2.3). São licenciados, não cedidos: licença não exclusiva, gratuita e mundial, "solely to the extent incorporated into" o output do cliente (§3.1). **Podem ir dentro do jogo aplicadas à personagem. Não se podem redistribuir os GLB de animação soltos** |
| Partilhar publicamente | O que se partilha na comunidade Meshy, ou publicamente através do serviço, fica CC0 para todos (§3.3). Os recursos do projeto têm de ficar privados no Meshy |
| Treino de IA | Proibido usar os outputs para treinar IA concorrente do Meshy (§2.6 xi). O Meshy pode usar os inputs e outputs de clientes não-Enterprise para treinar os seus modelos, salvo opt-out por email a support@meshy.ai (§2.9) |
| Retenção | As saídas da API são apagadas ao fim de 3 dias (§2.5). Já foi tudo descarregado; `local/` é a cópia de referência |
| Originalidade | Os outputs podem não ter proteção de propriedade intelectual e podem parecer-se com modelos existentes (§2.4, §7.2) |
| Atribuição | Só é exigida no plano gratuito |

**Não confirmado nos textos:**
- se a titularidade se mantém depois de cancelar a subscrição;
- o âmbito exato de §1.2, que limita o uso do Serviço a "your internal use";
- se o Studio tem retenção de 14 ou de 3 dias, porque a página de preços e os Termos não coincidem.

**Recomendação antes da publicação comercial (Steam):**
1. Pedir ao suporte do Meshy confirmação por escrito destes três pontos.
2. Guardar a prova do plano e das faturas do período em que os recursos foram gerados.
3. Decidir sobre o opt-out de treino (§2.9).

Equipamento ROM-EQ-004 e ROM-EQ-005: modelados por script no Blender, sem Meshy. São originais do projeto e podem
ser publicados como o resto do kit.

**Conflito com as regras do repositório:**
- `experiments/godot-tribola/ASSETS.md` só admite recursos CC0, originais do projeto ou de licença aberta.
- O repositório `AntonioSCosta/Sentinel` é **público**.
- Os modelos e animações Meshy não cabem nessa regra, e publicá-los num repositório público dá-os a toda a gente.
  Por isso **não podem entrar no Git deste repositório.**
- Isto vale também para o Roman Heavy V2 e para o Lusitanian Light, que vêm do mesmo pipeline Meshy.

## 6. Proposta de publicação limpa (aguarda autorização; nada foi publicado)

**Estado da branch.**
- `art/roman-light-v1` assenta em `985b4a8`.
- Os 5 commits do lanceiro lusitano (M4.2E.1 a HOTFIX2) e os 3 da Roman Light (V1, V1.1 e este encerramento) não
  estão em nenhum remoto.
- O último commit publicado é `d9d9e0f`, em `origin/feature/tribola-m42e-final`.
- **A Roman Light só pode ser publicada depois do trabalho do lanceiro**, ou reaplicada sobre um commit publicado.
  Essa escolha é do utilizador, e o lanceiro está noutra worktree.

**Entra no Git (público):**
- código:
  - `roman_light_demo.gd` e `roman_light_demo.tscn`;
  - `test_roman_light.gd` e `roman_light_video.gd`;
  - `build_velite_equipment.py`, `build_velite_grip_curl.py` e `add_velite_equipment_manifest.py`;
  - `export_demo.py`;
- dados:
  - `data/equipment-manifest.json`;
  - `data/roman-light-v1.1-battle-manifest.json` (só metadados e hashes, sem recursos);
- documentação: `ROMAN-LIGHT-V1.md` e este ficheiro;
- **proposta:** copiar os 14 scripts de `local/roman_light_v1/scripts/` para `character_integration/tools/roman_light/`.
  São código do projeto, foram verificados sem caminhos pessoais nem credenciais, e sem eles o pipeline não se pode
  refazer a partir do Git.
- **proposta:** publicar também os GLB e `.blend` de ROM-EQ-004/005, que são originais do projeto. Alternativa: deixar
  que o script os regenere.

**Nunca entra no Git público:**
- tudo o que vem do Meshy:
  - modelos;
  - texturas;
  - GLB de animação;
  - `.res` do Heavy;
  - imagem de referência;
- `meshy_output/` e os JSON das tarefas, porque têm URLs assinados;
- `review/`, os vídeos e as folhas de diagnóstico;
- os executáveis;
- `backup/`;
- o ficheiro de credenciais Meshy;
- as alterações de fim de linha nos `.import` e os `.uid` gerados pelo Godot;
- `.claude/agents/character-animation-specialist.md`, que já estava em stage e não pertence a esta milestone.

**Verificado neste commit:**
- nenhum ficheiro seguido pelo Git tem caminhos do utilizador, nomes de pasta pessoais ou credenciais (`git grep` por
  utilizador, OneDrive, `.codex` e credenciais);
- os documentos citam o Ambiente de trabalho só pelo nome da pasta de entrega.

**Recursos privados: onde guardar.** A escolha é do utilizador. Proponho:
1. **Um repositório privado de recursos**, com Git LFS, ou uma pasta privada na nuvem, com o conteúdo de `local/`
   sem `review/` e sem os intermédios de `rig/` (cerca de 300 MB).
2. Alargar o `stage_local.py` para instalar o vélite a partir dele, conferindo os SHA-256 do manifesto de batalha,
   como já faz com o Heavy.
3. **Até lá:** uma cópia de segurança imediata de `local/` fora desta worktree e fora do disco C:.

**Demos públicos.** Um `.pck` do Godot extrai-se facilmente. Antes de distribuir um executável fora do círculo de
testes:
- ativar a encriptação do pack (exige modelos de exportação compilados com chave);
- ou aceitar que os modelos ficam extraíveis, como em qualquer jogo comercial.

## 7. Otimização ainda necessária

Nada disto foi medido nesta milestone: não há números de fotogramas por segundo com muitas unidades. O primeiro passo
é medir, com uma cena de N vélites e N legionários (N = 50, 100, 200), o tempo de CPU por fotograma, as draw calls e a
VRAM, antes e depois de cada ponto.

### LODs

| Recurso | Hoje | Proposta |
|---|---|---|
| Vélite | 1 LOD, 19 096 triângulos | LOD1 com cerca de 8 k e LOD2 com cerca de 2,5 k, gerados a partir da origem de 750 k ou do remesh, mantendo pesos e morphs (os morphs da mão podem sair no LOD2). A dizimação por colapso, rejeitada para o LOD0, serve à distância. Testar primeiro o LOD automático de malha do importador do Godot sobre a malha com skin |
| Parma | 1 LOD, 3 180 triângulos | LOD1 com cerca de 600, e um disco de cerca de 64 à distância |
| Dardo, gládio | 392 / 564 | LOD1: caixa ou prisma de poucas faces |
| Fileiras distantes | — | impostores ou animação em textura (ver abaixo) |

### Materiais e texturas

| Ponto | Hoje | Proposta |
|---|---|---|
| Draw calls por vélite | até 5 visíveis (corpo, parma, dardo ou gládio na mão, 2 dardos de reserva), cada item com o seu material | atlas de equipamento com um só material e reservas fundidas na parma: 3. No LOD2, equipamento fundido na malha com skin: 1 |
| Texturas do corpo | 3 mapas 2K PNG por tipo de unidade | compressão VRAM (BPTC/S3TC) confirmada no import; 1K a partir do LOD1; mapa ORM único se o shader o permitir |
| Equipamento | um material e mapas próprios por item (parma 1K, gládio 1K, scutum 2K) | atlas 1K partilhado pelo kit romano |
| Clips no GLB | 38 (19 do Heavy, 7 do lusitano, VL_throw_grip não usado) | GLB de batalha só com os 11 clips usados, mais os 3 que o Heavy lê do vélite |

### Animações de multidões

Custo atual por instância:
- `AnimationPlayer`;
- `Lean`;
- `FootPlanner` com 2 `TwoBoneIK3D`;
- 3 `BoneAttachment3D` (parma, dardo, gládio; as reservas são filhas da parma);
- a atualização dos morphs de pega em cada fotograma: `_process` procura o índice pelo nome em cada fotograma.

O transporte da parma e as correções do lançamento já estão cozidos nos clips e não custam nada por instância.

Propostas, por ordem de ganho esperado:
1. **IK dos pés só perto da câmara** (por exemplo, até 25 m) e desligada na fileira.
2. **Atualização das animações a ritmo reduzido à distância:** o `AnimationMixer` em modo manual, atualizado a cada 2
   a 4 fotogramas, desfasado entre unidades.
3. **Cozedura no export:** gravar a biblioteca cozida em `.res` para não pagar a cozedura no arranque da batalha. Esse
   custo ainda não foi medido.
4. **Morphs de pega:** guardar o índice em cache e só escrever quando o valor muda.
5. **Fileiras distantes:**
   - animação em textura (VAT) com `MultiMeshInstance3D`, para os ciclos de marcha, corrida, guarda e repouso, com
     desfasamento por instância;
   - ou impostores a partir de 60 a 80 m.
6. **Terreno:** a IK dos pés assume chão plano (`floor_y`). Na batalha precisa de altura do terreno por pé, com um
   raycast ou uma consulta ao heightmap, só no LOD0.
7. **Extração de `Unit`** do script do demo (secção 3), condição para tudo o resto.
