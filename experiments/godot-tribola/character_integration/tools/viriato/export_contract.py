"""Viriato V1 integration contract (Character Integration Standard §16), in the Lusitanian Heavy's format.

usage: python export_contract.py <viriato_v1.glb> <viriato_v1_meta.json> <viriato_kit_sockets.json> <clips_v1.json>
                                 <validation report.json> <out data/viriato-integration.json>

Reads only the runtime files the cook and the validator wrote; writes no asset. The GLB is identified by its SHA-256
(the file itself stays in the private sentinel-assets repo)."""
import hashlib
import json
import sys

LOOPS = {"VIR_idle", "VIR_walk", "VIR_run", "VIR_idle_melee", "VIR_walk_melee", "VIR_run_melee", "VIR_guard"}
# the Lusitanian Heavy's blend times for the same state changes (validate_viriato.gd PAIRS)
BLENDS = [["VIR_idle", "VIR_walk", 0.25], ["VIR_walk", "VIR_idle", 0.25], ["VIR_walk", "VIR_run", 0.2], ["VIR_run", "VIR_walk", 0.2],
          ["VIR_idle_melee", "VIR_walk_melee", 0.25], ["VIR_walk_melee", "VIR_run_melee", 0.2], ["VIR_run_melee", "VIR_walk_melee", 0.2],
          ["VIR_idle_melee", "VIR_guard", 0.4], ["VIR_guard", "VIR_idle_melee", 0.4], ["VIR_walk_melee", "VIR_guard", 0.3],
          ["VIR_run_melee", "VIR_guard", 0.3], ["VIR_guard", "VIR_cut", 0.15], ["VIR_cut", "VIR_guard", 0.3],
          ["VIR_guard", "VIR_thrust", 0.15], ["VIR_thrust", "VIR_guard", 0.3], ["VIR_guard", "VIR_block", 0.12],
          ["VIR_block", "VIR_guard", 0.25], ["VIR_idle", "VIR_throw", 0.2], ["VIR_throw", "VIR_reload", 0.2],
          ["VIR_reload", "VIR_idle", 0.25], ["VIR_walk", "VIR_throw", 0.25], ["VIR_idle", "VIR_draw", 0.25], ["VIR_draw", "VIR_guard", 0.2]]
# Tribola facade clip names -> Viriato clips, per loadout (skirmish: two javelins, caetra on the back; melee: falcata + caetra)
TRIBOLA = {
    "skirmish_loops": {"_default": "VIR_idle", "Idle": "VIR_idle", "Walk": "VIR_walk", "Crouch_Fwd": "VIR_walk", "Jog_Fwd": "VIR_run", "Sprint": "VIR_run"},
    "melee_loops": {"_default": "VIR_guard", "Idle": "VIR_idle_melee", "Walk": "VIR_walk_melee", "Jog_Fwd": "VIR_run_melee", "Sprint": "VIR_run_melee",
                    "Idle_Shield": "VIR_guard", "Sword_Idle": "VIR_guard"},
    "oneshots": {"Sword_Regular_A": "VIR_cut", "Sword_Regular_B": "VIR_thrust", "Sword_Attack": "VIR_cut", "Shield_OneShot": "VIR_block",
                 "OverhandThrow": "VIR_throw"},
    "loadout_change": {"skirmish->melee": "VIR_draw", "after_throw": "VIR_reload"},
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main(glb, meta_p, sockets_p, clips_p, report_p, out):
    meta = json.load(open(meta_p))
    sockets = json.load(open(sockets_p))["sockets"]
    clips = json.load(open(clips_p))["clips"]
    report = json.load(open(report_p))
    failed = [c["check"] for c in report["checks"] if c["ok"] is False]
    holds = {k: {"bone": v["bone"], "pivot": [round(x, 6) for x in v["item_in_hand"]],
                 "note": "item in the hand bone's rest frame (12 floats: basis columns x, y, z, then origin)"} for k, v in meta["holds"].items()}
    rest = {k: {"bone": v["bone"], "model_rest": v["model_rest_gltf"],
                "note": "item in model space at the T-pose (4x4 rows); placed as bone pose · bone rest⁻¹ · model_rest"} for k, v in sockets.items()}
    out_clips = {}
    for name, c in clips.items():
        ev = meta["events"].get(name, {})
        out_clips[name] = {
            "length_s": round(float(c["length"]), 4), "loop": name in LOOPS, "kind": "loop" if name in LOOPS else "oneshot",
            "kit": meta["kit"][name], "holds": meta["clip_holds"][name],
            "phases_s": meta["attack_phases"].get(name, {}), "events_s": ev.get("events", {}), "carriers": ev.get("carriers", []),
            "item_paths": name in meta["item_paths"] and any(not k.endswith(("_hand", "_target")) for k in meta["item_paths"][name]["paths"]),
            "morphs": "Grip_Left / Grip_Right = 1 on the hand that carries an item, 0.25 otherwise (viriato_review.gd)",
        }
    timings = {}
    for name in ["VIR_cut", "VIR_thrust", "VIR_throw"]:
        p = meta["attack_phases"][name]
        strike = p.get("strike", p.get("throw"))
        timings[name] = {"windup_s": strike[0], "hit_start_s": strike[0], "hit_end_s": strike[1], "total_s": out_clips[name]["length_s"],
                         "release_s": meta["events"].get(name, {}).get("events", {}).get("release", -1.0),
                         "status": "clip_measured", "source": "Viriato V1 cooked clip phases (cook_viriato.gd KEYED)"}
    contract = {
        "schema_version": 1, "unit": "viriato", "version": "V1",
        "generated_by": "character_integration/tools/viriato/export_contract.py",
        "source_glb_sha256": sha256(glb),
        "status": "experimental: awaiting visual approval; NOT connected to the UnitFactory or the battle (Standard §18.6)",
        "validation": {"report": "validate_viriato.gd", "checks": len(report["checks"]), "failed": len(failed), "failed_checks": failed},
        "conventions": {"units": "metres", "up": "+Y", "forward": "+Z", "left": "+X", "rest_pose": "T-pose",
                        "bone_prefix_godot": "mixamorig_", "bone_count": 28, "fps_cooked": meta["fps"],
                        "loop_mode": "glTF keeps no loop mode: apply loop per clip from this contract (Standard §14)"},
        "grips_model_m": {"left": [0.7684, 1.3663, -0.0358], "right": [-0.762, 1.3671, -0.0384]},
        "equipment": {
            "javelin": "LUS-EQ-005 (javelin_LUS-EQ-005.glb: 1.55 m, origin at the balance point 0.90 m from the butt, point +Z)",
            "javelin_spare": "LUS-EQ-005, second javelin in the left hand",
            "caetra": "assets/kit/models/caetra.glb (Tribola kit, the Lusitanian Heavy's)",
            "falcata": "assets/kit/models/falcata.glb (Tribola kit)",
            "scabbard": "viriato_scabbard.glb (built on the kit falcata's profile, build_kit.py)",
        },
        "holds": holds, "rest_sockets": rest, "clips": out_clips, "proposed_combat_timings": timings,
        "tribola_map": TRIBOLA, "blends_s": BLENDS, "default_blend_s": 0.2,
    }
    with open(out, "w", encoding="utf-8") as f:
        json.dump(contract, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print("WROTE", out, len(out_clips), "clips,", len(failed), "failed checks recorded")


if __name__ == "__main__":
    main(*sys.argv[1:7])
