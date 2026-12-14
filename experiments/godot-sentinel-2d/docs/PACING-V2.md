# Campaign pacing — World Experience V2

Measured with `tools/pacing_report.gd` (8 seeds × 30 days of campaign, test adapter for battles):

```sh
godot --headless --path . --script res://tools/pacing_report.gd -- --days=30 --seeds=8
```

Raw output: `production/qa/evidence/world-experience-v2/pacing_before_f98276f.txt` (V0.3, commit `f98276f`) and
`pacing_after_v2.txt` (this branch). The scripted players are crude. The numbers show tendencies, not fun.

| Player | What it does |
|---|---|
| idle | Rests where it starts for 30 days. |
| careful | Tours vau → ribeira → souto → penedo, buys a week of food, recruits 2 per visit. Fights only to take a column or defend a village when not outnumbered; withdraws from open-field meetings. Added in V2. |
| roamer | Same tour; fights everything it can beat (ours ≥ theirs). |

## Travel and food (unchanged)

start→vau 1.3 h, vau→ribeira 3.2 h, ribeira→souto 4.6 h, souto→penedo 2.4 h, vau→penedo 6.0 h, vau→Castellum Aquae
3.3 h. Base speed 4 km/h. 13 men eat 2.5 food a day. The valley is crossed in half a day: travel speed was not the
problem and was not changed.

## Before → after (means over 8 seeds)

| Measure | idle before | idle V2 | careful V2 | roamer before | roamer V2 |
|---|---|---|---|---|---|
| Encounters | 0 | 0 | 47.5 (40 of them withdrawals) | **124.9** (42–256) | 34.6 (30–39) |
| Won | 0 | 0 | 7.4 | 28.2 | 32.5 |
| Dead | 0 | 0 | 3.0 | 23.1 | 13.0 |
| Men at day 30 | 12.9 | 12.9 | 41.4 | 17.0 (2–53) | 42.0 (32–57) |
| Threats to villages | 0 | 6.0 | 7.1 | 7.0 | 10.0 |
| Raids carried out | 0 | 6.0 | 3.1 | 5.6 | 6.0 |
| Longest quiet stretch | **317 h** | 48 h | 24 h | 23 h | 31 h |
| Praetor out (seeds) | 0/8 | 0/8 | 2/8 | 8/8 | 8/8 |
| Days in *castigo* or worse | — | 0 | 7.8 | — | 28.8 |
| Hungry days | 4.1 | 4.1 | 1.1 | 6.1 | 3.4 |

Targets from the spec: passive ≤ 48 h quiet and ≥ 2 threats (met: 48 h, 6 threats). Careful 15–45 encounters and
praetor in at most half the seeds (praetor met: 2/8; encounters 47.5, just over, see below). Aggressive: praetor
expected (8/8).

## What was wrong and what changed

1. **Pursuit loop.** Before V2, 301 of the roamer's encounters (8 seeds) were the praetor or a patrol re-contacting
   as soon as the 6 h cooldown ended. Now a party breaks contact after an encounter and goes home, cannot spot the
   company during the cooldown (12 h), and the praetor's sortie ends after 6 days with 15 attention relief and 8
   days' rest.
2. **Being seen was punished like fighting.** Two attention per sighting every 12 h pushed any player who moved into
   *castigo*. Sightings now stop at 40 (`rome.sighting_cap`, under *castigo* at 50). Deeds still go past it.
   Attention also fades by 6 % a day, plus 4 more on a day without a sighting: lying low pays.
3. **Call-for-help storm.** A weak patrol that saw the company called every patrol within 9 km on *every tick*
   (73 investigations a seed). Now it calls only on a new sighting, only from *vigilância* up, within 6 km.
4. **The idle world was silent.** Nothing happened to a resting band for 13 days. Now Rome collects tribute from
   the villages on its own (each fort every 10 days, from day 2 or 6), traces are left on the map, and friendly
   settlements within 12 km send a messenger whose chance grows each silent day.
5. **Noise.** One campfire per patrol per night (it was one per waypoint, 265 a seed), no repeated rumour while the
   band remembers it, and no fight with an empty convoy going home.

## Known limits

- The careful player's 40 withdrawals come from patrols whose rounds cross the villages it tours. The script cannot
  see them coming; a player sees them on the map (and, in V2, knows their rounds from rumours and ashes) and can go
  around. Not tuned further so as not to empty the roads.
- The idle player still runs out of food around day 7 (unchanged): resting forever is not free.
- These are scripted players and the test adapter, not the real battle. Real fights take longer and cost more.
  A human playtest is the next check.
