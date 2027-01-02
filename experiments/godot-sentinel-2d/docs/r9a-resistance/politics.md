# R9-A: relationships, requests and the resistance

A community is never "ours" by a number on a separate scale. It is what it already was: people who trust or fear, eat or do not, and have so many sons.
R9-A lets them speak, remember an answer, and act. Rules: `resistance.gd` and `warbands.gd`. Every number: `data/campaign/micro.json › resistance`.

## Requests

A request is a fact of the simulation said out loud. If the fact is not there, nobody asks; when it stops being true, the request is over and nobody is
to blame. There are no invented enemies and no rewards from nowhere.

| Asks for | When | Kept by | Lapses after |
| --- | --- | --- | --- |
| Bread | hungry, or under 80% of its winter reserve | giving 6 to 14 rations, at once or in parts | 7 days |
| Men on guard | Rome has announced a levy, a reprisal or an attack, or bandits robbed it in the last 4 days; only where our men are welcome | 3 fit men, or an allied warband, there for 3 nights | 5 days |
| Its captives | the praetor holds some of its men | freeing the last of them | 14 days |
| The bandits | a band that robbed it is still about | beating, frightening or taking in that very band. Buying our own peace is not enough | 10 days |
| Timber | a Roman punishment with more than 6 days to run | 6 loads. The punishment is 6 days shorter | 8 days |
| To be left alone | very afraid, not sworn, and Rome saw us near it yesterday | leaving within a day and staying away for 4 | 4 days |

- At most three are open at once, one to a community, one new one a day, and a community rests four days after each.
  After a no it rests as long as if nobody had answered, so an honest no is never worse than silence. Over a campaign that is about three to six.
- Friends send a messenger. From the others we hear only within 6 km.
- Each has an id (`req_7`), who asks, why (`kind`, and `with` for the band), what counts (`n`, `days`, `got`), when it ends (`until`) and its state. The
  last twelve closed are kept.

### Answers

| Answer | Consequence |
| --- | --- |
| Give our word, and keep it | trust +5, and two favours owed |
| Help without a promise | trust +3, and one favour owed |
| Break our word | trust −10, and everything they owed us is gone |
| Say no | nothing, except −2 from people who swore with us |
| Never answer | −2 |
| The need passes by itself | nothing |

A no is a decent answer. Three men on guard are three men who are not marching; fourteen rations feed the company for three days.
A word can be sent from anywhere; goods must be brought.

## Favours

Only friendly, committed or sworn communities do them, standing in the village, at most one every two days.

| Favour | Costs us | Costs them |
| --- | --- | --- |
| News of the Romans | 1 | nothing: armed parties that really are within 6 km |
| Food, up to 6 | 1 | their own bins, never below the winter reserve |
| Two young men | 2 | two sons, who wait to be recruited |
| Take up arms | 2 | five to twelve sons, one more reason for Rome to suspect them, and some fear |

Asking for more than they owe is possible and costs 8 trust for each point beyond. A friend who is only ever asked stops being one, and then does no favours at
all. At most four favours are owed at a time.

## Allied warbands

One to a community, with its own id, leader, home, men, wounded, dead and bread. `warbands.gd`.

- **People.** Its men come out of the village's young men and return to them if it disbands. The dead do not. It grows by one of its own sons every four days
  at home, up to twelve.
- **Needs.** It takes bread from home for each errand and turns back when it runs out. Marching with us it eats from our stores.
- **Orders,** three days at most: march with us; wait for carts on the road; guard one of the four nearest communities. On guard it turns a patrol away,
  keeps bandits off, stiffens the village against the praetor, and keeps a promise of ours to stand guard.
- **Own mind.** It is not ours: when its village turns from us it goes home. Its wounded mend only at home.
- **Eyes.** What it sees within 2.5 km it sends us word of.
- **Battle.** The nearest one marching with us fights beside us, and its dead are taken off it alone. More than one at a time does not fit the battle.

## Rome

Nothing in R9-A makes Rome act. It gives Rome's existing reasons their due: a warband in a village adds one to what Rome suspects of it, and an attack on a cart is
blamed as before. A punished village frightens the others within 14 km (+4 fear); one that was saved gives them heart (+2 trust, −2 fear). Rome knows only what it saw.

## The network

Nothing is stored. `Resistance.network` reads each known community and gives leader, trade, people, food to spare, militia, guards, warband, stance, what weighs on it, what it
asks, what it owes and what it could do.

| Stance | Means |
| --- | --- |
| lost | submitted, collaborates or was burnt |
| under threat | Rome has announced or begun something against it |
| with us | sworn or committed |
| friendly, undecided, fearful | its posture |

Shown where it was already looked for: one line at the top of *Villages* `[V]` (names up to four, then numbers), one line on each card, and on the village's page the request, its
answers, the favours and the warband. *Journal* `[J]` opens with what is still to be answered or done. Alerts say when somebody asks and when a promise has two days left. The map
draws warbands that are away from home. No new window, no permanent panel.

## Ends of the campaign

Unchanged. More allies are not victory: the campaign still ends by what Rome and the villages do. Holding the valley by diplomacy remains possible, and no battle is forced.
R9-A gives diplomacy costs: bread, men away from the company, and promises that can be broken.

## Later: survivors of the prologue

Nothing was added for them. They have places to go: a warband's `leader` is a name; `Settlements.identity` gives each community its chief; a contact or an informant is a community that sends
word before its posture would allow it (`Resistance._hear`).
