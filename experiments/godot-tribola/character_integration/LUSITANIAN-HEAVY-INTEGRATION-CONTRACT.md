# Lusitanian Heavy V1.5 · contrato técnico de integração (para a Codex)

Este contrato serve para ligar o Lusitanian Heavy à batalha Tribola sem reinventar nada. O que já existe na CP5.1 (`UnitFactory`, `UnitPresentation`, `PresentationBridge`, `combat-timings.json`) mantém-se tal como está. **Nada aqui altera a batalha nem a `main`.** A personagem **ainda não tem aprovação visual humana**. Até lá, a ligação à `UnitFactory` fica escrita e testada à parte, e desligada.

| | |
|---|---|
| Branch deste contrato | `architecture/character-integration-standard` (a partir de `art/lusitanian-heavy-v1`, `6ed6414`) |
| Base lida da batalha | `origin/feature/tribola-cp5.1-integrated-combat` `8833410` (só leitura) |
| Contrato máquina | [`data/lusitanian-heavy-integration.json`](data/lusitanian-heavy-integration.json), gerado por `tools/lusitanian_heavy/godot/export_contract.gd` a partir do GLB (`source_glb_sha256`) |
| Exemplo isolado | [`lh_example/lusitanian_heavy_body.gd`](lh_example/lusitanian_heavy_body.gd) e o teste [`lh_example/test_lh_integration.gd`](lh_example/test_lh_integration.gd): **220/220** |
| Norma | [`CHARACTER-INTEGRATION-STANDARD.md`](CHARACTER-INTEGRATION-STANDARD.md) |

## 1. Caminhos dos recursos

Os caminhos são relativos a `character_integration/local/`, que está no `.gitignore`. A pasta é preenchida a partir do repositório privado `AntonioSCosta/sentinel-assets` com `python character_integration/tools/lusitanian_heavy/restore_assets.py`, que confere os SHA-256 dos manifestos V1 a V1.5.

| Recurso | Caminho | SHA-256 | Licença |
|---|---|---|---|
| Personagem V1.5 (malha, 13 clips, morphs de pega) | `sentinel-assets/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb` | `7a793ad7e26ea8f627b57a13951075ae09b2d4c69e01a38b0a9f2693e0ba4956` | Meshy (privado) |
| Capacete (Montefortino, V1.3) | `sentinel-assets/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb` | no `lusitanian-heavy-v1.3-manifest.json` | do projeto, privado com a personagem |
| Lança | `res://assets/kit/models/spear.glb` (Git público) | `assets/kit/kit_manifest.json` | original do projeto |
| Caetra | `res://assets/kit/models/caetra.glb` (Git público) | `assets/kit/kit_manifest.json` | original do projeto |

**Regra de distribuição:** o GLB da personagem e o capacete nunca entram no Git público nem num pacote solto. Num executável, entram só dentro do `.pck`, como os outros recursos Meshy aprovados.

## 2. Manifestos

| Ficheiro | Para quê |
|---|---|
| `data/lusitanian-heavy-v1.5-manifest.json` | versão, licenças, proporções, fases dos ataques, validação, 27 ficheiros privados com SHA-256 |
| `data/lusitanian-heavy-v1.{0..4}-manifest.json` | histórico, necessário para o restauro (a V1.5 deriva da V1) |
| `data/lusitanian-heavy-integration.json` | **o contrato que a batalha lê**: clips, sockets, mapeamento Tribola, misturas, tempos e alcance medidos |
| `assets/kit/kit_manifest.json` | dimensões e eixos da lança e da caetra |

## 3. Escala e orientação

- 1 unidade = 1 metro; altura 1,76 m sem capacete; pés em y = 0.
- Personagem virada para +Z, esquerda em +X, +Y para cima. Pose de repouso em T. O `Agent` roda o nó do corpo, não a personagem.
- 28 ossos `mixamorig_*` no Godot (lista na secção 2 da norma). A hierarquia é plana: `Armature` com identidade.
- **Sockets:** item = `BoneAttachment3D(osso)` → `pivot` → GLB do item, com `pivot` = `sockets.<id>.pivot`. São 12 floats, colunas da base x, y, z e depois a origem, locais ao osso. O contrato traz também a Euler YXZ, só para leitura humana.
- **Pegas em espaço modelo (pose T):** esquerda (0,7467; 1,3700; −0,0361) e direita (−0,7522; 1,3643; −0,0622). Já vêm aplicadas nos pivots.

## 4. Identificadores das animações e estados da personagem

