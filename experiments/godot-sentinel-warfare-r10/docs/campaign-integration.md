# From this lab to the campaign: a specification

**Nothing here is built.** It answers one piece of feedback: Vetilius and his men are too easy to beat. It changes no production number.

## The problem

Today Vetilius has 24 to 48 men (`micro.json`, `war.vetilius_*`), and the company meets him with whoever it has. Making his army bigger on its own would only punish the player. A battle of hundreds has to be **something the player has raised an army for**, and Vetilius has to be out of reach until then.

## How a player gets to a large battle

Each step uses something the campaign already has. What is missing is the last column.

| Step | What raises it | Already there | Missing |
|---|---|---|---|
| Recruits | Trust in each village, its young men | `settlements.gd` (youth, posture, recruit) | Nothing |
| Arms | Smiths, spoils, trade | `company.gd`, `spoils.gd`, `trade.gd` | Arms for men who are not in the company |
| Training | Days, teachers, battles | `training`, `xp` | A drill for a whole band, which feeds `drill` in `doctrine.json` |
| Ties | Requests, promises, what is owed | `resistance.gd` (R9-A) | Nothing |
| Allied warbands | A community that trusts us | `warbands.gd` (R9-A, up to 12 men, sons of their village) | More than one village's worth in one battle |
| Regional muster | Several communities at once, for a set number of days | Stages up to `confederation` in `war.gd` | **The muster itself**: a place, a day, who comes, how long they stay |
| Food and roads | Stores, convoys taken, cut or lost | `logistics`, `trade.gd` | What an army of 150 eats in a day, and men going home when it runs out |

## Proposed size of a battle, by stage

Starting points to be tested, not results. Both sides counted.

| Stage | Our side | Romans | How it is met |
|---|---|---|---|
| band | 10–15 | 8–15 | convoys and patrols, as today |
| shelter, network | 15–35 | 20–40 | forts, punitive columns; Vetilius only avoided or delayed |
| resistance | 40–80 | 50–100 | with two or three warbands; an ambush is the way |
| confederation | 80–150 | 100–200 | the muster; Vetilius's whole column |

Two rules keep this honest. **Vetilius in the field is always stronger than an unprepared company**, and the player is told so before contact. **What the player did before shows in his army**: food cut, convoys lost and villages that refused him already take men from him in `war.gd`, and should go on doing so at the larger size.

An ambush in thickets is what Appian describes, so the decisive battle should be won by choosing the ground. The lab agrees at forty a side: the Roman line wins in the open and loses in the woods. At a hundred a side the woods only make it even, which has to be balanced before this is built.

## What the request and the result need

`sentinel.encounter.request` and `.result` v1 stay as they are; everything below is an optional field, so old saves and providers keep working.

- **Request, `levies`**: groups by origin, not hundreds of named men: `{home, kind, count, training, arms, fed}`. Company men stay named, as today.
- **Request, `large`**: lets the provider use this engine's turns, grid and large fields.
- **Result, `levies`**: for each group `{home, standing, wounded, dead, fled}`. `HybridSim.roll()` gives one line per man; the adapter adds them up. The dead leave their village for good, which is already how `warbands.gd` works.
- **Result, `horses`**: only when the campaign has horses. Until then the field is left out.
- Once applied, the same encounter id changes nothing (as now).

## Where it touches other work

- **R9-A politics**: a muster is asked for through `resistance.gd` and paid with `owed` and trust. It adds no second diplomacy.
- **Antigravity's R7 world**: the battlefield's family (open, woodland, rocky) comes from the ground of the encounter through the map bridge, never from map coordinates. The lab takes a family and a seed and nothing else, so it does not depend on which map is used.
- **Saves**: a muster is optional state, like `state.war` and `state.resist`.

## Order of work

1. Move the engine's fixes (numbers, grids, turns, line width) into production behind the existing regression suites, with battles of today's size giving the same results or an explained difference.
2. Deployment by drawing a line, for today's battles too.
3. Doctrine by kind of man, then balance the existing battles again.
4. The muster, `levies` in the contract, and Vetilius's new size. These three only together.
5. Horse, once there is artwork and the campaign has a use for it.

Step 1 is the only one that is pure engineering. Each of the others changes how the game plays and needs the owner's yes.
