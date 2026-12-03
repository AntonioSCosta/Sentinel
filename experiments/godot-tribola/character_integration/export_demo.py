"""Export an isolated Windows demo without changing Tribola's normal startup scene."""
import argparse
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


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
    with tempfile.TemporaryDirectory(prefix="tribola-m4-") as directory:
        stage = Path(directory) / "game"
        shutil.copytree(ROOT, stage, ignore=shutil.ignore_patterns(".godot", "builds", "*.log"))
        project = stage / "project.godot"
        content = project.read_text(encoding="utf-8")
        # Also replaces a UID if the source project changes its startup path.
        content = re.sub(r'^run/main_scene=.*$', 'run/main_scene="res://character_integration/character_demo.tscn"',
                         content, flags=re.MULTILINE)
        project.write_text(content, encoding="utf-8")
        preset = stage / "export_presets.cfg"
        content = preset.read_text(encoding="utf-8")
        content = content.replace('include_filter="assets/troops/*"',
            'include_filter="assets/troops/*,character_integration/data/*.json,character_integration/local/attachment-profiles.json"')
        content = content.replace('custom_template/release=""', f'custom_template/release="{template.as_posix()}"')
        content = content.replace('debug/export_console_wrapper=1', 'debug/export_console_wrapper=0')
        content = content.replace('application/product_name="SENTINEL"', 'application/product_name="SENTINEL Tribola Character Demo M4.1C"')
        preset.write_text(content, encoding="utf-8")
        command = [str(godot), "--headless", "--path", str(stage)]
        subprocess.run([*command, "--editor", "--import"], check=True)
        subprocess.run([*command, "--export-release", "Windows Desktop", str(output)], check=True)
        if not output.is_file():
            raise RuntimeError(f"No export produced at {output}")


if __name__ == "__main__":
    main()