**Loops.** O GLB não guarda o modo de loop. O campo `loop` do contrato diz como o corpo deve tocar cada clip: 9 contínuos (`LOOP_LINEAR`) e 4 pontuais (`LOOP_NONE`: as três estocadas e o bloqueio). O corpo aplica-o no `build` (`lusitanian_heavy_body.gd`), venha o GLB de `GLTFDocument` ou de uma `PackedScene` importada. Quem tocar estes clips sem passar pelo corpo tem de fazer o mesmo, ou os estados contínuos param ao fim de um ciclo.

| Clip LH | Tipo | Duração | Kit | Lança | Caetra | Uso |
|---|---|---:|---|---|---|---|
| `LH_idle_spear` | loop | 2,5 s | lança, caetra, capacete | `spear_diag` | `caetra_carry` | repouso armado |
| `LH_walk_armed` | loop, 1,47 m/s | 1,033 s | idem | `spear_diag` | `caetra_carry` | marcha |
| `LH_run_armed` | loop, 5,25 m/s | 0,633 s | idem | `spear_diag` | `caetra_carry` | corrida descontraída |
| `LH_defrun` | loop, 5,25 m/s | 0,633 s | idem | `spear_diag` | `caetra_combat` | corrida em combate |
| `LH_guard` | loop | 1,667 s | idem | `spear_diag` | `caetra_combat` | guarda baixa |
| `LH_guard_high` | loop | 1,667 s | idem | `spear_over` | `caetra_combat` | guarda alta (lança por cima) |
| `LH_attack` | one-shot | 0,95 s | idem | `spear_diag` | `caetra_combat` | estocada baixa; golpe 0,22–0,36 s |
| `LH_attack_high` | one-shot | 1,0 s | idem | `spear_diag` | `caetra_combat` | estocada a subir; golpe 0,24–0,39 s |
| `LH_attack_over` | one-shot | 1,15 s | idem | `spear_over` | `caetra_combat` | estocada por cima; golpe 0,24–0,40 s |
| `LH_block` | one-shot | 0,8 s | idem | `spear_diag` | `caetra_combat` | bloqueio |
| `LH_idle`, `LH_walk`, `LH_run` | loop | 2,5 / 1,033 / 0,633 s | só capacete | — | — | desarmado (não usado em batalha) |

Todos os clips ficam no sítio (deslocação da anca 0). Todas as fases têm `windup`, `strike`, `follow` e `recover`, e estão em `clips.<id>.phases_s`.

**Mapeamento Tribola → LH** (`tribola_map` no contrato). A fachada recebe os nomes que o `Agent` e a `PresentationBridge` já tocam:

| Clip Tribola | Fora de combate | Em combate | Com guarda alta |
|---|---|---|---|
| `Idle`, `Crouch_Idle` | `LH_idle_spear` | `LH_guard` | `LH_guard_high` |
| `Idle_Shield`, `Sword_Idle` | `LH_guard` | `LH_guard` | `LH_guard_high` |
| `Walk`, `Crouch_Fwd` | `LH_walk_armed` | `LH_walk_armed` | `LH_walk_armed` |
| `Jog_Fwd`, `Sprint` | `LH_run_armed` | `LH_defrun` | `LH_defrun` |
| `Sword_Regular_A` | `LH_attack` | `LH_attack` | `LH_attack_over` |
| `Sword_Regular_B` | `LH_attack_high` | `LH_attack_high` | `LH_attack_over` |
| `Sword_Attack` (golpe carregado) | `LH_attack` | `LH_attack` | `LH_attack_over` |
| `Shield_OneShot` | `LH_block` | `LH_block` | `LH_block` |
| `Hit_Chest`, `Hit_Head`, `Hit_Knockback` | o loop continua, com o clip UAL do mesmo nome somado ao tronco (`Spine`…`Head`), retarget em runtime | | |
| `Death01` | `LH_death`: o `Death01` UAL com retarget em runtime, corpo inteiro; a lança cai ao chão quando a anca desce 0,15 m; a caetra assenta plana quando desce 0,55 m. Sem a biblioteca UAL: queda rígida (`FALL_TIME` 0,55 s), indicada em `death_mode` | | |
| `OverhandThrow` | não se aplica: não ligar o LH a um papel de arremesso | | |

**Regras do corpo:**
- O modo de combate liga-se com `Idle_Shield`, `Sword_Idle` e os golpes, e desliga-se com `Idle`, como na `UnitPresentation`. Também pode ser definido pelo chamador (`body.combat_mode`, `body.high_guard`).
- Os one-shots seguem a fachada: velocidade do clip LH = `speed_scale` da fachada × (duração LH / duração da fachada).
  - Acabam juntos (medido: 0 frames de diferença).
  - Respeitam a pausa da `PresentationBridge` no apogeu do golpe carregado (`speed_scale` 0).
