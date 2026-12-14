# SENTINEL: Eagles' Road — 2D Tactical Prototype (V0.1)

Isolated Godot 4.7.2 2D strategic pivot prototype for **Sentinel** (Lusitanian guerrilla resistance, 147 BC).

## Quick Launch
- Run `Play-Eagles-Road.bat` (Windows local launcher), or open `project.godot` in Godot 4.7+.
- Standalone Windows release build exported via preset `"Windows Desktop"`.

## Automated Validation & Benchmark
```powershell
& "C:\Users\joseb\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/test_sentinel_2d.gd
```

## Regenerating Pixel Art & Retro SFX
```powershell
python tools/build_pixel_art.py
python tools/build_sfx.py
```
