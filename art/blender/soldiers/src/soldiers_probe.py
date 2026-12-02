"""Measures the body and the tactical figures, to fit the kit to the head actually used in Tribola.

  python art/blender/soldiers/src/soldiers_probe.py assets/chars/body.bin

Prints the head envelope (vertices weighted mostly to `Head`), the bind-pose world matrices of the
bones the kit hangs from, and the same numbers read from a Troops export (`troops.json`+`troops.bin`),
so a helmet can be built to the skull that is on screen instead of to the demo body.
"""

import json
import struct
import sys

import numpy as np


def read_glb(path):
    b = open(path, "rb").read()
    assert b[:4] == b"glTF"
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    return j, b, off + 8, bl


def accessor(j, blob, base, i):
    a = j["accessors"][i]
    bv = j["bufferViews"][a["bufferView"]]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    dt = {5120: "i1", 5121: "u1", 5122: "i2", 5123: "u2", 5125: "u4", 5126: "f4"}[a["componentType"]]
    start = base + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    item = np.dtype("<" + dt).itemsize * ncomp
    stride = bv.get("byteStride") or item
    if stride != item:   # interleaved attributes
        raw = np.frombuffer(blob, dtype=np.uint8, count=a["count"] * stride, offset=start)
        arr = raw.reshape(a["count"], stride)[:, :item].copy().view("<" + dt)
    else:
        arr = np.frombuffer(blob, dtype=np.dtype("<" + dt), count=a["count"] * ncomp, offset=start)
    return arr.reshape(a["count"], ncomp)


def trs_matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    t = np.array(n.get("translation", [0, 0, 0]), float)
    r = np.array(n.get("rotation", [0, 0, 0, 1]), float)
    s = np.array(n.get("scale", [1, 1, 1]), float)
    x, y, z, w = r
    R = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])
    L = np.eye(4)
    L[:3, :3] = R @ np.diag(s)
    L[:3, 3] = t
    return L


def glb_world(j, joints):
    out = {}

    def walk(ni, parent):
        n = j["nodes"][ni]
        M = parent @ trs_matrix(n)
        for c in n.get("children", []):
            walk(c, M)
        if ni in joints:
            out[ni] = M

    for r in j["scenes"][0]["nodes"]:
        walk(r, np.eye(4))
    return out


def body_head(path):
    j, blob, base, _ = read_glb(path)
    skin = j["skins"][0]
    names = [j["nodes"][i].get("name") for i in skin["joints"]]
    W = glb_world(j, set(skin["joints"]))
    bones = {names[k]: W[skin["joints"][k]] for k in range(len(names))}
    P = J = Wt = None
    for m in j["meshes"]:
        for pr in m["primitives"]:
            a = pr["attributes"]
            if "JOINTS_0" not in a:
                continue
            p = accessor(j, blob, base, a["POSITION"]).astype(float)
            if P is None or len(p) > len(P):
                P = p
                J = accessor(j, blob, base, a["JOINTS_0"]).astype(int)
                Wt = accessor(j, blob, base, a["WEIGHTS_0"]).astype(float)
    # JOINTS_0 comes as bytes with padding above the 65 joints: ignore the padded slots
    Jw = np.where(J < len(names), Wt, 0.0)
    dom = np.where(Jw.max(1) > 0, J[np.arange(len(P)), np.argmax(Jw, 1)], 0)
    head = P[np.array([names[c] == "Head" for c in dom])]
    return bones, head


def troops_head(js, bn):
    m = json.load(open(js))
    b = open(bn, "rb").read()
    sk = m["skeleton"]
    names = [s["name"] for s in sk]
    hi = names.index("Head")

    def f32(e):
        return np.frombuffer(b, dtype="<f4", count=e["n"], offset=e["off"])

    def u16(e):
        return np.frombuffer(b, dtype="<u2", count=e["n"], offset=e["off"])

    e = m["variants"]["legionario"][0]
    p = f32(e["pos"]).reshape(-1, 3)
    jn = u16(e["bones"]).reshape(-1, 4)
    w = f32(e["weights"]).reshape(-1, 4)
    hw = w[:, 0] * (jn[:, 0] == hi) + w[:, 1] * (jn[:, 1] == hi) + w[:, 2] * (jn[:, 2] == hi) + w[:, 3] * (jn[:, 3] == hi)
    return p[hw > 0.6]


def report(label, head):
    lo, hi = head.min(0), head.max(0)
    print("%s: %d verts  x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]  w %.3f d %.3f  centre y %.3f"
          % (label, len(head), lo[0], hi[0], lo[1], hi[1], lo[2], hi[2],
             hi[0] - lo[0], hi[2] - lo[2], (lo[1] + hi[1]) / 2))


if __name__ == "__main__":
    body = sys.argv[1]
    bones, head = body_head(body)
    report("body.glb (Sentinel)", head)
    for b in ("Head", "hand_l", "hand_r", "spine_01", "calf_l", "calf_r"):
        print("  bind %-8s t=%s" % (b, np.round(bones[b][:3, 3], 4)))
    if len(sys.argv) > 2:
        report("troops.bin (Tribola)", troops_head(sys.argv[2] + "/troops.json", sys.argv[2] + "/troops.bin"))
