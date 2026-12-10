# `ScenarioConfig` — Contrato de Integração com `Match` (CP5.1c)

- **Implementação:** `res://scripts/combat/scenario_config.gd` (`class_name ScenarioConfig`)
- **Ponto de entrada único em `Match`:** `Match.start_scenario(config: ScenarioConfig, p_seed: int = -1) -> bool`
- **Versão do schema:** `schema_version = 1`
- **Referência ativa (CP5.1e):** `res://scenarios/skirmish_3v3.json`
- **Caminho legado preservado:** `Match.start_new(p_seed)` continua inalterado e executa a emboscada Tribola por omissão (`legacy_cp4` salvo `--combat-mode=core_cp5`).

Este contrato é a interface única para instanciar escaramuças e futuras batalhas configuráveis (incluindo os dados JSON preparados em `feature/tribola-battle-v3-foundation` — `4v6`, `8v10`, `12v16`, `24v36`) sobre o **mesmo `Match`** e o **mesmo núcleo `core_cp5`**, sem criar motores paralelos nem duplicar spawning.

---

## 1. Campos de topo (`schema_version = 1`)

| Campo | Tipo | Obrigatório | Omissão | Descrição |
| --- | --- | --- | --- | --- |
| `schema_version` | `int` | Sim | `1` | Tem de igualar `ScenarioConfig.SCHEMA_VERSION` (`1`). |
| `id` | `String` | Sim | — | Identificador único do cenário (ex.: `"skirmish_3v3"`). |
| `display_name` | `String` | Não | `id` | Nome legível para HUD/menu. |
| `description` | `String` | Não | `""` | Descrição curta e objetivos. |
| `mode` | `String` | Não | `"skirmish"` | `"skirmish"` ou `"ambush"`. |
| `combat_mode` | `String` | Não | `"core_cp5"` | `"core_cp5"` ou `"legacy_cp4"`. |
| `start_phase` | `String` | Não | `"battle"` | `"battle"` (arranca ativo) ou `"place"` (posicionamento prévio). |
| `default_seed` | `int` | Não | `1` | Semente usada quando `start_scenario(cfg)` recebe `p_seed < 0`. |
| `time_limit_s` | `float` | Não | `0.0` | Limite em segundos (`0.0` = sem limite). Ao expirar termina em `timeout`. |
| `difficulty` | `int` | Não | `1` | Tier determinístico de `CombatAI`/`EngagementDirector`: `0` (fácil), `1` (normal), `2` (difícil). |
| `terrain_id` | `String` | Não | `"tribola_gorge"` | Identificador lógico do terreno reutilizado pelo cenário. |
| `anchor` | `[x, z]` | Não | `[128.0, 64.0]` | Ponto de referência no terreno (usado quando `relative_positions = true` e como centro da arena). |
| `relative_positions` | `bool` | Não | `false` | Se `true`, `group.position` é somado a `anchor`. |
| `arena_radius_m` | `float` | Não | `0.0` | Raio suave de contenção em torno de `anchor` (`0.0` = limites totais de `Valley`). |
| `spawn_boulders` | `bool` | Não | `false` | Instancia pedregulhos da emboscada quando `true`. |
| `spawn_cart` | `bool` | Não | `false` | Reservado para cenários com carroça (`false` em escaramuças puras). |
| `allow_routing` | `bool` | Não | `false` | Ativa ou desativa a regra de debandada de esquadrão no `_ai_tick()`. |
| `allow_scrub_limit` | `bool` | Não | `false` | Se `true`, mantém a restrição romana de não perseguir > 34–38 m fora da estrada. |
| `camera` | `Dictionary` | Não | `{}` | Enquadramento inicial opcional: `{"x": float, "z": float, "dist": float, "yaw": float, "pitch": float}`. |
| `factions` | `Dictionary` | Não | `lus` / `rom` | Metadados por facção (`display_name`, `player_controlled`). |
| `groups` | `Array[Dictionary]` | Sim | — | Lista não vazia de grupos/esquadrões (ver §2). |
| `objectives` | `Array[Dictionary]` | Não | `[]` | Lista descritiva de objetivos (`id`, `side`, `kind`, `target_side`, `required`, `label`). |
| `victory_conditions` | `Array[Dictionary]` | Não | `[]` | Condições determinísticas de vitória lusitana (ver §4). |
| `defeat_conditions` | `Array[Dictionary]` | Não | `[]` | Condições determinísticas de derrota lusitana (ver §4). |
| `metadata` | `Dictionary` | Não | `{}` | Bloco livre *pass-through* para catálogos externos (ex.: `tier`, `scale`, `tags`, `notes`). |

---

## 2. Estrutura de `groups[]` e `units[]`

Cada objeto em `groups` define um `Squad`:

