# R10-A.3: why a Roman line wins in the open, and how it is beaten

No side has a bonus. The engine reads `data/doctrine.json`, which has one entry for each **kind** of man: how much order he can keep in a line, how much of it bad ground takes away, his pace, what his kit weighs, what he throws. The former faction-wide numbers (stamina, time between blows, pace, damage) are gone from the lab's copy.

## The rules a player can see and answer

| Rule | What it gives | What takes it away |
|---|---|---|
| Order in the line | A man with his neighbours in their places is better covered and holds his nerve. A legionary can keep all of it, a spearman about half, a swordsman a third. | Running, woods, slopes, rock, and men falling beside him. Legionaries lose all they have on broken ground; light men lose much less. |
| Facing | The line covers its front. | An enemy who comes from the side: the men who turn to meet him leave the line. |
| Relief | A tired legionary in the front rank changes places with the man behind. | A line one rank deep, or a line that has lost its order. |
| Missiles before contact | Legionaries throw two pila, swordsmen two javelins, spearmen one, then close. | Trees take 45 % off a missile; loose order makes men harder to hit. |
| Weight and pace | Heavier kit protects more. | It tires sooner, most of all on broken ground. Light men choose when to fight and when to leave. |
| A death | It shakes a band by the share of it that man was. | |

## Equal numbers on four fields

`tools/test_doctrine.gd --on=…`; the same armies, we attack front to front, except "flank", where half of ours waits out on the wings and comes in from the side once the fight has begun. Nobody is a veteran, an officer or Viriato. Average of the men still standing and not running at the end: when one side had half of what the other had, or after 80 seconds.

| Field | 40 a side: Romans, ours | 100 a side | 250 a side |
|---|---|---|---|
| Open | **35**, 15 | **87**, 45 | **170**, 109 |
| Rocky | 17, 18 | 31, **75** | 77, **200** |
| Woods | 6, **29** | 23, **73** | 74, **215** |
| Open, attacked from the sides | 17, **33** | 52, **64** | 150, 147 |

Three battles for each figure at 40 and 100 (two in the woods), two at 250. All rows, with dead, fled and order: [equal-battles-r10a5.txt](measured/equal-battles-r10a5.txt).

**What it does now.** In the open the Romans come out ahead at every size. In the woods they lose at every size, among rocks from a hundred a side. Going round them takes that advantage away, and at forty or a hundred beats them.

**What it does not do.** In the open, large battles are not over after 80 seconds: the Romans are well ahead, not victorious. At 250 a side an attack from the sides only makes it even. At forty a side rocky ground is even. Few battles were run: read these as a direction, not as percentages. Everybody fights with one plain order to attack; nobody picks his ground or his moment.

## What was wrong before R10-A.5

Roman bands of twenty used to win everywhere. Each cause was found by measuring, and none was mended with a bonus for a side.

| Cause | What was done |
|---|---|
| The help of the men beside you counted in full among trees, and in a large band everybody has somebody beside him | It depends on the ground, as order does |
| Whole bands ran with nearly all their men steady, when one counter ran out | A band breaks when a third of its men are shaken or gone |
| Men walked through the enemy line to reach somebody less busy behind it; the lines turned into one heap | Each fights the man in front of him. At a hundred a side, 39 % of our men at blows now have enemies before and behind them, not 58 % |
| Half a line was worth half a line, so the Romans kept most of their protection among rocks | A wall of shields protects from 35 % of it upwards, and fully at 85 % |
| For each man who fell, everybody behind him moved one place sideways | The man behind steps up |

## What the sources say

| In the lab | Source |
|---|---|
| Two pila, large shield, Spanish sword and helmet for the legionary; sword, javelins and a small round shield for the veles | Polybius 6.22–23 ([translation, UMass Lowell](https://faculty.uml.edu/ethan_spanier/Teaching/documents/CP13.3PolybiusRomanMilitary.pdf), [Latin Library](http://www.thelatinlibrary.com/historians/polybius/polybius5.html)) |
| A Roman needs room around him because he fights as an individual and turns | Polybius 18.30 ([Fordham](https://sourcebooks.web.fordham.edu/ancient/polybius-maniple.asp)). Translations differ on the exact interval. |
| Lusitanians light, quick and good at ambush; small concave shield; several javelins each; mostly linen corselets | Strabo 3.3.6 ([text](https://www.maryjones.us/ctexts/classical_strabo_3_3.html)) |
| Javelins thrown far and with effect | Diodorus 5.34 ([Harland](https://www.philipharland.com)) |
| Viriathus avoids battle on Roman terms, harasses with fast horse, and the Romans cannot keep up because of their armour, the roads they do not know and weaker horses; Vetilius is caught in an ambush among thickets | Appian, *Iberica* 6.60–63 ([Livius](https://www.livius.org/sources/content/appian/appian-the-spanish-wars/)) |

Strabo and Diodorus were read in excerpts found by search, not in full. Appian was read on Livius.

## What is ours and not theirs

- Every number in `doctrine.json`, and every distance in pixels.
- Relief of the front rank man by man. That Romans relieved tired troops is well attested; how it was done in the press is debated, and this is only a model that can be played.
- Spearmen keeping more order than swordsmen. Strabo even calls the Lusitanians orderly in manoeuvre, so their low drill in a fixed line is a choice about **how** they fought, and it is the first number to question.
- The word "century" on the lab's Roman bands, whatever their size.
