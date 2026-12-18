# Hybrid Combat — visual polish and gate traffic
## Approach
The original warrior/tent/terrain sprites are unchanged. A 36×36 iron/bronze UI patch is tiled using one shared Theme. Battle lights reuse the project's soft light texture; the particle pixel and the dashed Line2D texture are generated in memory. All UI copy remains English.

### Movement
HybridSim is a deterministic fixed-step RefCounted simulation, not a population of CharacterBody2D nodes. No NavigationAgent2D/RVO refactor is introduced. Existing separation and depenetration remain, with camp-specific reciprocal sidesteps, wall-aware separation, explicit unique destination reservations, bounded path replanning, and stable angular melee approach slots. A camp movement order finishes only after actual soldiers arrive; blocked formation offsets resolve to nearby reachable space. Guards obstructing a march can be engaged in close self-defence. Retargeting, mode switches, retreat, and new orders clear stale order routes. Other battlefield navigation is kept as before.

### Feedback and HUD
- Central actual-damage event plays a per-fighter alpha-safe white shader flash, exactly 0.1s, with retriggerable sprite-bound tween. Independent shader parameters share the program.
- Three GPU particle pools (24 dust + 10 sparks + 12 impact) reuse simple pixel particles; shield blocks do not generate hit blood. Ordinary motion emits dust based on actual displacement. Existing slash arcs, splash, traps and horns remain.
- Camera shake is short and bounded, with distance attenuation for flanks and cavalry charges; mouse/world mapping includes the shake offset.
- Shared YSort now anchors troop roots at their real feet; lunge/recoil only displaces sprite presentation.
- CanvasModulate gives a restrained warm day and cooler weather/night; camp hearths and reflected standard lights use PointLight2D. Camp building footprints cast local hearth shadows; existing soft environmental shadows remain. Campaign sky follows the frozen encounter's night/weather.
- Reusable nine-slice texture theme for Hybrid HUD; selected controls use a Theme type variation. Ground objective text is replaced by a dashed capture perimeter and progress arc; drag routes use actual validated Nav2D waypoints, not a straight line through a wall.

### Repeatable checks
`godot --headless --path . --script tools/test_combat_polish.gd`
`godot --headless --path . --script tools/test_roman_camp.gd`

Empty-garrison, fixed-seed movement probes isolate the traffic defect: south entrance had 15/16 crossing by 20s before, 16/16 by 2.02s after; west entrance 16/16 by 2.52s after. These are isolated functional timings, **not an FPS benchmark or proof of a winning assault**. The first west test exposed a blocked optional group offset; the resolver now reserves nearby passable goals. Regression scripts cover the earlier hybrid missions, progression, traps, camp, and exploration.

Validated under Godot 4.8 headless. No live rendered GPU capture or Windows 4.7.2 playtest in the execution environment, so confirm lighting balance, shader/particle appearance, and performance on the player's machine.
