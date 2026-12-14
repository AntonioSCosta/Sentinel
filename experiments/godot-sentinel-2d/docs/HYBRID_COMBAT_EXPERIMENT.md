# SENTINEL — Hybrid Combat V2 ("Wolf Guerrilla")

Isolated V2 evolution of `experiment/sentinel-2d-hybrid-combat`, built on a dedicated branch (`experiment/sentinel-2d-hybrid-combat-v2`) without touching `main`, Astra's base O Vau assets (`assets/vau/`), or the V0.3 open-world campaign scenes.

## What Changed in V2

### 1. Silent-Text Diegetic Order Feedback (Visual + Audio)
- Added structured `order_issued` event payloads (`kind`, `pos`, `heading`, `origins`, `slots`, `squad_ids`) and per-soldier acknowledgment rings (`order_ack_t`) in `scripts/hybrid/hybrid_sim.gd`.
- Rendered crisp, high-contrast ground/overlay confirmations with dark underlays (so they stay readable even inside forest shade) in `scripts/hybrid/hybrid_renderer.gd`:
  - **Move**: shrinking bone ring + forward ground chevron + fading dotted trajectory.
  - **Attack**: converging crimson ring + crossed-blade `X` + war horn (`horn.wav`).
  - **Defend / Hold**: weathered-bronze facing bracket + 3 forward guard ticks + crisp confirmation tap (`order_done.wav`).
  - **Retreat**: pale-iron double-chevron (`<<`) at the withdrawal cairn + disengage whistle (`disengage.wav`).
  - **Follow**: contracting bone-white tether snapping to Viriato's feet.
  - **Formation Change**: `0.85s` flashing ghost slot rings around the squad showing the new shape.
  - **Interact / Trap**: radial ember/stone confirmation ring + ultra-minimal `[E]` + vector glyph (zero prose sentences).

### 2. Expressive Procedural Combat Animations & Feel
Layered reversible procedural posture transforms (lean/skew, squash/stretch, recoil, collapse) onto Astra's 32px sprites without altering the base sheets:
- **Coiled Ready Stance**: fighters near enemies crouch slightly and lean forward with rhythmic combat tension.
- **Telegraphed Wind-Up & Stronger Weapon Contrast**: backward coil + cold-steel glint; **Falcata** delivers a wider/heavier cleave (3rd combo hit breaks guard); **Spear** lunges farther (`58 px` Viriato / `40 px` Lanceiros) with linear stretch and armor-piercing pushback.
- **Readable Hit Reacts & Block Brace**: directional torso whip (`hit_recoil_t`), low planted Caetra/Scutum brace (`block_recoil_t`), and sharper Perfect Parry (`0.065s` hitstop, `1.50s` attacker stagger, parry snap flash).
- **Physical Death Collapse (`death_t = 0.30s`)**: directional tumble and bounce onto the earth before settling into `FRAME_FALLEN` with a dark blood pool.
- **Wavering, Panic Flight & Disciplined Retreat**: trembling posture when wavering, frantic hunched sprint with dust puffs when panicking, and disciplined crouched run on tactical retreat.

### 3. Systemic Morale & Breaking
- Individual + squad morale responds visibly to **isolation/encirclement**, **flank & ambush strikes**, **heavy casualties**, **Centurion death** (`-32` morale shockwave), and **trap impacts**.
- **Steady -> Wavering -> Panicking**: wavering soldiers show fractured ash-amber ground arcs, hesitate, and strike slower; panicking Romans **drop their shields on the ground** (`shield_drop`), break formation, trigger contagion shock in nearby comrades, and flee along navigable A* paths toward the map exit.

### 4. Guerrilla Traps & Battlefield Terrain
- **Timber Avalanche (`log_trap`)** above the gorge defile + **NEW Granite Boulder Avalanche (`rock_trap`)** perched on the east ridge above the river ford (`44 dmg`, `1.95s` stagger, `-28` morale shock, permanent rubble).
- **Ambush Cover Groves**: Lusitanians stationary/quiet in thickets become **Concealed** (dark slate-cloak silhouette, invisible beyond `58 px`), empowering their opening blow with an **Ambush First-Strike** (`+40%` damage, `-18` morale shock, arterial slash FX).
- **Prepared Withdrawal Cairn (`withdrawal_cairn`)**: western trailhead where retreating Lusitanians extract safely; seizing the Supply Cart and extracting remaining warriors wins cleanly as a guerrilla raid.
- **Real Terrain Advantage**: High ground (`+25%` ranged power/range, `+15%` downhill melee); river ford slows heavy Roman Legionaries (`0.68x` speed with water splashes).
- Mode A squads can also trigger traps directly with `[E]` when positioned beside them.

