# SENTINEL — Hybrid Action & Tactical Combat Experiment

Isolated playable experiment built on top of Open World V0.3 (`f98276f`), preserving Astra's **O Vau** pixel-art pack (`assets/vau/`, `VauArt`, `MapRenderer2D`) and leaving all existing V0.3 campaign, regional map, and tactical scenes untouched.

## Purpose

Allow direct human A/B playtesting of the **exact same skirmish** (Viriato + 12 Lusitanians in 3 squads of 4 vs 20 Romans in 4 squads of 5 + 1 Ox-Drawn Supply Cart) in two control paradigms:

- **Mode A — Pure Tactical Command** (overhead group selection, positioning, formations, and Tactical Pause).
- **Mode B — Direct Control of Viriato + Tactical Command** (Mount & Blade / Sands of Salzaar / Bad North hybrid: real-time direct combat as Viriato combined with live squad orders and Tactical Pause).

Press **`M`** (or click the top bar toggle) at any moment to switch live between Mode A and Mode B.

## Controls

### Mode B — Direct Control (Viriato) + Tactical Command
| Input | Action |
|---|---|
| `WASD` / Arrows | Responsive movement with obstacle sliding |
| `Shift` (hold) | Sprint (consumes stamina, kicks up dust) |
| `Ctrl` | Quick Dodge step (invulnerability frame + reposition) |
| `Left Click` | Strike — **Falcata** 3-hit combo (3rd hit = heavy guard-breaking cleave) OR **Spear** 56px piercing thrust |
| `Right Click` (hold) | Directional **Caetra** shield block — raise right before impact (`0.24s` window) for a **Perfect Parry** (staggers attacker `1.35s`, golden shockwave, refunds stamina) |
| `Q` | Swap between Falcata and Spear |
| `F` | Throw aimed Javelin toward cursor |
| `E` | Interact with nearby objects: Timber Ambush Trap, Javelin Refill Bundles, Ridge War Brazier (rally), or Roman Supply Cart |
| `1` / `2` / `3` / `4` | Select Lusitanian Squads (`Blades`, `Spears`, `Slingers`, `All`) |
| `Z` / `X` / `C` / `V` | Live Mount & Blade orders: **Follow Viriato** / **Defend at cursor** / **Attack near cursor** / **Retreat** |
| `Tab` | Cycle formation (`Line` / `Wedge` / `Open Skirmish`) |
| `Space` | **Tactical Pause** — pauses combat and unlocks free RTS mouse (Left-drag select, Right-drag position & orientation with live spaced formation preview) |

### Mode A — Pure Tactical Command
| Input | Action |
|---|---|
| `WASD` / Middle-Drag | Pan camera |
| Mouse Wheel | Zoom |
| `Left Click` / Drag | Select Viriato (`0`) or Squads (`1–3`, `4` All) |
| `Right Click` / Drag | Move, Defend, and Orient with live spaced formation slots |
| `Right Click` on Romans | Order selected squads to Attack |
| `V` / `R` | Retreat selected squads |
| `Tab` | Cycle formation |
| `Space` | Toggle Tactical Pause |

### Shared
- `M` — Switch live between Mode A and Mode B
- `N` — Cycle Astra lighting (`Day` / `Rain` / `Night`)
- `F1` — Toggle Controls card

## Architecture (Isolated under `scripts/hybrid/`)

- `scripts/hybrid/hybrid_sim.gd` (`HybridSim`): Fixed-step (`60 Hz`) simulation with direct hero controls (`0.16s` action input buffer, 3-hit Falcata combo, Spear thrust, Caetra Block + Perfect Parry, aimed Javelins, 4 interactive world objects), anti-blob soldier behavior (`23–25 px` personal space, `17.5 px` hard positional depenetration, 1-on-1 duel load-balancing, `0.28s` readable enemy strike wind-up telegraph), and full Mode A & Mode B tactical commands.
- `scripts/hybrid/hybrid_renderer.gd` (`HybridRenderer`): Renders all 33 fighters, ox-cart, and interactive props directly inside Astra's `MapRenderer2D.depth` (shared Y-sort + automatic canopy fading). Zero floating text pills or damage numbers; diegetic combat cues only (weapon arcs, Caetra parry glow, wind-up steel glint, sparks, dust, scars, and a single contextual `[E]` prompt when standing beside an interactable).
- `scripts/hybrid/hybrid_hud.gd` (`HybridHud`): Minimalist HUD (< 7% screen area) with equal Mode A / Mode B start picker, live mode switch, compact Viriato & 3-squad dock, and clean victory/defeat summary.
- `scripts/hybrid/hybrid_main.gd` (`HybridMain`) & `scenes/hybrid_combat.tscn`: Standalone entry scene wiring `MapRenderer2D`, `TacticalCamera2D` (smooth follow + cursor look-ahead in Mode B; free RTS pan in Mode A / Tactical Pause), micro-hitstop, camera punch, and audio.

## Automated Functional Verification (`tools/test_hybrid_combat.gd`)

20/20 functional checks passed (`0` failures, `0` leaked instances at exit):
- Roster & world setup: Viriato + 12 Lusitanians (3 squads) vs 20 Romans (4 squads + Centurion) + Supply Cart + 4 interactive objects.
- Direct control mechanics: WASD + Sprint, Dodge, Falcata 3-hit combo cycling, Spear swap & 56px piercing thrust, Caetra timed Perfect Parry (`1.25s+` stagger), aimed Javelin throw, and Timber Trap / Javelin Refill / War Brazier interactions.
- Anti-blob front lines: `52` live melee clash samples recorded minimum inter-fighter spacing of `16.5 px` with `0` stacking violations (`< 13.5 px`).
- Tactical commands & end states: Selection, formations, attack/defend/retreat orders, live Mode A ↔ Mode B switching, and clean `VICTORY` and `DEFEAT` reachability.

> Note: Automated checks verify functionality and stability only. Evaluating whether Mode A or Mode B is more fun is left strictly to human playtesting.
