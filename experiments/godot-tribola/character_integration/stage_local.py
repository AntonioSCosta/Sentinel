"""Install local review assets from the approved M3.5 package and Character Lab V6."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path


ROOT = Path(__file__).resolve().parent
LOCAL = ROOT / "local"


def install(source, relative, checksum=None):
    dest = LOCAL / relative
    data = source.read_bytes()
    if checksum and hashlib.sha256(data).hexdigest() != checksum:
        raise ValueError(f"Hash mismatch: {source}")
    if dest.exists() and dest.read_bytes() != data:
        raise ValueError(f"Existing local file differs: {dest}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    if not dest.exists():
        shutil.copyfile(source, dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", required=True, type=Path)
    parser.add_argument("--lab", required=True, type=Path)
    inputs = parser.parse_args()
    manifest_path = ROOT / "data/equipment-manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if json.loads((inputs.package / manifest_path.name).read_text(encoding="utf-8")) != manifest:
        raise ValueError("This demo expects the approved M3.5 manifest")
    assets = manifest["assets"]
    for record in [*assets.values(), assets["LUS-EQ-004"]["projectile"]]:
        path = record["glb"]
        install(inputs.package / path, path, record["sha256"])
    for relative in (
        "assets/heavy2/roman_heavy_v2_smooth.glb",
        "assets/lusitanian/lusitan_light_v1_smooth.glb",
        "assets/lusitanian/lusitan_light_v1_posture_v6.res",
    ):
        source = inputs.lab / relative
        install(source, Path("humanoids") / source.name)
    print("M3.5 runtime and reference bodies staged in character_integration/local.")


if __name__ == "__main__":
    main()
