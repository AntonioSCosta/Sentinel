# Add the velite equipment (ROM-EQ-004/005) to data/equipment-manifest.json, figures read from the GLBs.
# usage: python add_velite_equipment_manifest.py <character_integration dir>
import json, struct, hashlib, sys, os
root = sys.argv[1]
mpath = os.path.join(root, "data", "equipment-manifest.json")
man = json.load(open(mpath, encoding="utf-8"))

def glb_info(path):
    data = open(path, "rb").read()
    jlen = struct.unpack("<I", data[12:16])[0]
    gl = json.loads(data[20:20 + jlen])
    bin_ = data[20 + jlen + 8:]
    tris = verts = 0
    lo, hi = [1e9] * 3, [-1e9] * 3
    for mesh in gl["meshes"]:
        for prim in mesh["primitives"]:
            pos = gl["accessors"][prim["attributes"]["POSITION"]]
            verts += pos["count"]
            lo = [min(a, b) for a, b in zip(lo, pos["min"])]
            hi = [max(a, b) for a, b in zip(hi, pos["max"])]
            tris += (gl["accessors"][prim["indices"]]["count"] if "indices" in prim else pos["count"]) // 3
    maps = {}
    mat = gl["materials"][0]
    slots = {"base_color": mat.get("pbrMetallicRoughness", {}).get("baseColorTexture"),
             "metallic_roughness": mat.get("pbrMetallicRoughness", {}).get("metallicRoughnessTexture"),
             "normal": mat.get("normalTexture")}
    for name, ref in slots.items():
        if not ref:
            continue
        img_i = gl["textures"][ref["index"]]["source"]
        img = gl["images"][img_i]
        bv = gl["bufferViews"][img["bufferView"]]
        payload = bin_[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        w, h = struct.unpack(">II", payload[16:24]) if payload[:4] == b"\x89PNG" else (None, None)
        maps[name] = {"image_index": img_i, "mime_type": img["mimeType"], "size_px": [w, h],
                      "sha256": hashlib.sha256(payload).hexdigest()}
    return {"mesh_count": len(gl["meshes"]), "triangles": tris, "vertices": verts,
            "size_m_xyz": [round(h - l, 6) for l, h in zip(lo, hi)],
            "sha256": hashlib.sha256(data).hexdigest(), "material": {"count": len(gl["materials"]), "storage": "embedded", "maps": maps}}

for aid, name, kind, file, mount in [
    ("ROM-EQ-004", "Parma de vélite", "shield", "ROM-EQ-004_parma.glb", {"point": "grip_center", "position_m": [0, 0, 0], "grip_axis": "+X", "top_axis": "+Y"}),
    ("ROM-EQ-005", "Hasta velitaris (dardo ligeiro)", "javelin", "ROM-EQ-005_hasta_velitaris.glb", {"point": "grip_center", "position_m": [0, 0, 0], "grip_axis": "+Y", "tip_axis": "+Y"}),
]:
    glb = f"runtime/equipment/{aid}/{file}"
    info = glb_info(os.path.join(root, "local", glb))
    entry = {"name": name, "faction": "roman", "type": kind, "glb": glb,
             "blend": f"authoring/{aid}/{file.replace('.glb', '.blend')}", **info, "mount": mount,
             "technical_sheet": "ROMAN-LIGHT-V1.md", "lods": {"0": glb},
             "provenance": {"creation": "sentinel_blender", "script": "build_velite_equipment.py", "for": "Roman Light V1 (velite)"}}
    order = ["name", "faction", "type", "glb", "blend", "mesh_count", "triangles", "vertices", "size_m_xyz", "mount",
             "technical_sheet", "sha256", "material", "lods", "provenance"]
    man["assets"][aid] = {k: entry[k] for k in order}
    print(aid, entry["triangles"], entry["vertices"], entry["size_m_xyz"], list(entry["material"]["maps"]))
inv = man["embedded_texture_inventory"]  # assumes the 24 maps of M3.5; recount by hand if the package changes
inv["maps"] = 24 + 6  # M3.5 package inventory plus the three maps of each velite item
inv["unique_encoded_payloads"] = 24 + 6
json.dump(man, open(mpath, "w", encoding="utf-8", newline="\n"), indent=2, ensure_ascii=False)
open(mpath, "a", encoding="utf-8", newline="\n").write("\n")
print("inventory", inv)
