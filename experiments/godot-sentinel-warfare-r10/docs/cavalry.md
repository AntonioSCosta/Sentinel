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

- Cavalry fights are slow to decide: in three test battles of 60 people, one minute each, there were 22 to 37 charges, 2 to 4 dead and one or two horses killed in each.
- A riderless horse disappears at once. Nobody can remount, and no horse is carried back to a campaign.
- Viriato fights on foot.

## Temporary artwork

There is **one** horseman drawing in the project: the 12-frame Roman prototype sheet from V0.5C (`assets/vau/equites.png`). In the lab:

- the Lusitanian horseman is that same drawing with a green tint (`HORSE_TINT` in `hybrid_renderer.gd`), Roman shield and crest included;
- the dead horse is cut out of its last frame, so a piece of the rider's shape remains;
- a rider on foot uses the existing legionary or spearman.

## What has to be drawn

[cavalry-assets.md](cavalry-assets.md) has files, sizes, frames, timing and annotated pictures for the art team.
