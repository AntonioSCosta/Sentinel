# G1.5b O Vau convoy handoff

## Play the raid

Serve the repository root and open `tactical-proto.html?map=vau&op=comboio&seed=2`. O Vau uses the 240 × 180 m field, 66 Romans and 35 Lusitanians. Place your groups and start the battle. Select a visible cart or loose bundle in the field to open its actions. A warrior group can immobilise a cart. An available group can capture or destroy a bundle from a stopped cart, or take it from the ground. A group carries one bundle and moves at 75% of its normal speed until it drops the load or withdraws.

Use R to withdraw the selected groups or the band withdrawal button to order all active groups out. Cargo is secured only when its carrier physically crosses an authorised exit in good order. Waiting has no time penalty. Empty or delivered carts leave fewer objectives, and the raid ends when the band has withdrawn or has no active group. The result reports cargo dispositions and surviving troops. Internal grades and action times are configurable in the scenario.

Seed 2 has a reproducible opening on the centre cart. At 115 s in the default deployment, signal and let Lobos, Javalis, Corvos and Linces engage the two nearby visible escorts. Use Ursos to immobilise the centre cart from the shoulder, take the first bundle, then withdraw. The same timing on the lead cart fails across the three tested layouts. This comparison covers a planned opening. Broader player balance remains playtest work.

## Integration boundaries

- `src/tactical/convoy-scenario.js` seeds the three cart slots and six bundles independently of presentation quality. `convoy.js` owns cargo, work timers, carry effects and the frozen result. The legacy M1.2 patrol and convoy retain their existing rules.
- `convoy-traffic.js` advances carts over the authored road and tests terrain, congestion and the complete asymmetric footprint. Each cart occupies 5.10 × 2.00 m, with 1.45 m behind and 3.65 m ahead of the ground pivot. Cart delivery uses a fixed east-gate plane and requires the rear edge to pass. Infantry enters and leaves through the approved movement checkpoint's gates.
- `proto/convoy-vau.js` connects typed orders to the authoritative tactical simulation. Occupancy applies even during infantry's same-side congestion fallback. Nearby escorts protect their cart against threats they can see, secure abandoned carts and recover dropped cargo. The core applies casualties and rout before confirming orderly player crossings and resolving the cargo ledger.
- `convoyPresentationFrame` publishes versioned JSON with visible carts, their current poses, motion and travel distance, bundle identities, visible loose and carried cargo and owned interaction progress. Ground coordinates are metres on tactical X/Y. In a +Y-up renderer they map to world X/Z, with the asset's +Z pointing along the supplied heading. The Three.js view uses the frame to place models and animate the wheels and oxen. A Godot host can consume the same JSON and use its existing battlefield terrain for ground height. The ledger and visibility checks run only in the simulation.
- Each final result has one row per starting group and bundle. An exit credits a bundle only once. Destroyed, delivered, Roman-held, recovered and unclaimed bundles remain distinct terminal states. Headcounts retain living Roman groups independently of the raid grade.

The movement baseline is [G1.5a.2 at `15b4be7`](https://github.com/AntonioSCosta/Sentinel/commit/15b4be734cde5b2907672b2e22ef28c110ff55f5). Assets and their import conventions are pinned at [`b44d7db`](https://github.com/AntonioSCosta/Sentinel/blob/b44d7dbe391c1a96d33472330f58b9ad27e6dbd1/docs/roman-logistics-convoy-handoff.md). Wheel/hitch transforms and Idle/Walk clips come from that release. The O Vau renderer keeps both oxen and any remaining supplies visible on a stopped or abandoned cart while its full footprint remains occupied.

The benchmark lab can run the same headless session and consume `convoyResult()`. Count `quantity` from each terminal cargo row and use `exitId` on Lusitanian group rows for orderly withdrawals. Keep Roman-held and recovered stock distinct from cargo that reached the gate. The result records elapsed ticks and carries no separate convoy delay metric.

## Verification

- `npm test` covers legacy determinism, three unopposed convoy layouts, fixed gate geometry, successful extraction and destruction, local Roman recovery, and replay of the same capture raid.
- `npm run smoke` checks the application build.
- `node tools/e2e-tactical-vau-convoy.mjs` uses the existing Playwright/Chrome harness. It opens the scene with authored assets, checks fog of war, selects the cart in the world, uses the cargo controls and reads the completed report. Set `PLAYWRIGHT_DIR` and `CHROME_PATH` if required by the host.
