# P0 — Game Designer Diagnosis of V1 (`baa37c3`)

> Passing 31/31 automated tests proves technical stability, **not** fun. This diagnosis evaluates why `baa37c3` felt flat in live playtesting and maps every root cause to concrete V2 design fixes.

## 1. Pacing (*Ritmo*)
- **V1 Failure:** Pressing `Enter` triggered a 14–16 second dead wait while the Roman convoy crawled onto the map (`17.5 px/s`), followed by a single 20-second chaotic furball around Cart I where everything resolved at once.
- **V2 Fix:** Faster initial engagement (~5–6s to first contact), visible Roman scout sight cones building stealth tension before the trap springs, distinct battle phases (*Stalk → Shock & Break → Exploit / Pivot → Fighting Retreat*), and tactical time-pressure clocks (Relief Column ETA in Outpost Raid, Assault Waves in Village Defense).

## 2. Objective Clarity (*Clareza dos Objetivos*)
- **V1 Failure:** Cart guard rules (`guards < 2`) were invisible; carts vanished under clustered sprites; extraction refuges sat off-screen without clear tactical pointers.
- **V2 Fix:** Live compact Objective Tracker panel; explicit world status tags over carts/caches/prisoners (`RAIDABLE!`, `GUARDED (3)`, `BURNING!`); directional edge/objective progress bars and clear visual signposting for all 3 encounter types.

## 3. Order Satisfaction (*Satisfação das Ordens*)
- **V1 Failure:** Issuing an order produced one quiet click and slow drifting. Squads glued to melee could not break away cleanly, and arriving in formation gave zero celebratory feedback.
- **V2 Fix:** Crisp arrival completion ring & chime (`order_done.wav`), short contextual unit barks (`"Shields up!"`, `"Into the woods!"`, `"Break away!"`), active **Disengage (`E`)** to break melee lock with a dust cloud & sprint burst, and Viriato's **Carnyx Rally (`B`)** after the ambush signal.

## 4. Enemy Behavior (*Comportamento dos Inimigos*)
- **V1 Failure:** Romans acted as uniform HP sponges (`march → blob-chase → rout at 44% losses`). They never braced against slingers, never protected officers, and never suffered cascading panic.
- **V2 Fix:** Romans brace into **Shieldwall (`LINE`)** under slinger fire (rewarding flank or Wedge breakers), respect **Centurion/Officer** presence (slaying an officer sends a `-24` morale shock wave), suffer **chain-rout panic** when an adjacent maniple breaks, tire rapidly when fighting uphill or through woods/fords in heavy mail, and pursue cautiously into dense cover.

## 5. Combat Impact (*Impacto dos Ataques*)
- **V1 Failure (Primary Fun Killer):** Zero knockback, zero attack lunge, zero hitstop, zero slash arcs, zero visual/audio distinction between a blocked frontal hit and a lethal flank cleave. Warriors felt like counters losing HP.
- **V2 Fix:** Physical lunge impulses, directional knockback & stagger on hits/charges, micro-hitstop on crits/officer kills, distinct **Shield Block** (metallic clang + golden spark + `"BLOCKED"` feedback telling players to flank!) vs **Flank / Ambush Crit** (heavy cleave arc + bass thump + knockback + morale shock), dust/blood ground scars, and flying death knockback.

## 6. Trap Consequences & Combos (*Consequências das Armadilhas*)
- **V1 Failure:** Traps were quiet stat multipliers with weak visual payoff and one dominant pairing (`Defile Roadblock + High Ridge Perch`).
- **V2 Fix:** Traps visibly shatter enemy cohesion (roadblocks separate vanguard from carts and trigger `trap_snap.wav` + debris burst; False Trails split patrols into isolated kill pockets; Slinger Perches force Romans into slow Shieldwall, opening their backs to a Wedge charge; Escape Ways restore stamina while retreating).

## 7. Emergent Strategy (*Liberdade Estratégica*)
- **V1 Failure:** Formations (`Line / Wedge / Column`) had zero mechanical difference and Fatigue did not exist.
- **V2 Fix:** Full mechanical triangle:
  - **`LINE` (Shield Wall):** `+28%` frontal defense, resists knockback, holds passes/villages, slower.
  - **`WEDGE` (Assault Spearhead):** Heavy **Charge Impact** (`+45%` dmg, knockback, breaks Shieldwalls, `-14` morale shock), burns more stamina, exposed flanks.
  - **`COLUMN` (Loose Skirmish):** `+16%` speed, `-38%` ranged dmg taken, `-35%` fatigue burn — ideal for woods, raiding & kiting.
  - **Fatigue (`0..100`):** Running, melee, uphill, and heavy Roman armor drain stamina (`Fresh → Winded → Exhausted`), making kiting, uphill defense, and fresh reserves genuinely decisive.

## 8. Rewards & Replayability (*Recompensas e Vontade de Repetir*)
- **V1 Failure:** Ended on a single count (`4/6 Provisions`) with anonymous troops and only one scenario.
- **V2 Fix:** 25 **named Lusitanian warriors** with kills, XP, veterancy & battle status; concrete aftermath rewards (**Provisions, Captured Roman Weapons, Recovered Equipment, Freed Prisoners/Villagers, Clan Renown & Roman Heat**) serialized to `EncounterResult2D`; and **3 distinct scenarios** (*Convoy Ambush*, *Village Defense*, *Outpost Raid*) built on one unified simulation.
