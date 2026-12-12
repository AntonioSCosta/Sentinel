"""Lusitanian Heavy V1.5 base: the V1 GLB with the arms and hands at ARM_SCALE (90 %) and a leaner body.

Asked for after V1.4: "diminui o comprimento dos braços para ficarem só 90% do que está agora, assim como as mãos" and
"torna o soldado menos robusto (menos massa muscular)". Nothing is regenerated: the same mesh, UVs, skin weights,
morph targets, materials, textures and 28-bone rig, with

- arms: every point skinned to an arm bone (Arm, ForeArm, Hand and the hand's end bone) is scaled by ARM_SCALE about
  that side's Arm joint (the shoulder ball), so the upper arm, forearm and hand are 90 % long and 90 % thick. The joints
  below the shoulder move with them (their local translations, and the translation keys of the V1 clips, times
  ARM_SCALE), and their inverse bind matrices are rebuilt, so the rest pose skins to the new shape exactly;
- less muscle: each vertex is pulled toward its bones by SLIM (per bone, blended by the skin weights): limbs radially
  toward the bone's own axis (no change of length), the trunk across (x) and through (z) about the trunk's own middle.
  The head, hands and feet keep their shape, so the helmet, the grips and the foot contacts are unchanged.

Normals follow the inverse transpose of each bone's map; the grip morphs' position deltas follow its linear part. Accessor min/max are
refreshed; every other byte of the binary chunk is copied.

Self-check (asserts): the rest pose rebuilt from the new joints and inverse bind matrices skins every vertex to its new
position (≤ 0.01 mm); forearm and hand bones are ARM_SCALE long; head vertices are unchanged; UVs, joints and weights
are byte-identical. Prints the measured girths before and after.

usage: python reshape_v15.py <v1.glb> <out.glb>
"""
import json
import struct
import sys

import numpy as np

ARM_SCALE = 0.90
# (across, through) for the trunk; one radial factor for a limb. 1.0 leaves the part as it is.
# A first, milder pass (thighs 0.93, calves 0.94, shoulders 0.93, upper arms 0.94, forearms 0.96, neck 0.95, trunk
# 0.95-0.96 x 0.94-0.95, hips 0.97) barely showed in the renders: the thighs still read as heavy. These are the values used.
SLIM = {"Neck": 0.93, "LeftShoulder": 0.90, "RightShoulder": 0.90,
        "LeftArm": 0.92, "RightArm": 0.92, "LeftForeArm": 0.94, "RightForeArm": 0.94,
        "Spine2": (0.93, 0.92), "Spine1": (0.93, 0.92), "Spine": (0.93, 0.93), "Hips": (0.94, 0.95),
        "LeftUpLeg": 0.88, "RightUpLeg": 0.88, "LeftLeg": 0.90, "RightLeg": 0.90}
# The limb axis runs from the bone to this child (both rest positions).
AXIS = {"Neck": "Head", "LeftShoulder": "LeftArm", "RightShoulder": "RightArm", "LeftArm": "LeftForeArm",
        "RightArm": "RightForeArm", "LeftForeArm": "LeftHand", "RightForeArm": "RightHand", "LeftUpLeg": "LeftLeg",
        "RightUpLeg": "RightLeg", "LeftLeg": "LeftFoot", "RightLeg": "RightFoot"}
P = "mixamorig:"
CTYPE = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + n])
    off = 20 + n
    m = struct.unpack("<I", b[off:off + 4])[0]
    return g, bytearray(b[off + 8:off + 8 + m])


def write_glb(path, g, bin_):
    j = json.dumps(g, separators=(",", ":")).encode()
    j += b" " * (-len(j) % 4)
    bin_ = bytes(bin_) + b"\0" * (-len(bin_) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(bin_)))
        f.write(struct.pack("<II", len(j), 0x4E4F534A) + j)
        f.write(struct.pack("<II", len(bin_), 0x004E4942) + bin_)


