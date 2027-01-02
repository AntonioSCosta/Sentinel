# R10-A.4: horse

## What it does

`equites` (Roman) and `ginete` (Lusitanian) use the cavalry the engine already had. There is no second combat system. What is new:

- **Two bodies.** The horse has its own strength and its own breath. A blow or a missile hits one or the other.
- **Losing the horse.** When it dies the rider is thrown, hurt and stunned, and goes on fighting on foot. He is the same man: same number, same band, same line in the final roll. When the rider dies the horse runs off.
- **Charge, ride clear, come again.** After a few seconds at blows a band rides out about 190 px, recovers its breath and returns to the same enemy.
- **Breath.** Galloping spends it, bad ground spends it faster. A blown horse neither charges nor gallops.
- **Ground.** Woods, slopes and rock slow a horse and stop a charge. Lusitanian horses lose 45 % less of their speed there.
- **A line in order holds.** A charge into the front of men who keep their places does less than half of what it does to men in no order.

`roll()` gives each rider's fate and his horse's: kept, killed or ran loose.

## Limits

- Cavalry fights are slow to decide: in three test battles of 60 people, one minute each, there were 20 to 43 charges, 5 dead and one horse killed in each.
- A riderless horse disappears at once. Nobody can remount, and no horse is carried back to a campaign.
- Viriato fights on foot.

## Temporary artwork

There is **one** horseman drawing in the project: the 12-frame Roman prototype sheet from V0.5C (`assets/vau/equites.png`). In the lab:

- the Lusitanian horseman is that same drawing with a green tint (`HORSE_TINT` in `hybrid_renderer.gd`), Roman shield and crest included;
- the dead horse is cut out of its last frame, so a piece of the rider's shape remains;
- a rider on foot uses the existing legionary or spearman.

## What has to be drawn

Same format as the sheet in use: PNG with alpha, one row, 12 cells of 72×56 px, facing right, feet on the same line (25 px below the centre of the cell), no shadow, nearest-neighbour pixels, same palette and light as `assets/vau/people32.png`.

Frames: 0–7 gallop (a full stride), 8 standing, 9 spear drawn back, 10 spear thrust, 11 horse and rider fallen.

| # | File | What | Notes |
|---|---|---|---|
| 1 | `ginete.png` | Lusitanian horseman | Small round concave shield (caetra), javelins in the shield hand, spear. Linen corselet or plain tunic, bare head or sinew or leather cap. No saddle with a frame and **no stirrups**. Small, light horse. |
| 2 | `equites.png` (new) | Roman horseman of about 150 BC | Mail or bronze, round cavalry shield, bronze helmet, spear. No stirrups. Must be told from 1 by outline alone at 32 px. |
| 3 | `horse_fallen.png` | Dead horse without a rider, 2 coats | One cell each. Replaces the cut-out. |
| 4 | `horse_loose.png` | Riderless horse running, 8 frames + standing | Only needed when loose horses stay on the field. |
| 5 | `ginete.png`, second row | Throwing from the saddle: 2 frames | Today the thrust frames are used for the javelin. |

Optional after that: four looks per side, as the men on foot have. Order of value: 1, 3, 2, 5, 4.
