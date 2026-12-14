# SENTINEL: Eagles' Road — Open World V1 (Godot 2D)

One region of the Montes Hermínios, 147 BC. Viriato's company (Viriato and 12 warriors) moves freely through a world
that runs on its own: Roman patrols on their routes, supply convoys feeding two forts, three villages and a castro
that produce, go hungry, fear and trust. There is no mission list. What happens comes out of the simulation.

**Art is provisional.** The map is flat tiles drawn in code, with no assets. Astra owns the final art direction and
replaces `scripts/view/`, not the simulation. **Combat is not here.** Contact freezes a versioned request for
Antigravity's tactical battle. In this build a clearly labelled *test adapter* resolves it.

## Play

- Windows: `Play-Sentinel-World.bat`. Linux/macOS: `./play.sh`. Both look for `godot` on PATH or in `GODOT`.
- Or open `project.godot` in Godot 4.7 and press F5.
- Options after `--`: `--seed=147`, `--lang=pt-PT`.

| Input | Action |
|---|---|
| Left click on the map | March there; on a village, fort or refuge it also selects the place |
| Left click on a Roman party seen in the last hour | Follow it (contact gives you the initiative) |
| Right click | Halt |
| Space · 1 · 2 · 3 | Pause · slow · normal · fast |
| R · A | Rest (heals) · lie in ambush beside a road, in cover |
| Tab | The company: health, morale, trait, kit, groups, the fallen |
| F5 · F9 | Save · load (`user://sentinel_world.save`) |
| L | English / Português |

At a village, the side panel offers recruiting, buying, selling and giving food. Near a fort it offers scouting.

## Layout

```
data/            world_rules.json (all tuning), region.json (map), strings.json (en, pt-PT),
                 campaign_rules.json (GENERATED from src/campaign by tools/export-world-rules.mjs: do not edit)
scripts/sim/     the simulation: pure, deterministic, no Nodes (ADR-0001)
scripts/view/    provisional presentation: map_view, hud, main, shot_tour
contracts/       encounter_request.v1.md, encounter_result.v1.md, samples/
tests/           headless suite
tools/           build_region.py (map source → region.json)
```

The simulation runs in fixed 0.25-hour ticks, with one mulberry32 stream saved in the state. The same seed and the
same orders give the same world. The rules come from the JS campaign in `src/campaign/`: postures, the recruit
rule, levy, the death toll on trust, Rome's attention bands and the calendar. They are exported to JSON rather than
rewritten, and the RNG is checked bit-for-bit against the JS one.

## Tests

```sh
godot --headless --path experiments/godot-sentinel-world -s tests/run_tests.gd   # 24 tests
node tools/export-world-rules.mjs --check                                         # also run by npm test
```

The tests cover:

- RNG parity and determinism;
- posture and recruit rules;
- the encounter contract: freezing, validation, conservation, no double application and withdrawal;
- save and load: round trip, identical continuation, and a pending encounter applied once across a reload;
- the ten-step acceptance flow;
- the village-threat divergence: ignoring a punishment raid against defending the village.

## Screenshots

Run `godot --path . -- --shots=DIR --seed=147`. It plays a fixed tour through the real UI and saves one PNG per step.
For the encounter shot the tour moves the company next to a convoy; that one step is scripted.

## Connecting the real battle

Implement `TacticalProvider` (`scripts/sim/tactical_provider.gd`): `resolve(request) -> result` on the v1 contracts,
with `info().is_test_adapter = false`. Pass it to `Commands.fight` instead of `TestTacticalAdapter`, in `main.gd`.
The world validates and applies the result once.

## Not in V1 (by design)

Not in V1: diplomacy, more regions, a wider economy, real combat, final art and audio.