```json
{
  "id": "rom_patrol",
  "name": "Patrulha Romana",
  "side": "rom",
  "key": 0,
  "order": "attack",
  "target_group": "lus_warband",
  "alerted": true,
  "hidden": false,
  "column": false,
  "formation": "line",
  "position": [0.0, 6.5],
  "heading_deg": 180.0,
  "units": [
    { "archetype": "legionario", "offset": [-1.8, 0.0] },
    { "archetype": "legionario", "offset": [1.8, 0.0] },
    { "archetype": "velite", "offset": [0.0, 3.2] }
  ]
}
```

- `side`: `"lus"` ou `"rom"`.
- `order`: `"attack"`, `"hold"`, `"move"`, `"march"`, `"follow"` ou `"guard"`.
- `formation`: `"line"` (usa `CombatLocomotion.centered_slot_offset`), `"loose"` ou `"column"`.
- `heading_deg`: convenção `0° = +Z`, `90° = +X`, `180° = -Z`.
- Cada entrada em `units[]` aceita:
  - **Forma explícita:** `archetype`, `offset: [dx, dz]` (em espaço do mundo ou local se omitido `offset` -> usa `formation`), `heading_deg` opcional, `is_hero: bool`, `primary_weapon` opcional, `secondary_weapon` opcional.
  - **Forma compacta por contagem:** `{ "archetype": "legionario", "count": 4 }` (expandida em ordem determinística por `ScenarioConfig.expand_group_units()`).

---

## 3. Arquétipos canónicos (`CombatProfiles.default_units()`)

| `archetype` | `role` Tribola | `outfit` Tribola | Arma primária padrão | Secundária padrão |
| --- | --- | --- | --- | --- |
| `viriato` | `viriato` | `chefe` | `falcata` | `hasta_velitaris` (`3`) |
| `espadeiro` | `warrior` | `espadeiro` | `falcata` | — |
| `lanceiro` | `warrior` | `lanceiro` | `spear` | `falcata` (sem troca automática por distância) |
| `fundeiro` | `slinger` | `fundeiro` | `sling` (`24`) | `falcata` |
| `legionario` | `legionary` | `legionario` | `gladius` | — |
| `velite` | `velite` | `velite` | `hasta_velitaris` (`3`) | `gladius` |
| `centuriao` | `officer` | `centuriao` | `gladius` | — |

---

## 4. Condições de vitória/derrota e resultados explícitos

Tipos avaliados no CP5.1 (`VALID_CONDITION_KINDS`):
- `{"kind": "eliminate_side", "target_side": "rom" | "lus"}`
- `{"kind": "eliminate_group", "group_id": "<id>"}`
- `{"kind": "hero_dead", "side": "lus" | "rom"}`
- `{"kind": "survive_time", "seconds": <float > 0>}`

Valores explícitos gravados em `Match.stats["outcome"]` (sem sobrecarregar vitória/derrota):
- `""` (em curso), `"victory"`, `"defeat"`, `"draw"`, `"timeout"`, `"retreat"`.
- Quando `victory_conditions` e `defeat_conditions` disparam no **mesmo** passo fixo (ex.: eliminação mútua simultânea), `outcome = "draw"`.

### Objetivos legados adiados (`DEFERRED_OBJECTIVE_KINDS`)
Os tipos `"escort"`, `"loot"`, `"capture_cart"`, `"release_boulder"`, `"burn_tents"` e `"free_captives"` ficam reservados no contrato para recuperação posterior das mecânicas do antigo SENTINEL Three.js (`src/tactical/cargo.js`, `src/captives.js`, `src/camp.js`), **não** sendo avaliados durante o CP5.1.

---

## 5. Validação atómica e reinício determinístico

- `config.validate()` devolve `PackedStringArray` vazio quando o cenário é válido; em caso de erro, `Match.start_scenario()` regista `push_error(...)`, devolve `false` e **não altera** o estado do `Match` ativo.
- Reinvocar `Match.start_scenario(config, seed)` limpa agentes, `_agents_by_id`, projéteis (`_missiles`, `_core_projectiles`, `javelins`), `spatial_grid`, `_unit_grid`, `combat_director`, `combat_ai`, `presentation_bridge`, `combat_events`, `combat_event_log`, `_ai_t`, `_acc`, e re-semeia `rng` e `visual_rng`.

---

## 6. Guia de adaptação para Battle Playground V3 (`4v6`, `8v10`, `12v16`, `24v36`)

Quando os JSONs da branch `feature/tribola-battle-v3-foundation` forem integrados após a aprovação do 3v3:
1. Mapear cada ficheiro de cenário através de um tradutor puro `Dictionary -> ScenarioConfig.from_dict(...)` (ou gravar diretamente em `schema_version = 1`).
2. Usar `count` em `units[]` para grupos maiores e `relative_positions = true` relativo a um `anchor` livre no terreno.
3. Guardar campos específicos de catálogo/benchmark V3 (escala, etiqueta de preset, limites de FPS) dentro de `metadata` sem expandir a superfície de `Match`.
4. Validar todos os JSONs com `cfg.validate().is_empty()` na suíte headless.
