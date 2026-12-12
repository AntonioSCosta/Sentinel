"""Stage the Lusitanian Heavy V1 assets for the private assets repository and write the SHA-256 manifest.

Copies the files listed in FILES from character_integration/local/lusitanian_heavy_v1/ into <repo>/lusitanian_heavy_v1/,
writes the Meshy task log without signed download URLs, and writes the same manifest to the public repository
(data/lusitanian-heavy-v1-manifest.json: hashes and metadata only, no asset bytes).
usage: python package_assets.py <private repo checkout> [--v11 | --v12 | --v13 | --v14 | --v15]
--v11: stage V1.1 instead (lusitanian_heavy_v1_1/: runtime GLB, cooked clips, review media and reports, from
local/lusitanian_heavy_v1_1/) and write data/lusitanian-heavy-v1.1-manifest.json. V1's folder is left untouched.
--v12: the same for V1.2 (lusitanian_heavy_v1_2/: runtime GLB, helmet GLB, cooked clips, review media and report, from
local/lusitanian_heavy_v1_2/) and data/lusitanian-heavy-v1.2-manifest.json. V1's and V1.1's folders are left untouched.
--v13: the same for V1.3 (lusitanian_heavy_v1_3/: runtime GLB, bronze helmet GLB, cooked clips, review media, report,
the rejected Meshy helmet preview and its task log without signed URLs) and data/lusitanian-heavy-v1.3-manifest.json.
--v14: the same for V1.4 (lusitanian_heavy_v1_4/: runtime GLB, disc cuirass GLB and its proxy, cooked clips, review
media and report; no Meshy files) and data/lusitanian-heavy-v1.4-manifest.json.
--v15: the same for V1.5 (lusitanian_heavy_v1_5/: runtime GLB, the reshaped base GLB, cooked clips, review media and
report; no cuirass, no Meshy files) and data/lusitanian-heavy-v1.5-manifest.json."""
import glob
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CI = os.path.normpath(os.path.join(HERE, "..", ".."))
LOCAL = os.path.join(CI, "local", "lusitanian_heavy_v1")
DST_DIR = "lusitanian_heavy_v1"

FILES = {  # private repo path -> local path (relative to LOCAL)
    "runtime/lusitanian_heavy_v1.glb": "out/lusitanian_heavy_v1.glb",
    "intermediate/lusheavy_v1_rig_nogrip.glb": "out/lusheavy_v1_rig.glb",
    "source/lusheavy_v1_source.glb": "source/lusheavy_v1_source.glb",
    "source/lusheavy_v1_remesh_quad.glb": "game/lusheavy_v1_remesh_quad.glb",
    "source/lusheavy_v1_meshy_rigged.glb": "rig/lusheavy_v1_rigged.glb",
    "source/anims/meshy_walking.glb": "anims/meshy_walking.glb",
    "source/anims/meshy_running.glb": "anims/meshy_running.glb",
    "source/anims/meshy_89_guard.glb": "anims/meshy_89_guard.glb",
    "source/anims/meshy_146_block.glb": "anims/meshy_146_block.glb",
    "source/anims/meshy_240_attack.glb": "anims/meshy_240_attack.glb",
    "reference/lusheavy_v1_reference.png": "reference/image_0.png",
    "reference/prompt_reference.txt": "prompt_reference.txt",
    "review/final_front.png": "review/final_front.png",
    "review/final_side.png": "review/final_side.png",
    "review/final_back.png": "review/final_back.png",
    "review/source_sheet.jpg": "review/source_sheet.jpg",
    "review/remesh_sheet.jpg": "review/remesh_sheet.jpg",
    "review/rig_tpose_sheet.jpg": "review/rig_tpose_sheet.jpg",
    "review/clips_sheet.jpg": "review/clips_v1.jpg",
    "review/stress_upper.jpg": "review/stress_upper.jpg",
    "review/stress_lower.jpg": "review/stress_lower.jpg",
    "review/grip_sheet.jpg": "review/grip_sheet.jpg",
    "review/godot_sheet.jpg": "review/godot_sheet.jpg",
    "review/godot_report.json": "review/godot_report.json",
    "review/all_clips.mp4": "review/gif/all_clips.mp4",
}
for g in sorted(glob.glob(os.path.join(LOCAL, "review", "gif", "*.gif"))):
    FILES["review/gif/" + os.path.basename(g)] = os.path.relpath(g, LOCAL)


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def meshy_log():
    proj = glob.glob(os.path.join(LOCAL, "2026*"))[0]
    tasks = []
    for p in sorted(glob.glob(os.path.join(proj, "task_*.json"))):
        t = json.load(open(p))
        if "id" not in t:  # CLI envelope around the API task
            t = t.get("result", t).get("task", t.get("result", t))
        tasks.append({k: t.get(k) for k in ("id", "type", "name", "status", "consumed_credits", "created_at", "finished_at")
                      if t.get(k) is not None})
    return tasks