class Acc:
    """One accessor as a numpy view: get() copies it out, put() writes it back in place (same type and count)."""

    def __init__(self, g, bin_, i):
        self.a = g["accessors"][i]
        bv = g["bufferViews"][self.a["bufferView"]]
        self.dt = np.dtype(CTYPE[self.a["componentType"]])
        self.nc = NCOMP[self.a["type"]]
        self.n = self.a["count"]
        self.base = bv.get("byteOffset", 0) + self.a.get("byteOffset", 0)
        self.stride = bv.get("byteStride", self.dt.itemsize * self.nc)
        self.bin = bin_

    def _view(self):
        return np.lib.stride_tricks.as_strided(
            np.frombuffer(self.bin, self.dt, offset=self.base, count=(self.n - 1) * self.stride // self.dt.itemsize + self.nc),
            (self.n, self.nc), (self.stride, self.dt.itemsize))

    def get(self):
        return np.array(self._view(), dtype=np.float64 if self.dt.kind == "f" else self.dt)

    def put(self, v):
        rows = np.ascontiguousarray(np.asarray(v).reshape(self.n, self.nc), dtype=self.dt)
        buf = np.frombuffer(self.bin, np.uint8)
        width = self.dt.itemsize * self.nc
        for k in range(self.n) if self.stride != width else ():
            buf[self.base + k * self.stride:self.base + k * self.stride + width] = rows[k].view(np.uint8)
        if self.stride == width:
            buf[self.base:self.base + self.n * width] = rows.view(np.uint8).ravel()
        if "min" in self.a:
            self.a["min"] = [float(x) for x in rows.min(0)]
            self.a["max"] = [float(x) for x in rows.max(0)]


def trs(nd):
    m = np.eye(4)
    x, y, z, w = nd.get("rotation", [0, 0, 0, 1])
    m[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                 [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                 [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    m[:3, :3] *= np.asarray(nd.get("scale", [1, 1, 1]))
    m[:3, 3] = nd.get("translation", [0, 0, 0])
    return m


def globals_(g):
    parent = {c: i for i, nd in enumerate(g["nodes"]) for c in nd.get("children", [])}
    out = {}

    def G(i):
        if i not in out:
            out[i] = (G(parent[i]) if i in parent else np.eye(4)) @ trs(g["nodes"][i])
        return out[i]
    for i in range(len(g["nodes"])):
        G(i)
    return out, parent


def main(src, dst):
    g, bin_ = read_glb(src)
    nodes = g["nodes"]
    name = {i: nd.get("name", "").replace(P, "") for i, nd in enumerate(nodes)}
    byname = {v: k for k, v in name.items()}
    skin = g["skins"][0]
    joints = skin["joints"]
    prim = g["meshes"][0]["primitives"][0]
    mesh_node = next(i for i, nd in enumerate(nodes) if nd.get("mesh") == 0)
    G, parent = globals_(g)
    Mi = np.linalg.inv(G[mesh_node])  # everything below is in mesh space

    def pos(i):
        return (Mi @ G[i])[:3, 3]

    pa, na = Acc(g, bin_, prim["attributes"]["POSITION"]), Acc(g, bin_, prim["attributes"]["NORMAL"])
    V, N = pa.get(), na.get()
    J = Acc(g, bin_, prim["attributes"]["JOINTS_0"]).get().astype(int)
    W = Acc(g, bin_, prim["attributes"]["WEIGHTS_0"]).get()
    W = W / W.sum(1, keepdims=True)
    untouched = {k: bytes(Acc(g, bin_, prim["attributes"][k]).get().tobytes()) for k in ("TEXCOORD_0", "JOINTS_0", "WEIGHTS_0")}
    ibm_acc = Acc(g, bin_, skin["inverseBindMatrices"])
    IBM = ibm_acc.get().reshape(-1, 4, 4).transpose(0, 2, 1)  # column-major in the file

    def descendants(i):
        out = [i]
        for c in nodes[i].get("children", []):
            out += descendants(c)
        return out
    arm_root = {}  # node -> that side's shoulder ball (mesh space)
    for side in ("Left", "Right"):
        a = byname[side + "Arm"]
        for d in descendants(a):
            arm_root[d] = pos(a)

    # Per joint: affine map (L, t) of the bone's own vertices, mesh space.
    trunk_mid = {}
    dom = J[np.arange(len(V)), W.argmax(1)]
    for b in ("Spine2", "Spine1", "Spine", "Hips"):
        sel = V[(W * (J == joints.index(byname[b]))).sum(1) >= 0.3]  # Spine2 carries almost no weight: its bone z then
        trunk_mid[b] = 0.5 * (sel[:, 2].min() + sel[:, 2].max()) if len(sel) else pos(byname[b])[2]
    maps = []
    for j in joints:
        n = name[j]
        L, c = np.eye(3), np.zeros(3)
        s = SLIM.get(n, 1.0)
        if isinstance(s, tuple):
            L = np.diag([s[0], 1.0, s[1]])
            c = np.array([pos(j)[0], 0.0, trunk_mid[n]])
        elif s != 1.0:
            o = pos(j)
            u = pos(byname[AXIS[n]]) - o
            u /= np.linalg.norm(u)
            L = s * np.eye(3) + (1 - s) * np.outer(u, u)
            c = o
        t = c - L @ c
        if j in arm_root:
            A = arm_root[j]
            L, t = ARM_SCALE * L, A + ARM_SCALE * (t - A)
        maps.append((L, t))
    Ls = np.array([m[0] for m in maps])
    ts = np.array([m[1] for m in maps])
    Lj, tj = Ls[J], ts[J]  # (n, 4, 3, 3), (n, 4, 3)
    V2 = np.einsum("nk,nkij,nj->ni", W, Lj, V) + np.einsum("nk,nki->ni", W, tj)
    Ninv = np.linalg.inv(Ls).transpose(0, 2, 1)[J]
    N2 = np.einsum("nk,nkij,nj->ni", W, Ninv, N)
    N2 /= np.linalg.norm(N2, axis=1, keepdims=True)
    pa.put(V2)
    na.put(N2)
    for tg in prim.get("targets", []):  # sparse POSITION deltas (the grip morphs); normal deltas are left as they are
        a = g["accessors"][tg["POSITION"]]
        sp = a["sparse"]
        ib, vb = g["bufferViews"][sp["indices"]["bufferView"]], g["bufferViews"][sp["values"]["bufferView"]]
        idx = np.frombuffer(bin_, CTYPE[sp["indices"]["componentType"]], sp["count"], ib.get("byteOffset", 0) + sp["indices"].get("byteOffset", 0)).astype(int)
        vo = vb.get("byteOffset", 0) + sp["values"].get("byteOffset", 0)
        D = np.frombuffer(bin_, np.float32, sp["count"] * 3, vo).reshape(-1, 3).astype(np.float64)
        D2 = np.einsum("nk,nkij,nj->ni", W[idx], Lj[idx], D).astype(np.float32)
        bin_[vo:vo + D2.nbytes] = D2.tobytes()
        a["min"] = [float(x) for x in np.minimum(D2.min(0), 0)]
        a["max"] = [float(x) for x in np.maximum(D2.max(0), 0)]

    # Joints: translations below each shoulder ball scaled; the clips' translation keys on them too.
    for side in ("Left", "Right"):
        for d in descendants(byname[side + "Arm"])[1:]:
            nodes[d]["translation"] = [x * ARM_SCALE for x in nodes[d].get("translation", [0, 0, 0])]
    done = set()
    for an in g.get("animations", []):
        for ch in an["channels"]:
            nd = ch["target"]["node"]
            if ch["target"]["path"] != "translation" or nd not in arm_root or nd in (byname["LeftArm"], byname["RightArm"]):
                continue
            o = an["samplers"][ch["sampler"]]["output"]
            if o not in done:
                acc = Acc(g, bin_, o)
                acc.put(acc.get() * ARM_SCALE)
                done.add(o)
    G2, _ = globals_(g)
    # Keep each joint's bind correction (G_old·IBM_old, the identity here): IBM_new = G_new⁻¹ · G_old · IBM_old.
    IBM2 = np.array([np.linalg.inv(Mi @ G2[j]) @ (Mi @ G[j]) @ IBM[k] for k, j in enumerate(joints)])
    ibm_acc.put(IBM2.transpose(0, 2, 1).reshape(-1, 16))

    # ---- self-check ----
    skinM = np.array([(Mi @ G2[j]) @ IBM2[k] for k, j in enumerate(joints)])
    rest = np.einsum("nk,nkij,nj->ni", W, skinM[J][:, :, :3, :3], V2) + np.einsum("nk,nki->ni", W, skinM[J][:, :, :3, 3])
    err = np.abs(rest - V2).max()
    assert err < 1e-5, f"rest pose does not skin to the new shape: {err} m"
    for side in ("Left", "Right"):
        for b, child in (("ForeArm", "Hand"), ("Arm", "ForeArm")):
            r = np.linalg.norm((Mi @ G2[byname[side + child]])[:3, 3] - (Mi @ G2[byname[side + b]])[:3, 3]) / \
                np.linalg.norm(pos(byname[side + child]) - pos(byname[side + b]))
            assert abs(r - ARM_SCALE) < 1e-6, (side, b, r)
    hj = joints.index(byname["Head"])
    only_head = (W * (J == hj)).sum(1) > 0.999
    assert np.abs(V2[only_head] - V[only_head]).max() < 1e-7, "head moved"
    for k, v in untouched.items():
        assert bytes(Acc(g, bin_, prim["attributes"][k]).get().tobytes()) == v, k
    write_glb(dst, g, bin_)

    def girth(VV, bone, y):  # width (x) and depth (z) of the bone's own vertices near height y
        sel = VV[(dom == joints.index(byname[bone])) & (np.abs(V[:, 1] - y) < 0.02)]
        return np.ptp(sel[:, 0]), np.ptp(sel[:, 2])
    print(f"RESHAPED {dst}: {len(V)} vertices, rest-skin error {err * 1000:.4f} mm, head vertices unchanged: {only_head.sum()}")
    for bone, y in (("LeftShoulder", 1.40), ("Spine1", 1.30), ("Spine", 1.15), ("LeftUpLeg", 0.80), ("LeftLeg", 0.35)):
        a, b = girth(V, bone, y), girth(V2, bone, y)
        print(f"  {bone} at {y} m: width {a[0] * 100:.1f} -> {b[0] * 100:.1f} cm, depth {a[1] * 100:.1f} -> {b[1] * 100:.1f} cm")
    for side in ("Left", "Right"):
        a, h = pos(byname[side + "Arm"]), pos(byname[side + "Hand"])
        print(f"  {side} shoulder-wrist {np.linalg.norm(h - a) * 100:.1f} -> "
              f"{np.linalg.norm((Mi @ G2[byname[side + 'Hand']])[:3, 3] - a) * 100:.1f} cm")


if __name__ == "__main__":
    main(*sys.argv[1:3])
