"""Stage Viriato V1 assets in the private assets repository and write the SHA-256 manifest (private and public mirror).

usage: python package_assets.py <work dir> <private repo checkout> [--stage NAME]
<work dir> holds the files named in FILES (local, never in the public Git). Copies them to <repo>/viriato_v1/,
writes the Meshy task log without signed URLs (meshy_tasks.json) and MANIFEST.json, and mirrors the manifest
(hashes and metadata only) to character_integration/data/viriato-v1-manifest.json."""
import glob
import hashlib
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CI = os.path.normpath(os.path.join(HERE, "..", ".."))
DST = "viriato_v1"

FILES = {  # private repo path (under viriato_v1/) -> work dir path
    "reference/concept_A.png": "../A.png",
    "reference/concept_A2.png": "../A2.png",
    "reference/concept_B.png": "../B.png",
    "reference/concept_C.png": "../C.png",
    "reference/reference_tpose.png": "../ref.png",
    "reference/DIRECOES.md": "../DIRECOES.md",
    "reference/prompt_A.txt": "../pA.txt",
    "reference/prompt_A2.txt": "../pA2.txt",
    "reference/prompt_B.txt": "../pB.txt",
    "reference/prompt_C.txt": "../pC.txt",
    "reference/prompt_reference.txt": "../pRef.txt",
    "source/viriato_meshy_highpoly.glb": "viriato_meshy.glb",
    "source/viriato_remesh_quad.glb": "viriato_remesh_quad.glb",
    "source/viriato_meshy_rigged.glb": "viriato_meshy_rigged.glb",
    "source/anims/meshy_walking.glb": "rig_walking.glb",
    "source/anims/meshy_running.glb": "rig_running.glb",
    "source/anims/meshy_action_89_guard.glb": "anim_89.glb",
    "source/anims/meshy_action_146_block.glb": "anim_146.glb",
    "source/anims/meshy_action_240_attack.glb": "anim_240.glb",
    "intermediate/viriato_remesh_quad.blend": "viriato_remesh_quad.blend",
    "intermediate/viriato_rig.blend": "viriato_rig.blend",
    "intermediate/textures/texture_0.png": "textures/texture_0.png",
    "intermediate/textures/texture_0_metallic_roughness.png": "textures/texture_0_metallic_roughness.png",
    "intermediate/textures/normal.png": "textures/normal.png",
    "runtime/viriato_v1_rig.glb": "viriato_rig.glb",
    "review/body_sheet.jpg": "viriato_v1_corpo.jpg",
    "review/clips_raw.jpg": "clips.jpg",
}
OPTIONAL = {  # added by later stages when present
    "runtime/viriato_v1.glb": "out/viriato_v1.glb",
    "intermediate/viriato_v1.blend": "out/viriato_v1.blend",
    "intermediate/textures_fixed/texture_0.png": "out/textures/texture_0.png",
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def task_log(work):
    """Meshy task records without signed URLs: id, type, status, credits, timestamps."""
    out = []
    for p in sorted(glob.glob(os.path.join(work, "..", "wait*.json"))):
        text = open(p).read()
        if "{" not in text:
            continue
        d = json.loads(text[text.index("{"):])
        t = (d.get("result") or {}).get("task") or d.get("result") or {}
        if not isinstance(t, dict) or not t.get("task_id"):
            continue
        out.append({k: t.get(k) for k in ("task_id", "type", "status", "consumed_credits", "created_at", "finished_at")})
    for r in out:  # paranoia: no URL may survive
        assert not re.search(r"https?://", json.dumps(r)), r
    return out


def main():
    work, repo = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    stage = sys.argv[sys.argv.index("--stage") + 1] if "--stage" in sys.argv else "checkpoint"
    root = os.path.join(repo, DST)
    files = {}
    for dst, src in list(FILES.items()) + list(OPTIONAL.items()):
        sp = os.path.normpath(os.path.join(work, src))
        if not os.path.exists(sp):
            if dst in FILES:
                sys.exit(f"missing {sp}")
            continue
        dp = os.path.join(root, dst)
        os.makedirs(os.path.dirname(dp), exist_ok=True)
        shutil.copyfile(sp, dp)
        files[f"{DST}/{dst}"] = {"bytes": os.path.getsize(dp), "sha256": sha256(dp)}
    tasks = task_log(work)
    with open(os.path.join(root, "meshy_tasks.json"), "w") as f:
        json.dump(tasks, f, indent=2)
    manifest = {
        "schema_version": 1,
        "unit": "viriato",
        "name": "Viriato V1 · herói lusitano (Tribola, 147 a.C.), direção A combinada, com torque",
        "status": f"experimental ({stage}); aprovação visual definitiva pendente do mantenedor",
        "branch": "feature/viriato-v1",
        "storage": {
            "public_repo": "AntonioSCosta/Sentinel: scripts (character_integration/tools/viriato/) e este manifesto "
                           "(character_integration/data/viriato-v1-manifest.json); sem recursos Meshy",
            "private_repo": "AntonioSCosta/sentinel-assets (privado, Git LFS), pasta viriato_v1/",
        },
        "licence": "Meshy, plano pago: Customer Output (modelo, texturas, imagens) e Service Assets (animações, só "
                   "aplicadas à personagem). Só em repositório privado.",
        "meshy": {"tasks": tasks, "credits_total": sum(t["consumed_credits"] or 0 for t in tasks),
                  "balance_before_concepts": 982},
        "rig": "28 ossos mixamorig:*, pose T, metros (convert_rig.py do Lusitanian Heavy), 1,74 m, anca 0,9548 m",
        "files": files,
    }
    for path in (os.path.join(root, "MANIFEST.json"), os.path.join(CI, "data", "viriato-v1-manifest.json")):
        with open(path, "w") as f:
            json.dump(manifest, f, indent=2, ensure_ascii=False)
    print(f"staged {len(files)} files, {manifest['meshy']['credits_total']} Meshy credits logged")


if __name__ == "__main__":
    main()
