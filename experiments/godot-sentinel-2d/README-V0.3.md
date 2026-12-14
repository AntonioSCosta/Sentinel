# SENTINEL: Eagles' Road — Open World V0.3

One continuous campaign: the regional map, villages, recruitment, Roman patrols and convoys, **real tactical battles**
fought by the company's own named warriors, spoils and XP, wounds and deaths that persist, save and continue.

Start: `Play-Open-World-V0.3.bat` (menu: new campaign · continue · fixed seed · tactical practice).
Godot 4.7.2 required (path in the .bat). Contract and adapters: `docs/CONTRACT.md`.

## Play
- **Map:** click to march, click a known Roman to follow, right-click halt, Space pause, 1-3 speed, R rest, A ambush,
  Tab company, F5 save, F9 load, L language. Villages: walk in to recruit or help.
- **Contact:** an encounter card appears; **Fight** opens the real battle, **Withdraw** breaks off on the map.
- **Battle:** preparation phase when you hold the initiative (ambush, defence), then B for the signal. 1-3/6 select squads,
  right-click orders, Disengage E, Withdraw R, F6 sky, F7 24/32 px sprites, F1 controls.
- **Result:** applied and autosaved the instant the fighting ends; the aftermath screen is a report. "Return to the campaign" goes back to the map.
- **Continue:** reloads the autosave. A game closed during a fight resumes at the encounter card (the fight is fought again).

## What is real and what is not
Real: campaign state, warrior identity, wounds, deaths, XP, spoils, cargo, time, saves, battle sim (V2 gameplay) and the Astra art.
Not connected: **outpost raid** (practice scene only; the world has no such encounter), equipment/traits in battle, `site.patch`
(the battlefield is always the Eagles' Road). The map view is still the provisional placeholder art, labelled as such on screen.

## Tests
`tests/campaign/run_tests.gd` (world, 24) · `tools/test_open_world_v03.gd` (bridge, transitions) · `tools/test_sentinel_2d.gd` ·
`tools/test_sentinel_v2.gd` · `tools/test_integration_2d.gd` · `tools/e2e_flow.gd` (windowed, real scene) ·
`tools/perf_2d.gd`, `tools/perf_sim.gd`. Run with `Godot --headless --path . --script res://<file>`. They prove plumbing and
rules, not that the game is fun or balanced; that needs a human.
