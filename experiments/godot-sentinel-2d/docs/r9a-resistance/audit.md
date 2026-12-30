# R9-A: architecture audit

What already existed before R9-A, what it was reused for, and what was missing. Files are in `scripts/campaign/sim/`.

## What was there

| System | Where | State it owns | Used by R9-A as |
| --- | --- | --- | --- |
| Communities | `settlements.gd` | `trust`, `fear`, `posture` (hostile to committed, with hysteresis), `families`, `food`, `volunteers`, `away`, `situation` | the only measure of a relationship. R9-A adds no second one |
| Leaders and trades | `campaign_rules.json › communities.identity`, `world_rules.json` | chief's name and temper, office, youth rate, winter reserve | who speaks, and what the village lives from |
| Recruitment | `Settlements.recruit_limit`, `Commands.recruit` | `away`: young men who are gone, for good or for now | the one book of people. A warband's men are entered in it |
| Food | daily production and reserve in `settlements.gd`; the company's in `company.gd` | `food`, `hungry` | the need for bread, and the ceiling on what can be asked for |
| Garrisons and militia | `garrison.gd` | who is posted where, what a garrison is worth against a raid | how a promise to stand guard is kept |
| Merchants and trade | `trade.gd` | purses, stocks, prices | untouched. Bread and timber for a request can come from a market |
| Roman retaliation | `war.gd` (levies, reprisals, `suspect`), `rome.gd` (raids, the praetor, captives) | what Rome suspects and has announced | the threats a village names, and where a new warband leaves its mark |
| Bandits | `outlaws.gd` | bands, whom each robbed | "the bandits who robbed us", one named band |
| Pacts | `war.gd › pacts` | the three oaths and what each brings | unchanged. An oath opens favours like a committed posture does |
| Penedo's twelve | `war.gd › war.band` | one nameless group of twelve, from nowhere | replaced by `warbands.gd` |
| End of the campaign | `war.gd › _end` | held, starved, broken, partial, submitted, lost, fell, taken | unchanged |
| Memory | `chronicle.gd`, journal, alerts | up to 240 entries | requests, promises and favours are entries like any other |
| Saves | `save_game.gd` | one dictionary | two optional fields: `resist`, `warbands` |

## What was wrong

1. **Repetition won the war.** A script that did nothing but work for the villages, every day, held the valley in 5 campaigns of 6. The same work was
   worth the same trust for ever. Now each day of work for one village is worth less if the last was less than five days ago; a hungry or punished
   village never tires of it. The same script now wins none of 5. Talking, giving, trading and swearing are untouched.
2. **Penedo's twelve came from nowhere.** Nobody left the village, nobody died for good, and they were rebuilt by the next oath. They are now sons of
   Penedo, counted out of its young men and never given back once dead.
3. **The dead came back as young men.** Two places gave a village a new recruit for one who had died: a recruit killed with us, and a villager killed
   while still counted as a volunteer. Both are corrected.
4. **Relations had no memory of a word.** Trust moved, but nobody ever asked for anything, so nothing could be promised, kept or broken.

Passive waiting did not win before and does not now (see the playstyles in the [README](README.md)).

## What still names the three villages

R9-A's own rules (`resistance.gd`, `warbands.gd`) name none, except to read campaigns saved before it. These older parts still do:

| Where | Why it stays |
| --- | --- |
| `War.IDS`, the oaths, the campaign's opening | R2's scenario is about Ribeira, Vau and Penedo. With no such scenario (`War.on` is false) R9-A works alone, as the tests do with 24 communities |
| `rules.war.road_post` | the spot where a warband waits for carts. Without it, that order is not offered |
| `sim_context.gd › start_known`, `outlaws.gd` lair check, `war_strip.gd` | the small valley's start |
