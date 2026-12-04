"""Stage exact reference bytes and record the assets used by the Unity lab."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess


ROOT = Path(__file__).resolve().parents[1]
APPROVED_BODY = "ce0f05b12d17bd6c445d4dbcbbd089bf85e94291309df34467216cd89f7c189b"
HUMANOIDS = Path("character_integration/local/humanoids")
EQUIPMENT = Path("character_integration/local/runtime/equipment")
MODELS = Path("assets/env/models")
SOURCES = {
    "Roman.glb": HUMANOIDS / "roman_heavy_v2_smooth_grip.glb",
    "Lusitanian.glb": HUMANOIDS / "lusitan_light_v1_smooth.glb",
    "Scutum.glb": EQUIPMENT / "ROM-EQ-001/ROM-EQ-001_scutum.glb",
    "Gladius.glb": EQUIPMENT / "ROM-EQ-002/ROM-EQ-002_gladius.glb",
    "CorkOak.glb": MODELS / "cork_oak.glb",
    "IberianOak.glb": MODELS / "iberian_oak.glb",
    "Granite.glb": MODELS / "granite_boulder.glb",
    "Heather.glb": MODELS / "heather.glb",
    "Fern.glb": MODELS / "fern.glb",
    "Ground.jpg": Path("assets/env/scene/ground_color.jpg"),
    "GroundNormal.jpg": Path("assets/env/scene/ground_normal.jpg"),
}


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def describe_glb(path):
    with path.open("rb") as stream:
        magic, version, _, size, chunk = struct.unpack("<4sIIII", stream.read(20))
        if (magic, version, chunk) != (b"glTF", 2, 0x4E4F534A):
            raise ValueError(f"Invalid GLB: {path}")
        data = json.loads(stream.read(size))
    external = [image["uri"] for image in data.get("images", [])
                if "uri" in image and not image["uri"].startswith("data:")]
    if external:
        raise ValueError(f"{path} has external textures: {external}")
    return {
        "images": len(data.get("images", [])),
        "joint_counts": [len(skin["joints"]) for skin in data.get("skins", [])],
        "morphs": [name for mesh in data["meshes"]
                   for name in mesh.get("extras", {}).get("targetNames", [])],
        "animations": [clip.get("name", "") for clip in data.get("animations", [])],
        "triangles": sum(data["accessors"][primitive["indices"]]["count"] // 3
                         for mesh in data["meshes"] for primitive in mesh["primitives"]
                         if primitive.get("mode", 4) == 4 and "indices" in primitive),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--m41f-game", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path, help="Godot Windows console executable")
    args = parser.parse_args()
    source = args.m41f_game.resolve()
    body = source / SOURCES["Roman.glb"]
    library = source / HUMANOIDS / "heavy_v2s_m22_anims.res"
    if sha256(body) != APPROVED_BODY:
        raise ValueError("Roman GLB does not match the M4.1F handoff SHA-256.")
    assets = {}
    for name, relative in SOURCES.items():
        path = source / relative
        details = describe_glb(path) if path.suffix == ".glb" else {}
        assets[name] = {"reference": relative.as_posix(), "sha256": sha256(path), **details}
    roman = assets["Roman.glb"]
    if roman["joint_counts"] != [28] or sorted(roman["morphs"]) != ["Grip_Left", "Grip_Right"]:
        raise ValueError("The original skeleton or hand shapes are missing.")

    work = ROOT / "LocalWork"
    work.mkdir(exist_ok=True)
    (work / "project.godot").write_text("config_version=5\n", encoding="utf-8")
    staged_library = work / library.name
    shutil.copyfile(library, staged_library)
    clips = work / "M22.json"
    subprocess.run(
        [str(args.godot.resolve()), "--headless", "--path", str(work),
         "--log-file", str(work / "extract-godot.log"), "--script", str(ROOT / "Tools/extract_m22.gd"), "--",
         str(body), "res://" + library.name, str(clips)], check=True,
    )
    extracted = json.loads(clips.read_text(encoding="utf-8"))
    required = {"Running", "Combat_Stance", "Triple_Combo_Attack_inplace"}
    found = {clip["name"] for clip in extracted["clips"] if clip["channels"]}
    if not required <= found:
        raise ValueError(f"Missing corrected M2.2 channels: {required - found}")
    if len(extracted["bones"]) != 28:
        raise ValueError("Godot extraction returned a different skeleton.")
    assets["M22.json"] = {
        "reference": library.relative_to(source).as_posix(), "source_sha256": sha256(library),
        "sha256": sha256(clips), "animations": sorted(found),
    }
    output = ROOT / "Assets/Local"
    output.mkdir(parents=True, exist_ok=True)
    for name, relative in SOURCES.items():
        destination = output / name
        shutil.copyfile(source / relative, destination)
        if sha256(destination) != assets[name]["sha256"]:
            raise OSError(f"Checksum differs after staging {name}")
    shutil.copyfile(clips, output / "M22.json")
    (output / "Provenance.json").write_text(json.dumps(assets, indent=2) + "\n", encoding="utf-8")
    print(f"Verified {len(assets)} local inputs. Provenance: {output / 'Provenance.json'}")


if __name__ == "__main__":
    main()
