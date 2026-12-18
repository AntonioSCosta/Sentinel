# V0.5C — Equites flank trial

Select O Vau — Equites in the Hybrid Combat scenario picker. The legacy O Vau (13 vs 20), Mountain Pass and all campaign encounters remain unaffected; this independent trial adds two detachments of two mounted Romans to the supply column.

- Equites approach via opposite flank waypoints on the existing navigation map. On contact they can build momentum and telegraph a single charge. A charge needs actual forward movement and accessible open ground, has a five-second recovery, and modestly improves the ordinary spear strike.
- Stationary, non-panicking Lusitanian spearmen facing the attack in a defensive LINE formation can repel a charge. An exposed flank does not receive this protection.
- Ridge, ford, dense scrub and narrow trails reduce mounted speed and interrupt the charge. Stakes reduce it further (roughly 44% of ordinary mounted speed in the footprint), without an instant death effect.
- The original 12-frame pixel-art atlas contains eight different jointed leg poses, standing, windup, attack and fallen frames. Its source is `tools/make_equites_atlas.py`. It is a prototype, not final character art.

Playtest: compare plain O Vau against Equites in modes A and B. Use G to wait, X to station the spears in a facing LINE, place stakes before battle (P), observe the charge telegraph, and compare the cavalry threat in the valley with the ridge. Report actual perceived balance and animation readability.

Automated checkpoint: the existing six regression scripts plus `tools/test_equites.gd`; the latter covers valid spawns, distinct flank routes, sprite frame/facing, actual movement, simulated charge windup and impact, counter, rough terrain and stakes. Full visual playtest remains a human acceptance gate.
