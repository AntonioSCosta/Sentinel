# Two Crossings · Micro Vertical Slice V0.3

**Human playtest pending.** Isolated branch `experiment/sentinel-micro-vertical-slice`, based on `0a8803cca603d93ae73c59c6f4fe368e227b6d92`. Build source commit `b542625`. [Controls](MICRO-CONTROLS.txt).

## Scenario

The 14 × 11 km valley uses the existing 1 km cells. Its 154 km² area is 6.9% above the provisional 144 km². Two extra east–west cells give the convoy a visible approach from the roadhead and put the crossings and the eastern camp within one wide view. The extra width is a composition choice. The northern trail crosses a wooded ford between Penedo and Ribeira. The exposed southern bridge carries supplies from Via Romana to Castra Alta. Via Romana is the existing logistics endpoint. There are two villages, one castro, one Roman camp, two active patrols and one active convoy. The existing praetor starts inactive.

The player starts paused at Vau with 13 people including Viriato and 15 food. Spend silver or conserve it. A march starts the clock. The four speeds advance 0.07, 0.16, 0.40 and 1.00 world hours per second. The step remains 15 minutes. A prepared ambush can meet the convoy at 09:45, about 11 seconds of uninterrupted normal-speed play after leaving at 08:00. No encounter is forced. The ordinary patrols leave the camp and the convoy leaves the depot.

The scenario has its own data, opening and saves. No changes to R2-H geography, combat resolution, balance, economy rules or artwork. The original scene is still available via `-- --r2h`. Loading a save against the wrong scenario is rejected. Micro manual and automatic saves use `user://micro03.save` and `user://micro03_auto.save`. Autosaves cover frozen encounters and resolved results. Use F5 for other progress.

## What was observed

| Run | Result |
| --- | --- |
| 23 · Fight, Mode A | Recruit and trade, march to the trees southeast of Vau, lie in wait, engage the convoy. Actual Hybrid fight at O Vau, 14 against 8. Cart taken in 13.9 simulation seconds. Food 20 → 40, silver 12 → 87, fame 20 → 25. One receipt saved. A second patrol intercepted the return journey in the capture. |
| 147 · Previous engine | No supplies extracted before the 210 s limit. Defeat with survivors, fame 20 → 15. Returned to Vau, rested, fatigue 1.025 → 0. Issued a further march toward Penedo. The manual save reloaded. |
| 941 · Previous engine | Ordered withdrawal, resolved in 29.1 simulation seconds, returned with survivors. |
| Eight seeds | 12, 23, 147, 741, 941, 3001, 1999 and 43217 each completed 960 ticks on the Penedo avoidance route and round-tripped the state. |
| R2-H | The exported pack loaded the 280 × 256 map, 48 sites and 70 chunks, then advanced eight ticks. |
| Export | Godot 4.7.2 Windows x86-64 PE executable and separate PCK. ZIP integrity and local HTTP checksum verified. Linux Godot loaded the release PCK outside the project, completed a Hybrid fight and saved one result. Injected mouse events over Recruit, Trade and Leave, wheel zoom and map movement also worked. Windows native launch and GTX 1060 testing remain unverified. |

**Panel stability.** At baseline a rest command caused a 294 → 232 → 294 px height change and a 31 px vertical shift. The previous key included the global revision and deferred flow layout changed height after positioning. Rows are now measured before placement, refresh depends on visible state, and edge flipping has hysteresis. Across 120 frames at each speed, there were zero visibility, geometry or title-node changes while issuing repeated rest commands. Additional checks covered three zoom sweeps, edge jitter, recruit, trade and ask. These are sampled checks, not a guarantee for every monitor or UI state.

**Regression checks.** All 15 existing Godot runners passed, including campaign 96, open-world transitions 57, Hybrid 46, integration 23 and Oxthraca exploration 68. The latter initially exposed a camera regression from global stretch. Moving scaling into the runtime restored the test. The additional micro runner passed. Negative cases intentionally log corrupt JSON and invalid scenarios. Some existing runners and the standalone packed battle probe reported resources still in use on process exit. Long-session memory growth was not measured.

## Performance

Linux x86-64, AMD EPYC 9V74 host, two CPU cores of quota, 8 GiB container limit. Godot 4.7.2 GL Compatibility with Mesa 25.0.7 llvmpipe software rendering, LLVM 19.1.7. No physical GPU. These short wall-clock samples use frame-post-draw intervals without video encoding or fixed FPS. The reported viewport texture was 1024 × 576 with the 1280 × 720 window request. Startup and loading are excluded.

| View | Frames | Mean FPS | Median frame | 95th percentile |
| --- | ---: | ---: | ---: | ---: |
| Paused at Vau | 60 | 31.20 | 26.86 ms | 51.77 ms |
| March | 90 | 32.32 | 23.56 ms | 53.61 ms |
| Hybrid combat | 90 | 10.24 | 94.25 ms | 136.07 ms |

The separate 31 s silent footage uses actual Godot frame captures, seed 23, automated orders and an accelerated battle at six simulation ticks per output frame. The video is 1600 × 900 at 15 fps. Its playback rate does not measure live performance.

## Review next

- The legacy convoy can reach a long timeout with no deaths. Monitor idle time, objective clarity and incentives to disengage.
- The current Hybrid cart fight resolved very quickly with no friendly deaths in seed 23. Check how readable the opening and cart capture are for a human. The existing Hybrid adapter distinguishes escaped cargo, retreat and defeat using active and extracted counts. No recovery from total annihilation was added or demonstrated. A manual save remains useful.
- Watch for pressure during regrouping. The next patrol can reach the player before the busy period ends. The clock now shows remaining minutes.
- The defeat run proves a continuing campaign with survivors, without testing treatment of a wounded casualty. Enjoyment and pacing require the owner's playtest.

## Reproduce

From `experiments/godot-sentinel-2d` with matching Godot templates, create the builds and frames directories first.

```sh
godot --headless --import
godot --headless -s tests/campaign/run_tests.gd
godot --headless -s tools/test_micro.gd
godot --audio-driver Dummy -s tools/capture_micro.gd -- --seed=23 --measure
godot --audio-driver Dummy --resolution 1600x900 --fixed-fps 15 -s tools/capture_micro.gd -- --seed=23 --frames=/absolute/path/to/frames
godot --headless --export-release "Windows Desktop" builds/Sentinel.exe
```

ZIP SHA-256 `e5afcfe3f109d2d3df428181772fe546a1619d9ab3668bd9dd8cc159172633c8`.