### 5. Darker, Harder "Wolf" Art Direction & Icon-First HUD
- Added reversible full-screen post-grade shader `scripts/hybrid/wolf_atmosphere.gdshader` (`CanvasLayer` layer 5): selectively desaturates storybook yellow-greens while preserving crimson/steel/ember accents, shifts shadows into cold slate/iron, drifts low mountain mist across the gorge, and defaults to **Overcast Mist** (`N` cycles `Mist` -> `Rain` -> `Night`).
- Stripped HUD prose (`scripts/hybrid/hybrid_hud.gd`): removed bottom tutorial sentences and verbose pause banners; Viriato's dock uses custom-drawn **Falcata/Spear silhouettes**, **Javelin tally bars (`|||||`)**, concealment/high-ground pips, and austere iron-and-bone squad tiles with morale hairlines.

## Visual Regression Fix (Post-Playtest)
- **Root cause identified & fixed:** `assets/vau/shadow.png` is a `128x64` environmental shadow sprite that had been attached at `scale = 1.0..2.3` underneath every soldier, cart, and prop (creating dark circular blotches across the terrain in both V1 and initial V2, worsened by V2's heavier darkening shader).
- **Removed:** All permanent circular shadow sprites under soldiers/props/cart; all permanent unit rings/halos (Viriato foot ring, concealment rings, wavering arcs, object/cart rings, circular ground scars/shield discs, and giant expanding rings on morale break or traps).
- **Preserved & refined:** Natural Astra environmental shadows (`MapRenderer2D` trees, cliffs, huts untouched); discreet thin selection foot-bars only in Mode A / Tactical Pause (and brief `0.42s` fade bar on squad select/order in Mode B); brief, thin, understated temporary order confirmations; and a much lighter, natural atmospheric color grade in `wolf_atmosphere.gdshader` without heavy smog/vignette overlays.

## Automated Verification (`tools/test_hybrid_combat.gd`)

**26/26 functional checks passed** (`0` failures, `0` leaked ObjectDB instances):
- All 7 diegetic order feedback signals + squad acknowledgment pulses.
- Direct WASD/Sprint/Dodge, Falcata 3-hit combo, Spear 58px thrust, Caetra Perfect Parry, Javelin throw.
- Timber Trap, Boulder Avalanche Trap, Javelin Refill, Ridge War Brazier, Mode A squad trap trigger.
- Ambush cover concealment & Ambush First-Strike, High Ground & River Ford flags, Withdrawal Cairn extraction.
- Centurion death shock -> panic + dropped Roman shields + physical `0.30s` death collapse.
- Live melee anti-blob spacing (`34` clash samples, minimum distance `16.4 px`, `0` violations `< 13.5 px`).
- Live Mode A <-> Mode B switching, plus clean `VICTORY` and `DEFEAT` reachability.

## Honest Assessment — What Works vs What Remains Weak

### Working well
- **Atmosphere & tone shift:** The reversible Wolf post-grade + Mist/Rain/Night moods immediately strip the bright storybook look without breaking Astra's sprites.
- **Silent-text order clarity:** Rendering order glyphs above canopy shadows with dark underlays makes Move, Hold, Attack, Retreat, Follow, and Formation changes legible at a glance without UI noise.
- **Direct + Tactical rhythm:** Procedural anticipation/recoil, hitstop, Perfect Parry stagger, and anti-blob spacing make 1v1 and small-group skirmishes markedly livelier than V1.
- **Guerrilla traps & morale cascades:** Combining a boulder drop at the ford with a flank ambush or Centurion kill produces visible Roman panic and dropped shields.

### Still weak / needs further iteration
- **Base sprite animation ceiling:** Procedural skew/scale/tumble improves expressiveness a lot, but Astra's sheet still has only 1 wind-up frame and 1 extended strike frame — dedicated multi-frame parry, shield-wall lock, and prone death frames would elevate combat feel much further.
- **Audio richness:** Existing 14 WAV cues work cleanly, but distinct layered sounds for boulder rumble, footsteps in water, shield-wood splinter, and wolf-horn squad acknowledgments would deepen immersion.
- **Direct melee depth:** Viriato's Falcata/Spear feel good against 1–3 Romans, but lacks directional feints, shield-bash / kick to crack stubborn Legionary fronts, or stamina-exhaustion punish states.
- **AI ambush counter-play:** Romans react to visible flanks and panic convincingly, yet they do not yet form a deliberate testudo/turtle under slinger fire or send scouts systematically into suspected groves.
- **Single-map scope:** Still tested solely on O Vau's gorge layout; ambush geometry and boulder/log trap variety should be validated on a second terrain layout before locking into campaign integration.
