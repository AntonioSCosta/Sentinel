"""Export an isolated Windows demo without changing Tribola's normal startup scene."""
import argparse
import datetime
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def git(*args):
    """Git ran as a subprocess before; a missing repo must not abort an export."""
    try:
        result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)
    except OSError:
        return ""
    return result.stdout.strip() if result.returncode == 0 else ""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--template", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--milestone",
                        choices=("M4.1F", "M4.2", "M4.2B", "M4.2C", "M4.2D", "M4.2E", "M4.2E-FINAL", "M4.2E.1", "M4.2E.2", "M4.2E.2-HOTFIX", "M4.2E.2-HOTFIX2", "M4.2E.3",
                                 "ROMAN-LIGHT-V1", "ROMAN-LIGHT-V1.1-PREVIEW", "ROMAN-LIGHT-V1.1"),
                        default="M4.1F")
    parser.add_argument("--revision", default="",
                        help="Source revision the staged build is taken from. Defaults to the HEAD short hash of the project root.")
    args = parser.parse_args()
    godot = args.godot.resolve(strict=True)
    template = args.template.resolve(strict=True)
    output = args.output.resolve()
    if output.exists():
        raise FileExistsError(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tribola-m4-") as directory:
        stage = Path(directory) / "game"
        # roman_light_v1 / authoring: review workspace and .blend sources (.gdignore, never exported)
        shutil.copytree(ROOT, stage, ignore=shutil.ignore_patterns(".godot", "builds", "*.log", "roman_light_v1", "authoring"))
        roman_light = args.milestone.startswith("ROMAN-LIGHT")
        required_resources = [
            "character_integration/local/attachment-profiles.json",
            "character_integration/local/humanoids/roman_light_v1.glb",
            "character_integration/local/humanoids/roman_heavy_v2_smooth_grip.glb",
            "character_integration/local/humanoids/heavy_v2s_m22_anims.res",
        ] + [f"character_integration/local/runtime/equipment/ROM-EQ-00{i}/{name}" for i, name in (
            (1, "ROM-EQ-001_scutum.glb"), (2, "ROM-EQ-002_gladius.glb"), (3, "ROM-EQ-003_pilum.glb"),
            (4, "ROM-EQ-004_parma.glb"), (5, "ROM-EQ-005_hasta_velitaris.glb"))] if roman_light else [
            "character_integration/local/attachment-profiles.json",
            "character_integration/local/humanoids/lusitan_light_v1_smooth.glb",
            "character_integration/local/humanoids/lusitan_light_v1_smooth_grip.glb",
            "character_integration/local/humanoids/lusitan_light_v1_smooth_grip_texture_0.png",
            "character_integration/local/humanoids/lusitan_light_v1_posture_v6.res",
            "character_integration/local/runtime/equipment/LUS-EQ-001/LUS-EQ-001_caetra.glb",
            "character_integration/local/runtime/equipment/LUS-EQ-002/LUS-EQ-002_spear.glb",
            "character_integration/local/runtime/equipment/LUS-EQ-003/LUS-EQ-003_falcata_sentinel.glb",
        ]
        missing_resources = [path for path in required_resources if not (stage / path).is_file()]
        if missing_resources:
            raise RuntimeError("Missing required resources in staging: " + ", ".join(missing_resources))
        project = stage / "project.godot"
        content = project.read_text(encoding="utf-8")
        review_scene = "roman_light_demo.tscn" if roman_light else {"M4.1F": "character_demo.tscn"}.get(
            args.milestone, "character_demo_m42.tscn")
        # Also replaces a UID if the source project changes its startup path.
        content = re.sub(r'^run/main_scene=.*$', f'run/main_scene="res://character_integration/{review_scene}"',
                         content, flags=re.MULTILINE)
        project.write_text(content, encoding="utf-8")
        # The build has to name the code it was built from: the M4.2D delivery played
        # "M4.2C" because the HUD label was a hardcoded string. build_info.gd is
        # rewritten here, in the staged copy only, so the shipped executable cannot
        # claim a commit it was not exported from.
        revision = args.revision.strip() or (git("rev-parse", "--short", "HEAD") or "unknown")
        if not args.revision.strip() and git("status", "--porcelain"):
            revision += "+dirty"
        stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ")
        build = stage / "character_integration" / "build_info.gd"
        if build.is_file():
            content = build.read_text(encoding="utf-8")
            content = re.sub(r'^const MILESTONE := .*$',
                             'const MILESTONE := "%s"' % args.milestone, content, flags=re.MULTILINE)
            content = re.sub(r'^const REVISION := .*$',
                             'const REVISION := "%s"' % revision, content, flags=re.MULTILINE)
            content = re.sub(r'^const STAMP := .*$',
                             'const STAMP := "%s"' % stamp, content, flags=re.MULTILINE)
            build.write_text(content, encoding="utf-8")
        print(f"build id: {args.milestone} · {revision} · {stamp}")
        preset = stage / "export_presets.cfg"
        content = preset.read_text(encoding="utf-8")
        content = re.sub(r'^include_filter=.*$',
            'include_filter="assets/troops/*,character_integration/data/*,character_integration/local/attachment-profiles.json,character_integration/local/humanoids/*,character_integration/local/runtime/equipment/*"',
            content, flags=re.MULTILINE)
        content = content.replace('custom_template/release=""', f'custom_template/release="{template.as_posix()}"')
        content = content.replace('debug/export_console_wrapper=1', 'debug/export_console_wrapper=0')
        content = content.replace('application/product_name="SENTINEL"',
                                  f'application/product_name="SENTINEL Tribola Character Demo {args.milestone}"')
        preset.write_text(content, encoding="utf-8")
        command = [str(godot), "--headless", "--path", str(stage)]
        subprocess.run([*command, "--editor", "--import"], check=True)
        subprocess.run([*command, "--export-release", "Windows Desktop", str(output)], check=True)
        if not output.is_file():
            raise RuntimeError(f"No export produced at {output}")
        print(f"exported {output} ({output.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
