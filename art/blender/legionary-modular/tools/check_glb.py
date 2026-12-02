"""Structural GLB report: meshes, skins, clips. No engine required."""
import json, struct, sys, os

def read_glb(path):
    with open(path, "rb") as f:
        magic, ver, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", path
        clen, ctype = struct.unpack("<I4s", f.read(8))
        return json.loads(f.read(clen))

for path in sys.argv[1:]:
    g = read_glb(path)
    tris = 0
    prims = 0
    for m in g.get("meshes", []):
        for p in m["primitives"]:
            prims += 1
            if "indices" in p:
                tris += g["accessors"][p["indices"]]["count"] // 3
    skins = g.get("skins", [])
    joints = max((len(s["joints"]) for s in skins), default=0)
    anims = [a.get("name", "?") for a in g.get("animations", [])]
    print(f"{os.path.basename(path):22s} nodes={len(g.get('nodes',[])):4d} "
          f"meshes={len(g.get('meshes',[])):3d} prims={prims:3d} tris={tris:6d} "
          f"mats={len(g.get('materials',[])):2d} skins={len(skins)} joints={joints} "
          f"anims={len(anims)} {sorted(anims)}")