# V1.1: private repo path -> local path (relative to local/lusitanian_heavy_v1_1/). No Meshy sources: V1.1 derives from
# V1's runtime GLB, which stays in lusitanian_heavy_v1/.
LOCAL11 = os.path.join(CI, "local", "lusitanian_heavy_v1_1")
FILES11 = {"runtime/lusitanian_heavy_v1_1.glb": "tmp/lh_v11.glb", "intermediate/clips_v11.json": "tmp/clips_v11.json"}
for sub in ("gif/*.gif", "stills/*.png", "closeups/*.png", "*.json"):
    for g in sorted(glob.glob(os.path.join(LOCAL11, "review", sub))):
        FILES11["review/" + os.path.relpath(g, os.path.join(LOCAL11, "review"))] = os.path.relpath(g, LOCAL11)


def stage(repo, dst, local, files):
    entries = []
    for rel, src in files.items():
        d = os.path.join(repo, dst, rel)
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copyfile(os.path.join(local, src), d)
        entries.append({"path": f"{dst}/{rel}", "bytes": os.path.getsize(d), "sha256": sha(d)})
    return entries


# V1.2 (spearman): runtime GLB, the helmet GLB (build_helmet.gd), cooked clips, review media and report. No Meshy sources
# either: V1.2 derives from V1's runtime GLB too.
LOCAL12 = os.path.join(CI, "local", "lusitanian_heavy_v1_2")
FILES12 = {"runtime/lusitanian_heavy_v1_2.glb": "tmp/lh_v12.glb", "runtime/lusitanian_helmet_v1_2.glb": "tmp/helmet.glb",
           "intermediate/clips_v12.json": "tmp/clips_v12.json"}
for sub in ("gif/*.gif", "closeups/*.png", "*.json"):
    for g in sorted(glob.glob(os.path.join(LOCAL12, "review", sub))):
        FILES12["review/" + os.path.relpath(g, os.path.join(LOCAL12, "review"))] = os.path.relpath(g, LOCAL12)


# V1.3: runtime GLB, procedural bronze helmet (build_helmet_v13.gd), cooked clips, review media and report, plus the one
# Meshy text-to-3D preview of a helmet that was tried and rejected (kept as a record of what the credits bought).
LOCAL13 = os.path.join(CI, "local", "lusitanian_heavy_v1_3")
FILES13 = {"runtime/lusitanian_heavy_v1_3.glb": "tmp/lh_v13.glb", "runtime/lusitanian_helmet_v1_3.glb": "tmp/helmet_v13.glb",
           "intermediate/clips_v13.json": "tmp/clips_v13.json",
           "rejected/meshy_helmet_preview.glb": "meshy_helmet/preview.glb",
           "rejected/meshy_helmet_preview.png": "meshy_helmet/preview_thumb.png"}
for sub in ("gif/*.gif", "compare/*.gif", "helmet/*", "closeups/*.png", "*.json", "*.txt"):
    for g in sorted(glob.glob(os.path.join(LOCAL13, "review", sub))):
        FILES13["review/" + os.path.relpath(g, os.path.join(LOCAL13, "review"))] = os.path.relpath(g, LOCAL13)


# V1.4: runtime GLB, procedural disc cuirass (build_armor_v14.gd) with its analytic proxy, cooked clips, review media and
# report. The helmet is V1.3's, unchanged, and is not copied again.
LOCAL14 = os.path.join(CI, "local", "lusitanian_heavy_v1_4")
FILES14 = {"runtime/lusitanian_heavy_v1_4.glb": "tmp/lh_v14.glb", "runtime/lusitanian_armor_v1_4.glb": "tmp/armor_v14.glb",
           "runtime/lusitanian_armor_v1_4.glb.json": "tmp/armor_v14.glb.json",
           "intermediate/clips_v14.json": "tmp/clips_v14.json"}
