"""Export the standalone comparison workload from a separate Godot project."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--template", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    godot = args.godot.resolve(strict=True)
    template = args.template.resolve(strict=True)
    output = args.output.resolve()
    if output.exists():
        raise FileExistsError(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    workspace = ROOT / "LocalWork"
    with tempfile.TemporaryDirectory(prefix="godot-pair-", dir=workspace) as temp:
        stage = Path(temp)
        for name in ("project.godot", "main.tscn", "crowd.gd"):
            shutil.copyfile(ROOT / "Tools/Godot" / name, stage / name)
        for name in ("Roman.glb", "Gladius.glb", "Scutum.glb"):
            shutil.copyfile(ROOT / "Assets/Local" / name, stage / name)
        shutil.copyfile(workspace / "heavy_v2s_m22_anims.res", stage / "heavy_v2s_m22_anims.res")
        (stage / "export_presets.cfg").write_text(f'''[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path=""

[preset.0.options]
custom_template/release="{template.as_posix()}"
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture="x86_64"
application/modify_resources=false
''', encoding="utf-8")
        command = [str(godot), "--headless", "--path", str(stage), "--log-file", str(stage / "godot.log")]
        subprocess.run([*command, "--editor", "--import"], check=True)
        subprocess.run([*command, "--script", "res://crowd.gd", "--check-only"], check=True)
        subprocess.run([*command, "--export-release", "Windows Desktop", str(output)], check=True)
        if not output.is_file():
            raise OSError("Godot did not generate the paired Windows executable.")


if __name__ == "__main__":
    main()
