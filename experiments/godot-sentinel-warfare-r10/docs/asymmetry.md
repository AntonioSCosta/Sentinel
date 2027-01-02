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

`tools/test_doctrine.gd --on=…`; the same armies, we attack front to front, except "flank", where half of ours waits out on the wings and comes in from the side once the fight has begun. A side is beaten when two thirds of it are dead **or have fled**, so it can lose with fewer dead. Battles undecided after 80 seconds count for neither.

| Field | A side | Battles | Romans win | We win | Undecided | Roman dead | Our dead | Roman order in the fight |
|---|---|---|---|---|---|---|---|---|
| Open | 40 | 6 | 4 | 0 | 2 | 4 | 56 | 0.66 |
| Woods | 40 | 6 | 0 | 5 | 1 | 9 | 24 | 0.34 |
| Rocky | 40 | 6 | 0 | 4 | 2 | 25 | 42 | 0.48 |
| Open, attacked from the sides | 40 | 6 | 0 | 1 | 5 | 59 | 40 | 0.74 |
| Open | 100 | 3 | 2 | 0 | 1 | 9 | 67 | 0.74 |
| Woods | 100 | 3 | 1 | 1 | 1 | 16 | 63 | 0.42 |
| Rocky | 100 | 3 | 3 | 0 | 0 | 10 | 75 | 0.58 |
| Open, attacked from the sides | 100 | 3 | 2 | 0 | 1 | 33 | 60 | 0.63 |

**At forty a side it does what was wanted.** The legion wins in the open and loses almost nobody doing it; in the woods and among rocks it loses; attacked from the sides in the open it loses more men than we do.

**At a hundred a side the Romans are too strong.** The woods only make it even, rocky ground is theirs, and an attack from the sides costs them more but does not beat them. The likely reason, not tested, is that in a large band the men behind steady the rest, and broken ground does not yet take that away. This is the first thing to balance, after somebody has played it.

Few seeds were run: read these as a direction, not as percentages. All these battles are fought with one plain order to attack; nobody picks his ground or his moment.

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