for sub in ("gif/*.gif", "compare/*.gif", "armor/*", "*.json"):
    for g in sorted(glob.glob(os.path.join(LOCAL14, "review", sub))):
        FILES14["review/" + os.path.relpath(g, os.path.join(LOCAL14, "review"))] = os.path.relpath(g, LOCAL14)

# V1.5: runtime GLB, the reshaped base it was cooked on (reshape_v15.py: arms and hands at 90 %, leaner body), cooked
# clips, review media and report. No cuirass; the helmet is V1.3's.
LOCAL15 = os.path.join(CI, "local", "lusitanian_heavy_v1_5")
FILES15 = {"runtime/lusitanian_heavy_v1_5.glb": "tmp/lh_v15.glb", "intermediate/base_v15.glb": "tmp/base_v15.glb",
           "intermediate/clips_v15.json": "tmp/clips_v15.json"}
for sub in ("gif/*.gif", "compare/*.gif", "body/*", "*.json"):
    for g in sorted(glob.glob(os.path.join(LOCAL15, "review", sub))):
        FILES15["review/" + os.path.relpath(g, os.path.join(LOCAL15, "review"))] = os.path.relpath(g, LOCAL15)

def meshy_log13():
    """Ids, status and credits of the V1.3 Meshy tasks; never the signed asset URLs the snapshots carry."""
    out = []
    for p in sorted(glob.glob(os.path.join(LOCAL13, "meshy_helmet", "task_*.json"))):
        t = json.load(open(p))
        if "id" in t and "status" in t:
            out.append({k: t.get(k) for k in ("id", "mode", "status", "consumed_credits", "created_at", "finished_at",
                                              "prompt", "art_style") if t.get(k) is not None})
    return out


def main_v11(repo, dst="lusitanian_heavy_v1_1", local=LOCAL11, files=FILES11, name="lusitanian-heavy-v1.1-manifest.json"):
    entries = stage(repo, dst, local, files)
    path = os.path.join(CI, "data", name)
    manifest = json.load(open(path, encoding="utf-8"))  # hand-written metadata; only the file list is regenerated
    manifest["files"] = entries
    for p in (os.path.join(repo, dst, "MANIFEST.json"), path):
        with open(p, "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2, ensure_ascii=False)
            f.write("\n")
    print(f"staged {len(entries)} files, {sum(e['bytes'] for e in entries) / 1e6:.1f} MB")


def main():
    repo = sys.argv[1]
    if "--v11" in sys.argv:
        return main_v11(repo)
    if "--v12" in sys.argv:
        return main_v11(repo, "lusitanian_heavy_v1_2", LOCAL12, FILES12, "lusitanian-heavy-v1.2-manifest.json")
    if "--v13" in sys.argv:
        log = meshy_log13()
        assert log and all("http" not in json.dumps(t) for t in log), "Meshy log missing or carries URLs"
        os.makedirs(os.path.join(repo, "lusitanian_heavy_v1_3"), exist_ok=True)
        with open(os.path.join(repo, "lusitanian_heavy_v1_3", "meshy_tasks.json"), "w") as f:
            json.dump(log, f, indent=2)
        return main_v11(repo, "lusitanian_heavy_v1_3", LOCAL13, FILES13, "lusitanian-heavy-v1.3-manifest.json")
    if "--v15" in sys.argv:
        return main_v11(repo, "lusitanian_heavy_v1_5", LOCAL15, FILES15, "lusitanian-heavy-v1.5-manifest.json")
    if "--v14" in sys.argv:
        return main_v11(repo, "lusitanian_heavy_v1_4", LOCAL14, FILES14, "lusitanian-heavy-v1.4-manifest.json")
    out = os.path.join(repo, DST_DIR)
    entries = stage(repo, DST_DIR, LOCAL, FILES)
    log = meshy_log()
    with open(os.path.join(out, "meshy_tasks.json"), "w") as f:
        json.dump(log, f, indent=2)  # ids and credits only: the task snapshots carry signed URLs
    manifest = json.load(open(os.path.join(CI, "data", "lusitanian-heavy-v1-manifest.json")))
    manifest["files"] = entries
    manifest["meshy"]["tasks"] = log
    for path in (os.path.join(out, "MANIFEST.json"), os.path.join(CI, "data", "lusitanian-heavy-v1-manifest.json")):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2, ensure_ascii=False)
            f.write("\n")
    print(f"staged {len(entries)} files, {sum(e['bytes'] for e in entries) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
