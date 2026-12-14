# Montes Hermínios · Regional art review

![A march to the southwest. The company has received reports of a convoy and a patrol.](marcha.png)

[Before at f98276f](antes.png) · [Same start with exploration fog](exploracao.png) · [Night study](noite.png) · [15 s in motion](Marcha.mp4)

The screenshots come from the live Godot project. The images here are excluded from the game. Compare **antes** and **exploracao** for the same position, seed and clock. The hero image shows the atlas eleven ticks after issuing one march order.

## Review

From `experiments/godot-sentinel-2d` with Godot 4.7.2 installed, run

```sh
godot --headless --import
godot --rendering-method gl_compatibility -- --seed=147 --lang=pt-PT --atlas
```

The optional atlas launch starts paused. Click the clearing just above the first bend east of Via Romana (4.5, 20.5 km). Press **1** to march. **Space** pauses. **M** toggles the exploration veil, **V** toggles place names, **N** cycles noon, sunset, night and the real clock. Study lighting never alters sight. The editor uses V0.3 save paths. The review exports use a separate user directory.

## Art rules

- The regional view reads the existing 40 × 26 km grid at 28 px per km. Keep coordinates, access, paths and encounter state in the simulation. No extra village roads or bridges. Keep the two crossings clear and the edge of the road softer than the roofs.
- Use broad oak crowns in the west, open pines in the south and east, cool irregular granite on the north-east ridge. Use a warm rim on the lit faces. Cluster details. Keep clear land quiet enough for a banner and a projected path.
- Reserve a circular wall for Penedo, tents and a rectangular palisade for Castra Alta, roofed barracks for Castellum Aquae. Market traders at Via Romana and Ribeira are scenery. Only the existing supply trains, patrols, praetor and player company move. No new trade economy.
- O Vau supplies the ground, water, flora, bridge and animated figures. Twelve new cutouts live in `assets/region`. The transparent source atlas was AI-assisted. The art brief, source and extraction script are in `tools/regional`. Rebuild on Node 24 with sharp 0.35.5 using `node tools/regional/build.cjs`. No online generator is required to rebuild.
- The static landscape is cached in one viewport, repainted on a change of region or burned sites. A private art seed places props. The moving layer uses the campaign clock, weather and exploration mask. Positions of Roman groups come only from the last report in intel. Old reports fade and carry a question mark.
- This painter is tuned for the Hermínios geography. One continuous north–south watercourse, one bridge cluster and the named sites are explicit assumptions. Extend the river and bridge grouping and landmark mapping before applying to different regions. Sprite footprints are illustrative. Site interactions retain the original campaign coordinates.

## Verification and reproduction

```sh
godot --headless -s tests/campaign/run_tests.gd
godot --headless -s tools/test_open_world_v03.gd
out=$(mktemp -d)
mkdir -p "$out/frames"
godot --rendering-method gl_compatibility --resolution 1600x900 --fixed-fps 30 -s tools/regional/capture.gd -- --seed=147 --lang=pt-PT --out="$out"
godot --rendering-method gl_compatibility --resolution 1600x900 --fixed-fps 24 -s tools/regional/march.gd -- --seed=147 --lang=pt-PT --out="$out/frames"
ffmpeg -framerate 24 -i "$out/frames/%04d.png" -c:v libx264 -pix_fmt yuv420p -crf 16 -movflags +faststart "$out/Marcha.mp4"
# Linux, matching Godot export templates, Node 24 and zip
bash tools/regional/export.sh "$out"
cp docs/region/antes.png "$out/"
(cd "$out/windows" && zip -q "$out/Sentinel-Herminios.zip" *)
bash tools/regional/gallery.sh "$out"
python3 -m http.server 8000 --directory "$out" --bind 127.0.0.1
```

The review build copies the project into a temporary directory, uses Compatibility and scales the same 1600 × 900 canvas. The capture checks paused state equality and the two expected observations. The film uses the same march order and normal time speeds 1, 2 and 3. No special patrol placements or campaign fixtures.
