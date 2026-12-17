# Two Crossings · V0.4 playtest

Based on `347f676`. Playable code at `116a1b3`. [Controls](MICRO-CONTROLS.txt). Keep the EXE beside the PCK. V0.4, V0.3 and R2-H have separate save slots. The existing fort retains its data ID `fort_alta` and name Castra Alta.

## What to look for

- The gold ring is the 1.6 km ambush trigger. Red rings show the observer's effective reach against **current** company cover, including terrain, night, weather and vigilance. They use the simulation's radial check. A stale report or village rumour gives no live ring. A detected company can lose preparation. The prepared opening subtracts 20 Roman morale once in either battle provider.
- The cart carries its actual manifest. Securing it transfers supplies, silver and gear and raises vigilance by 24 before other events and the cap. A patrol carries no convoy reward unless already hauling tribute. An available patrol can be reassigned to the nearest crossing for six hours. Victory debris lasts 30 hours.
- Below 75 health, survivors are unfit. Marching with wounded costs 28% of normal pace before other modifiers. Village rest heals 30 health per patient per hour at one food each. Treat starts rest and buys immediate care for six silver and one food per patient. No passive road recovery for unfit warriors. A fought defeat loses up to 12 food and a retreat or escaped convoy up to six, with 18 fatigue. Declining a contact keeps the existing withdrawal rules.

## Recorded run

Seed 147, ordinary commands, forest southeast of Vau, Fight → Mode A. The cart yielded 60 silver, 40 food and three pieces of gear. The band arrived at Vau with 12 of 15 fit. Three meals brought one more warrior back into service before another patrol made contact. The two remaining wounds illustrate why the return route matters. No health edits, test results or victory overrides were used in the recording.

Godot Movie Maker recorded 650 frames, 1600 × 900 at 15 fps, 43.33 seconds with audio. The tactical sequence advances six fixed ticks per captured frame, about 1.5× simulation speed. Campaign speed changes during the run. The video predates the final night-only settlement glow correction. The daylight sequence and the final packed simulation agree on the result.

## Checks

- All 15 original Godot runners passed, including 96 campaign tests. The V0.3 micro runner passed separately, with zero measured panel jumps at speeds 1–4. The 33 V0.4 checks passed. Outcome boundary tests use labelled test fixtures. The micro runner exercises both real providers.
- The Windows release PCK loaded outside the project under Linux Godot 4.7.2. Seed 147 returned one victory receipt, 70 silver, 60 food and three wounded at Vau. One hour later it had 57 food and 13 fit. R2-H loaded 280 × 256 cells, 48 sites and 70 chunks and advanced eight ticks. The final package also passed mouse selection, zoom, march and a night lighting preview.
- Host used Mesa llvmpipe software rendering. No native Windows launch, hardware GPU benchmark or human rating. Some existing tests and the packed battle probe reported resources still in use at process exit. Long-session memory growth was not measured.
- ZIP integrity, packed data equality and HTTP download checksums verified. Windows ZIP SHA-256 `c5ab3a796d6c9d10ea826ba58750cbeac4b1c42f25dd6414691adc06c3b924bc`.

## Repeat from the Godot project directory

Create the output directories first and install the matching Windows export template.

```sh
godot --headless --import
godot --headless -s tests/campaign/run_tests.gd
godot --headless -s tools/test_micro.gd
godot --headless -s tools/check_valley.gd
godot --resolution 1280x720 --fixed-fps 15 --write-movie /absolute/path/play.avi -s tools/capture_micro.gd -- --seed=147 --frames=/absolute/path/frames
godot --headless --export-release "Windows Desktop" builds/Sentinel.exe
```