- **Misturas:** os tempos validados estão em `blends_s`; os outros pares usam 0,2 s. Os pivots da lança e da caetra interpolam durante a mistura. A troca de pega na guarda alta roda a lança a 673 °/s.
- **Em cada frame:** `skel.reset_bone_poses()` e depois `player.advance(dt)`, com o player em modo manual. Assim o clip anterior não contamina os ossos.

## 5. Encaixes dos equipamentos

| Socket | Osso | Item | Nota |
|---|---|---|---|
| `spear_diag` | `mixamorig_RightHand` | lança | pega por baixo; a haste cruza a palma 25° |
| `spear_over` | `mixamorig_RightHand` | lança | pega por cima: `spear_diag` virada ponta-por-cabo |
| `caetra_combat` | `mixamorig_LeftHand` | caetra | pega de punho; face à ameaça |
| `caetra_carry` | `mixamorig_LeftHand` | caetra | tábua nas costas da mão, −25° à volta da pega, face para fora no flanco |
| `helmet` | `mixamorig_Head` | capacete | identidade em espaço modelo |

Morphs: `Grip_Left` e `Grip_Right` a 1 quando a mão segura a peça (`clips.<id>.morphs`). Não há falcata: a V1.2 retirou-a.

## 6. Perfis de armas e escudos (proposta medida, a decidir pela Codex)

Os valores da simulação pertencem à CP5.1. Abaixo fica o que a personagem mostra, para que a decisão seja informada:

| Medida | Valor LH | Valor CP5.1 atual | Consequência |
|---|---|---|---|
| Ponta da lança à frente da anca no golpe (`spear_reach`) | baixa 1,81 m; alta 1,77 m; por cima 1,58 m (lança do kit, 2,30 m) | `spear.max_reach` 2,75 m, `min_reach` 1,10 m | **acertos entre cerca de 1,8 e 2,75 m vão parecer golpes que não tocam**. O `max_reach` mede-se entre centros, por isso a folga real é de ≈ 0,2 a 0,6 m. Opções e recomendação em `LUSITANIAN-HEAVY-REACH-DECISION.md`; decide a Codex. Não alterei nada. |
| Tempos dos golpes (`proposed_combat_timings`) | ver secção 4 (estado `clip_measured`) | arquétipo `lusitanian_spearman`, lança | proposta: arquétipo `lusitanian_heavy` em `combat-timings.json` com estes valores |
| Arma secundária | nenhuma | o lanceiro tem `secondary_weapon_id = falcata` | o perfil do LH deve ter `secondary_weapon_id` vazio; uma troca de arma não teria clip |
| Escudo | caetra (`has_shield` verdadeiro) | `shield_arc_deg` 55° no lanceiro | sem objeção visual |
| Velocidades | marcha natural 1,47 m/s, corrida 5,25 m/s (no ponto de contacto do pé) | lanceiro 1,5 / 3,5 m/s | o corpo ajusta a cadência entre 0,5× e 1,6×; corrida a 3,5 m/s = 0,67× |

## 7. Dependências

- Godot 4.7.2. Nenhum addon. Nenhuma classe da batalha é usada pelo corpo: os campos que ele lê do pai são só `speed_now`, como na `UnitPresentation`.
- Biblioteca Tribola da fachada: `Troops.lib` (UAL1 e UAL2, CC0), sem alterações.
- Recursos privados restaurados (secção 1). Sem eles, o corpo recusa construir-se (`build()` devolve `false`) e a `UnitFactory` usa o corpo legado.

## 8. Requisitos de integração com a UnitFactory (para quando houver aprovação)

Proposta de alteração, **não aplicada**. Os ficheiros são da Codex:

```gdscript
# unit_factory.gd
const LusitanianHeavyBody := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const LH_CONTRACT := "res://character_integration/data/lusitanian-heavy-integration.json"
const LH_GLB := "res://character_integration/local/sentinel-assets/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb"
const LH_HELMET := "res://character_integration/local/sentinel-assets/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb"
var approved_lusitanian_heavy := false  # liga-se só depois da aprovação visual humana registada

func _lusitanian_heavy(outfit: String) -> Node3D:
	var scene := catalog.scene(LH_GLB)          # PackedScene importado (ou GLTFDocument, como no teste)
	if scene == null or not FileAccess.file_exists(LH_CONTRACT):
		return null
	var body := LusitanianHeavyBody.new()
	var kit := {"spear": load("res://assets/kit/models/spear.glb").instantiate(),
		"caetra": load("res://assets/kit/models/caetra.glb").instantiate(),
		"helmet": catalog.scene(LH_HELMET).instantiate()}
	if not body.build(Catalog.read_object(LH_CONTRACT), scene.instantiate(), kit):
		body.free()
		return null
	body.equip(troops.lib, Troops.KIT_LOADOUT.get(outfit, {}))
	return body
```

