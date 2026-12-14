"""Run the review checks, reuse the project's Three.js parity test and check the staged hashes.
Usage: python centurion_v1/source/verify.py [path-to-imported-Godot-project]
"""

from pathlib import Path
import hashlib, json, shutil, struct, subprocess, sys, tempfile

unit = Path(__file__).resolve().parents[1]
project = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else unit.parent
reference = unit.parent / "character_integration/tools/lusitanian_heavy"
vendor = unit.parents[2] / "vendor/three"


def run(*args):
    out = subprocess.run(args, text=True, capture_output=True, timeout=90)
    if out.returncode != 0 or "ERROR:" in out.stderr:
        raise RuntimeError(out.stdout + out.stderr)
    return out.stdout


def three_file(rel):
    src = vendor / rel
    if src.is_file():
        return src.read_bytes()
    # Sparse worktrees can lack vendor/three on disk.
    return subprocess.check_output(["git", "show", "HEAD:vendor/three/" + rel], cwd=unit)


report = run(
    "godot",
    "--headless",
    "--path",
    project,
    "--fixed-fps",
    "60",
    "--script",
    "res://centurion_v1/validate.gd",
)
data = json.loads(report[report.index("{") :])
if data["failures"] or len(data["levels"]) != 3:
    raise RuntimeError("Review checks failed")
with tempfile.TemporaryDirectory() as tmp:
    temp = Path(tmp)
    shutil.copy(reference / "godot/project.godot", temp)
    # The reference's liveness assertion uses the name of its own walk animation.
    dump = (reference / "godot/dump_pose.gd").read_text(encoding="utf-8").replace("LH_walk", "RC_Walk")
    (temp / "dump_pose.gd").write_text(dump, encoding="utf-8")
    for rel in ("three.module.js", "addons/loaders/GLTFLoader.js", "addons/utils/BufferGeometryUtils.js"):
        (temp / Path(rel).name).write_bytes(three_file(rel))
    for level in data["levels"]:
        path = project / "centurion_v1/models" / f"Centurion_LOD{level['lod']}.glb"
        blob = path.read_bytes()
        if (
            hashlib.sha256(blob).hexdigest() != level["sha256"]
            or blob != (unit / "models" / path.name).read_bytes()
        ):
            raise ValueError(f"{path.name} differs from the original")
        gltf = json.loads(blob[20 : 20 + struct.unpack_from("<I", blob, 12)[0]])
        count = sum(
            gltf["accessors"][p["indices"]]["count"] // 3 for m in gltf["meshes"] for p in m["primitives"]
        )
        if count != level["triangles"]:
            raise ValueError(f"Stale Godot import of {path.name}")
        if len(gltf["skins"][0]["joints"]) != 28 or any("uri" in entry for entry in gltf["images"]):
            raise ValueError(f"Unexpected rig or external images in {path.name}")
        run(
            "godot",
            "--headless",
            "--path",
            temp,
            "-s",
            "dump_pose.gd",
            "--",
            "--glb",
            path,
            "--out",
            temp / "poses.json",
        )
        parity = run(
            "node",
            reference / "pose_parity.mjs",
            path,
            temp / "poses.json",
            temp,
            "--max-mm",
            "0.01",
            "--max-deg",
            "0.5",
        )
        level["three_r160_parity"] = parity.splitlines()
        print(path.name, count, level["three_r160_parity"][-1])
(unit / "validation.json").write_text(
    json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
)
