"""Meshy auto-rig -> Sentinel humanoid convention, plus every clip baked onto it (headless bpy).

Convention (ROMAN-LIGHT-V1.1-ENCERRAMENTO.md, section 2): 28 bones named mixamorig:* (Meshy's 24 plus the leaves
HandMiddle4 and Toe_End), T-pose rest, metres, single armature at identity. Bone axes keep Meshy's own rolls: the
A->T change is done by posing the arms and applying the pose as rest, so every Meshy clip transfers exactly
(armature-space matrices copied, K = I). Quaternius UAL clips (CC0, T-pose rest) are retargeted in world space:
R_tgt(t) = Delta_src(t) * R_tgt_rest, Delta_src(t) = R_src(t) * R_src_rest^-1; hips translation scaled by hip height.

usage: python convert_rig.py <rigged.glb> <out.glb> --meshy NAME=clip.glb ... --ual SRC_CLIP=NAME ... --ual-file f.glb
"""
import argparse
import json
import math
import struct

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

MAP = {
    "Hips": "Hips", "Spine02": "Spine", "Spine01": "Spine1", "Spine": "Spine2", "neck": "Neck", "Head": "Head",
    "head_end": "HeadTop_End", "headfront": "HeadFront",
    **{f"{s}{b}": f"{s}{b}" for s in ("Left", "Right")
       for b in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")},
}
P = "mixamorig:"
UAL = {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Spine1", "spine_03": "Spine2", "neck_01": "Neck",
       "Head": "Head",
       **{f"{u}_{s[0].lower()}": f"{s}{b}" for s in ("Left", "Right") for u, b in
          (("clavicle", "Shoulder"), ("upperarm", "Arm"), ("lowerarm", "ForeArm"), ("hand", "Hand"),
           ("thigh", "UpLeg"), ("calf", "Leg"), ("foot", "Foot"), ("ball", "ToeBase"))}}
FPS = 30

ap = argparse.ArgumentParser()
ap.add_argument("rig")
ap.add_argument("out")
ap.add_argument("--meshy", nargs="*", default=[])
ap.add_argument("--ual", nargs="*", default=[])
ap.add_argument("--ual-file")
a = ap.parse_args()

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = FPS


def objs_before():
    return set(bpy.data.objects)


def select_only(objs, active):
    for o in bpy.context.view_layer.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = active


# ---------- A. target rig ----------
bpy.ops.import_scene.gltf(filepath=a.rig)
arm = next(o for o in sc.objects if o.type == "ARMATURE")
mesh = next(o for o in sc.objects if o.type == "MESH")
for act in list(bpy.data.actions):
    bpy.data.actions.remove(act)
arm.animation_data_clear()
select_only([arm, mesh], arm)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for b in arm.data.bones:
    b.name = P + MAP[b.name]
for vg in mesh.vertex_groups:
    if not vg.name.startswith(P):
        vg.name = P + MAP[vg.name]

# T-pose: swing each arm segment to the horizontal, root to tip, keeping its twist.
bpy.ops.object.mode_set(mode="POSE")
for side, sg in (("Left", 1), ("Right", -1)):
    for b in ("Arm", "ForeArm", "Hand"):
        pb = arm.pose.bones[P + side + b]
        bpy.context.view_layer.update()
        d = (pb.tail - pb.head).normalized()
        want = Vector((sg, 0, 0))
        sw = d.rotation_difference(want).to_matrix().to_4x4()
        M = pb.matrix.copy()
        head = M.translation.copy()
        M = Matrix.Translation(head) @ sw @ Matrix.Translation(-head) @ M
        pb.matrix = M
bpy.context.view_layer.update()
bpy.ops.object.mode_set(mode="OBJECT")
select_only([mesh], mesh)
mod = next(m for m in mesh.modifiers if m.type == "ARMATURE")
bpy.ops.object.modifier_apply(modifier=mod.name)
select_only([arm], arm)
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
m = mesh.modifiers.new("Armature", "ARMATURE")
m.object = arm

# leaves at the fingertip and the toe tip (farthest weighted vertex along the bone), as in the V1.1 rig
mw = mesh.matrix_world
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
for side in ("Left", "Right"):
    for parent, leaf in (("Hand", "HandMiddle4"), ("ToeBase", "Toe_End")):
        pe = eb[P + side + parent]
        gi = mesh.vertex_groups[P + side + parent].index
        d = (pe.tail - pe.head).normalized()
        pts = [mw @ v.co for v in mesh.data.vertices if any(g.group == gi and g.weight > 0.3 for g in v.groups)]
        far = max((p - pe.head).dot(d) for p in pts)
        tip = pe.head + d * far
        pe.tail = tip
        le = eb.new(P + side + leaf)
        le.head = tip
        le.tail = tip + d * 0.03
        le.roll = pe.roll
        le.parent = pe
        le.use_connect = False
eb[P + "HeadTop_End"].tail = eb[P + "HeadTop_End"].head + Vector((0, 0, 0.03))
bpy.ops.object.mode_set(mode="OBJECT")
assert len(arm.data.bones) == 28, len(arm.data.bones)

order = []  # parents before children
def walk(b):
    order.append(b.name)
    for c in b.children:
        walk(c)
for b in arm.data.bones:
    if b.parent is None:
        walk(b)
rest = {n: arm.data.bones[n].matrix_local.copy() for n in order}


def bake(name, frames):
    """frames: list of {bone: armature-space Matrix}; bones missing follow their parent's rest offset."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    n = len(frames)
    for bn in order:
        b = arm.data.bones[bn]
        pb = arm.pose.bones[bn]
        loc, rot = [], []
        prev = None
        for f, fr in enumerate(frames):
            M = fr.get(bn)
            if M is None:
                basis = Matrix.Identity(4)
            else:
                if b.parent:
                    Mp = fr_full[f][b.parent.name]
                    basis = (rest[b.parent.name].inverted() @ rest[bn]).inverted() @ Mp.inverted() @ M
                else:
                    basis = rest[bn].inverted() @ M
            Mfull = (fr_full[f][b.parent.name] @ rest[b.parent.name].inverted() @ rest[bn] @ basis) if b.parent \
                else rest[bn] @ basis
            fr_full[f][bn] = Mfull
            l, q, _ = basis.decompose()
            if prev is not None and prev.dot(q) < 0:
                q.negate()
            prev = q
            loc.append(l)
            rot.append(q)
        pb.rotation_mode = "QUATERNION"
        for path, vals, k in (("location", loc, 3), ("rotation_quaternion", rot, 4)):
            if path == "location" and b.parent is not None:
                continue  # only the hips translate, as in the approved clips
            for i in range(k):
                fc = act.fcurve_ensure_for_datablock(arm, f'pose.bones["{bn}"].{path}', index=i, group_name=bn)
                fc.keyframe_points.add(n)
                fc.keyframe_points.foreach_set("co", [c for f in range(n) for c in (f, vals[f][i])])
                fc.update()
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, act)
    arm.animation_data.action = None
    return n


def norm(M):
    l, q, _ = M.decompose()
    return Matrix.Translation(l) @ q.to_matrix().to_4x4()


report = {}
# ---------- B. Meshy clips: exact transfer ----------
for spec in a.meshy:
    name, path = spec.split("=", 1)
    before = objs_before()
    bpy.ops.import_scene.gltf(filepath=path)
    new = set(bpy.data.objects) - before
    src = next(o for o in new if o.type == "ARMATURE")
    act = src.animation_data.action
    f0, f1 = (int(round(x)) for x in act.frame_range)
    frames = []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        W = src.matrix_world
        frames.append({P + MAP[pb.name]: norm(W @ pb.matrix) for pb in src.pose.bones})
    fr_full = [dict() for _ in frames]
    report[name] = bake(name, frames)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.actions.remove(act)
    sc.frame_set(0)


# ---------- C. Quaternius UAL clips (CC0): world-space retarget from the glTF itself ----------
def gltf(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + n])
    off = 20 + n
    bin_ = b[off + 8: off + 8 + struct.unpack("<I", b[off:off + 4])[0]]
    def acc(i):
        ac = g["accessors"][i]
        bv = g["bufferViews"][ac["bufferView"]]
        k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[ac["type"]]
        start = bv.get("byteOffset", 0) + ac.get("byteOffset", 0)
        return np.frombuffer(bin_, np.float32, ac["count"] * k, start).reshape(ac["count"], k)
    return g, acc


def q2m(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def slerp(q0, q1, t):
    d = float(np.dot(q0, q1))
    if d < 0:
        q1, d = -q1, -d
    if d > 0.9995:
        r = q0 + t * (q1 - q0)
        return r / np.linalg.norm(r)
    th = math.acos(d)
    return (math.sin((1 - t) * th) * q0 + math.sin(t * th) * q1) / math.sin(th)


if a.ual:
    g, acc = gltf(a.ual_file)
    nodes = g["nodes"]
    par = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    idx = {n.get("name"): i for i, n in enumerate(nodes)}
    C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # glTF Y-up -> Blender Z-up
    anims = {an["name"]: an for an in g["animations"]}

    def world(trs):
        cache = {}
        def w(i):
            if i in cache:
                return cache[i]
            t, r, s = trs[i]
            L = np.eye(4)
            L[:3, :3] = q2m(r) @ np.diag(s)
            L[:3, 3] = t
            cache[i] = (w(par[i]) @ L) if i in par else L
            return cache[i]
        return w

    def base_trs():
        return {i: [np.array(n.get("translation", [0, 0, 0]), float), np.array(n.get("rotation", [0, 0, 0, 1]), float),
                    np.array(n.get("scale", [1, 1, 1]), float)] for i, n in enumerate(nodes)}

    w_rest = world(base_trs())
    hip_src = w_rest(idx["pelvis"])[1, 3]  # glTF Y is up
    hip_tgt = rest[P + "Hips"].translation.z
    ratio = hip_tgt / hip_src
    for spec in a.ual:
        src_name, name = spec.split("=", 1)
        an = anims[src_name]
        chans = []
        for ch in an["channels"]:
            sm = an["samplers"][ch["sampler"]]
            chans.append((ch["target"]["node"], ch["target"]["path"], acc(sm["input"])[:, 0], acc(sm["output"]),
                          sm.get("interpolation", "LINEAR")))
        t_end = max(c[2][-1] for c in chans)
        frames = []
        for f in range(int(round(t_end * FPS)) + 1):
            t = f / FPS
            trs = base_trs()
            for node, path, ts, vs, interp in chans:
                k = int(np.searchsorted(ts, t, side="right")) - 1
                if k < 0:
                    v = vs[0]
                elif k >= len(ts) - 1 or interp == "STEP":
                    v = vs[min(k, len(ts) - 1)]
                else:
                    u = (t - ts[k]) / (ts[k + 1] - ts[k])
                    v = slerp(vs[k].astype(float), vs[k + 1].astype(float), u) if path == "rotation" \
                        else vs[k] + u * (vs[k + 1] - vs[k])
                trs[node][{"translation": 0, "rotation": 1, "scale": 2}[path]] = np.array(v, float)
            w_t = world(trs)
            fr = {}
            for un, tn in UAL.items():
                i = idx[un]
                R0 = w_rest(i)[:3, :3]
                R0 = R0 / np.linalg.norm(R0, axis=0)
                Rt = w_t(i)[:3, :3]
                Rt = Rt / np.linalg.norm(Rt, axis=0)
                D = C @ (Rt @ R0.T) @ C.T
                Rtgt = Matrix(D.tolist()) @ rest[P + tn].to_3x3()
                if tn == "Hips":
                    dp = C @ (w_t(i)[:3, 3] - w_rest(i)[:3, 3]) * ratio
                    pos = rest[P + tn].translation + Vector(dp.tolist())
                else:
                    pos = Vector((0, 0, 0))  # recomputed from the parent in bake()
                M = Rtgt.to_4x4()
                M.translation = pos
                fr[P + tn] = M
            frames.append(fr)
        # non-root bones: translation comes from the hierarchy, so rebuild with the parent's pose
        fr_full = [dict() for _ in frames]
        # bake() derives basis from the parent full matrix; give each child its rest offset from the parent
        fixed = []
        for fr in frames:
            out = {}
            for bn in order:
                b = arm.data.bones[bn]
                if bn not in fr:
                    continue
                M = fr[bn].copy()
                if b.parent is not None:
                    pm = out.get(b.parent.name)
                    if pm is None:
                        pm = rest[b.parent.name]
                    off = rest[b.parent.name].inverted() @ rest[bn]
                    M.translation = (pm @ off).translation
                out[bn] = M
            fixed.append(out)
        report[name] = bake(name, fixed)

print("REPORT", json.dumps({"bones": len(arm.data.bones), "clips": report,
                            "hips_rest_height_m": round(rest[P + "Hips"].translation.z, 4)}))
select_only([arm, mesh], arm)
sc.render.fps, sc.render.fps_base = FPS, 1.0  # the glTF importer resets the scene to 24 fps; keys are 30 fps
bpy.ops.export_scene.gltf(filepath=a.out, export_format="GLB", use_selection=True, export_animation_mode="NLA_TRACKS",
                          export_apply=False, export_force_sampling=True, export_frame_step=1)
print("WROTE", a.out)