1. Associar a um perfil próprio, `lusitanian_heavy`, em `unit-profiles.json` com `tribola_binding` próprio (outfit novo, por exemplo `guerreiro_pesado`). **Não reutilizar** o binding do lanceiro, que pertence ao M4.2E.3.
2. Contar por perfil (`counts[profile_id]`), como pede a auditoria da Codex, e registar o motivo de cada fallback.
3. O corpo pode construir-se fora da árvore (ao contrário da `UnitPresentation`, `build` não lê transformações globais; o teste A4 constrói-o assim).
4. LOD de pose: desnecessário (27–40 µs por figura e frame, headless). O LOD de malha continua por fazer (secção 10).
5. Manter `high_guard = false` nesta primeira integração (secção 10).
6. Alcance da lança: a decisão é do agente que integra o combate (Codex). A recomendação é um perfil de arma próprio com `max_reach` ≈ 2,2 m, mais a escolha do clip pela distância (`LUSITANIAN-HEAVY-REACH-DECISION.md`). A simulação não foi alterada.

## 9. Testes de aceitação

| # | Teste | Comando | Estado |
|---|---|---|---|
| A1 | Restauro a partir de um checkout limpo, com hashes | `python character_integration/tools/lusitanian_heavy/restore_assets.py` | 272/272 (`LUSITANIAN-HEAVY-CHECKPOINT.md`, secção 4) |
| A2 | Validação da personagem: rig, clips, pulsos, ombros, transições, equipamento e capacete | `godot --headless --path <abs>/character_integration/tools/lusitanian_heavy/godot -s validate.gd -- --glb <abs glb> --kit <abs>/assets/kit/models --helmet <abs helmet> --ref <abs V1 glb> --report <abs json>` | 258/258 (253/253 sem `--ref`) |
| A3 | Contrato atualizado com o GLB | `export_contract.gd` (ver o cabeçalho); `git diff` vazio | igual |
| A4 | **Corpo isolado contra a fachada**: mapeamento dos 17 clips Tribola, kit por clip, sincronia dos one-shots com pausa, sem saltos, sem NaN, morte, determinismo, recusa de cena errada, **loops**: estados mantidos, sem congelamento, juntas sem salto, one-shots sem repetição | `godot --headless --path <abs>/experiments/godot-tribola -s res://character_integration/lh_example/test_lh_integration.gd -- --glb <abs glb> --helmet <abs helmet> --report <abs json>` | 329/329 (loops; golpes no tronco; morte retargeted e lança no chão; queda rígida sem UAL; determinismo) |
| A5 | Paridade three.js e Godot | `pose_parity.mjs` | ≤ 0,001 mm, ≤ 0,105° |
| A6 | Na batalha (branch `feature/lusitanian-heavy-v15-integration`): 1v1, 3v3, encosta, duas lanças, LH desligado, passada, contacto visual, fallbacks | `test_lh_battle.gd`, `combat_core`, `combat_cp51`, capturas Forward+ (`capture_lh.gd`) | 160/160; ver `LUSITANIAN-HEAVY-V1.5-INTEGRATION.md` |
| A7 | Aprovação visual humana da V1.5 | visualizador no telemóvel | **pendente** |

## 10. Limitações conhecidas

- Reação ao golpe e morte: clips UAL CC0 reutilizados com retarget em runtime (`add_reactions`), não clips aprovados do LH. A queda rígida fica como fallback explícito.
- Sem marcha em guarda: andar em combate usa a marcha armada, com a caetra ao flanco.
- Sem IK de pés: em declive os pés podem flutuar ou enterrar-se alguns centímetros.
- O alcance visual da lança fica abaixo do da simulação (secção 6).
- Sem LOD de malha. Corpo com cerca de 19 k triângulos e texturas 2K: medir com N unidades antes de esquadrões grandes.
- O A4 corre sem renderização; a integração na cena real foi capturada em Forward+ (`capture_lh.gd`).
- **Guarda alta desligada (`high_guard = false`).** A troca de pega `spear` ↔ `spear_over` roda a lança 180° dentro da mão: a meio, a haste atravessa a mão e o antebraço (673 °/s em 0,4 s; ≈ 1350 °/s nos pares com 0,2 s; 0,12 s em `LH_guard_high → LH_block`). Limitação conhecida, fora desta primeira integração (`LUSITANIAN-HEAVY-V1.5-REVIEW.md`, ponto 3).
- Corrigido a 2026-12-13: os loops paravam ao fim de um ciclo (ver secção 4).
