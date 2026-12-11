"""Write the Lusitanian Heavy V1.1 GLB: the V1 GLB with its animations replaced by the clips cooked by cook_v11.gd.

Mesh, skin, rig, morphs, materials and textures are copied byte for byte: only the `animations` array changes, the
data of dropped clips is removed and the binary chunk is repacked. Clips listed in --keep are carried over from V1
unchanged (same channels, same bytes). --v1-prefix also carries every V1 clip under that prefix (viewer comparison
build only, never the game file). Self-check: every kept accessor's bytes are compared before and after.

usage: python inject_clips.py <v1.glb> <clips.json> <out.glb> [--keep LH_walk LH_run] [--v1-prefix V1/]
"""
import argparse
import hashlib
import json
import struct

import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument("v1")
ap.add_argument("clips")
ap.add_argument("out")
ap.add_argument("--keep", nargs="*", default=[])
ap.add_argument("--v1-prefix")
a = ap.parse_args()


def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + n])
    off = 20 + n
    return g, b[off + 8: off + 8 + struct.unpack("<I", b[off:off + 4])[0]]


g, bin_ = read_glb(a.v1)
cooked = json.load(open(a.clips))


def view_bytes(gl, data, i):
    bv = gl["bufferViews"][i]
    return data[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]


def acc_views(ac):
    """bufferViews an accessor reads: its own and, for sparse ones (the grip morphs), indices and values."""
    v = [ac["bufferView"]] if "bufferView" in ac else []
    if "sparse" in ac:
        v += [ac["sparse"]["indices"]["bufferView"], ac["sparse"]["values"]["bufferView"]]
    return v


def acc_digest(gl, data, i):
    ac = gl["accessors"][i]
    h = hashlib.sha256(json.dumps({k: v for k, v in ac.items() if k not in ("bufferView", "sparse")}, sort_keys=True).encode())
    for vi in acc_views(ac):
        h.update(view_bytes(gl, data, vi))
    return h.hexdigest()


# 1. animations to keep from V1, plus the V1 comparison copies
v1_anims = {an["name"]: an for an in g.get("animations", [])}
anims = [v1_anims[k] for k in a.keep]
if a.v1_prefix:
    for an in g.get("animations", []):
        anims.append(dict(an, name=a.v1_prefix + an["name"]))

# 2. garbage-collect accessors and bufferViews nobody uses any more
used_acc = set()
for m in g["meshes"]:
    for p in m["primitives"]:
        used_acc.update(p["attributes"].values())
        if "indices" in p:
            used_acc.add(p["indices"])
        for t in p.get("targets", []):
            used_acc.update(t.values())
for s in g.get("skins", []):
    if "inverseBindMatrices" in s:
        used_acc.add(s["inverseBindMatrices"])
for an in anims:
    for sm in an["samplers"]:
        used_acc.update((sm["input"], sm["output"]))
before = {i: acc_digest(g, bin_, i) for i in used_acc}
acc_map = {old: new for new, old in enumerate(sorted(used_acc))}
used_views = {v for i in used_acc for v in acc_views(g["accessors"][i])} | {im["bufferView"] for im in g.get("images", []) if "bufferView" in im}
view_map = {old: new for new, old in enumerate(sorted(used_views))}
blob = bytearray()
views = []
for old in sorted(used_views):
    bv = dict(g["bufferViews"][old])
    data = view_bytes(g, bin_, old)
    while len(blob) % 4:
        blob.append(0)
    bv["byteOffset"] = len(blob)
    blob += data
    views.append(bv)
accessors = []
for old in sorted(used_acc):
    ac = json.loads(json.dumps(g["accessors"][old]))
    if "bufferView" in ac:
        ac["bufferView"] = view_map[ac["bufferView"]]
    if "sparse" in ac:
        for part in ("indices", "values"):
            ac["sparse"][part]["bufferView"] = view_map[ac["sparse"][part]["bufferView"]]
    accessors.append(ac)
for m in g["meshes"]:
    for p in m["primitives"]:
        p["attributes"] = {k: acc_map[v] for k, v in p["attributes"].items()}
        if "indices" in p:
            p["indices"] = acc_map[p["indices"]]
        if "targets" in p:
            p["targets"] = [{k: acc_map[v] for k, v in t.items()} for t in p["targets"]]
for s in g.get("skins", []):
    if "inverseBindMatrices" in s:
        s["inverseBindMatrices"] = acc_map[s["inverseBindMatrices"]]
for im in g.get("images", []):
    if "bufferView" in im:
        im["bufferView"] = view_map[im["bufferView"]]
for an in anims:
    an["samplers"] = [dict(sm, input=acc_map[sm["input"]], output=acc_map[sm["output"]]) for sm in an["samplers"]]
g["bufferViews"], g["accessors"] = views, accessors


def add(arr, kind):
    arr = np.ascontiguousarray(arr, np.float32)
    while len(blob) % 4:
        blob.append(0)
    g["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes})
    blob.extend(arr.tobytes())
    ac = {"bufferView": len(g["bufferViews"]) - 1, "componentType": 5126, "count": len(arr), "type": kind}
    if kind == "SCALAR":
        ac["min"], ac["max"] = [float(arr.min())], [float(arr.max())]
    g["accessors"].append(ac)
    return len(g["accessors"]) - 1


# 3. cooked clips: a rotation channel for every bone, translation for the hips, linear at 30 Hz
node = {n.get("name"): i for i, n in enumerate(g["nodes"])}
for name, clip in cooked["clips"].items():
    t = add(np.array(clip["times"]), "SCALAR")
    samplers, channels = [], []
    for bone, rows in clip["rot"].items():
        q = np.array(rows, float)
        for i in range(1, len(q)):  # keep the shortest path between keys
            if np.dot(q[i], q[i - 1]) < 0:
                q[i] = -q[i]
        q /= np.linalg.norm(q, axis=1, keepdims=True)
        samplers.append({"input": t, "output": add(q, "VEC4"), "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": node["mixamorig:" + bone], "path": "rotation"}})
    samplers.append({"input": t, "output": add(np.array(clip["hips"]), "VEC3"), "interpolation": "LINEAR"})
    channels.append({"sampler": len(samplers) - 1, "target": {"node": node["mixamorig:Hips"], "path": "translation"}})
    anims.append({"name": name, "samplers": samplers, "channels": channels})
g["animations"] = anims

after = {acc_map[i]: acc_digest(g, bytes(blob), acc_map[i]) for i in used_acc}
assert all(before[i] == after[acc_map[i]] for i in used_acc), "a carried accessor changed"
while len(blob) % 4:
    blob.append(0)
g["buffers"] = [{"byteLength": len(blob)}]
js = json.dumps(g, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
glb = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
glb += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob)
open(a.out, "wb").write(glb)
print("WROTE", a.out, len(glb), "bytes;", len(anims), "clips:", [an["name"] for an in anims])
print("carried accessors unchanged:", len(used_acc))
