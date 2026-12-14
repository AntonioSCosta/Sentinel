"""UAL retarget and baking from this project's character_integration/tools/lusitanian_heavy/convert_rig.py.
Adapted to Blender 4.3 actions. All three LODs have the same T pose.
"""

import bpy, json, math, struct
import numpy as np
from mathutils import Matrix, Vector
from types import SimpleNamespace

P = "mixamorig:"
UAL = {
    "pelvis": "Hips",
    "spine_01": "Spine",
    "spine_02": "Spine1",
    "spine_03": "Spine2",
    "neck_01": "Neck",
    "Head": "Head",
    **{
        f"{u}_{s[0].lower()}": f"{s}{b}"
        for s in ("Left", "Right")
        for u, b in (
            ("clavicle", "Shoulder"),
            ("upperarm", "Arm"),
            ("lowerarm", "ForeArm"),
            ("hand", "Hand"),
            ("thigh", "UpLeg"),
            ("calf", "Leg"),
            ("foot", "Foot"),
            ("ball", "ToeBase"),
        )
    },
}
FPS = 30


def animate(arm, sc):
    a = SimpleNamespace(
        ual_file="assets/chars/anim_ual1.glb",
        ual=["Idle_Loop=RC_Idle", "Walk_Loop=RC_Walk", "Jog_Fwd_Loop=RC_Jog"],
    )
    sc.render.fps = 30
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
                Mfull = (
                    (fr_full[f][b.parent.name] @ rest[b.parent.name].inverted() @ rest[bn] @ basis)
                    if b.parent
                    else rest[bn] @ basis
                )
                fr_full[f][bn] = Mfull
                l, q, _ = basis.decompose()
                if prev is not None and prev.dot(q) < 0:
                    q.negate()
                prev = q
                loc.append(l)
                rot.append(q)
            pb.rotation_mode = "QUATERNION"
            # Blend abrupt direction changes around the UAL jog loop in local joint space.
            if name == "RC_Jog" and bn.endswith(("Leg", "Foot", "ToeBase")):
                samples = rot[:-1]
                smooth = [
                    q.slerp(samples[j - 1].slerp(samples[(j + 1) % len(samples)], 0.5), 0.44)
                    for j, q in enumerate(samples)
                ]
                rot = smooth + [smooth[0].copy()]
                for j in range(1, len(rot)):
                    if rot[j - 1].dot(rot[j]) < 0:
                        rot[j].negate()
            for path, vals, k in (("location", loc, 3), ("rotation_quaternion", rot, 4)):
                if path == "location" and b.parent is not None:
                    continue  # only the hips translate, as in the approved clips
                for i in range(k):
                    fc = act.fcurves.new(f'pose.bones["{bn}"].{path}', index=i, action_group=bn)
                    fc.keyframe_points.add(n)
                    fc.keyframe_points.foreach_set("co", [c for f in range(n) for c in (f, vals[f][i])])
                    fc.update()
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, act)
        arm.animation_data.action = None
        return n

    report = {}

    def gltf(path):
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        g = json.loads(b[20 : 20 + n])
        off = 20 + n
        bin_ = b[off + 8 : off + 8 + struct.unpack("<I", b[off : off + 4])[0]]

        def acc(i):
            ac = g["accessors"][i]
            bv = g["bufferViews"][ac["bufferView"]]
            k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[ac["type"]]
            start = bv.get("byteOffset", 0) + ac.get("byteOffset", 0)
            return np.frombuffer(bin_, np.float32, ac["count"] * k, start).reshape(ac["count"], k)

        return g, acc

    def q2m(q):
        x, y, z, w = q
        return np.array(
            [
                [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
            ]
        )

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
            return {
                i: [
                    np.array(n.get("translation", [0, 0, 0]), float),
                    np.array(n.get("rotation", [0, 0, 0, 1]), float),
                    np.array(n.get("scale", [1, 1, 1]), float),
                ]
                for i, n in enumerate(nodes)
            }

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
                chans.append(
                    (
                        ch["target"]["node"],
                        ch["target"]["path"],
                        acc(sm["input"])[:, 0],
                        acc(sm["output"]),
                        sm.get("interpolation", "LINEAR"),
                    )
                )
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
                        v = (
                            slerp(vs[k].astype(float), vs[k + 1].astype(float), u)
                            if path == "rotation"
                            else vs[k] + u * (vs[k + 1] - vs[k])
                        )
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

    # Author an upright, breathing review stance. The UAL idle remains a separate clip.
    poses = []
    for f in range(91):
        wave = math.sin(2 * math.pi * f / 90)
        pose = {}
        for name in order:
            b = arm.data.bones[name]
            short = name[len(P) :]
            turn = Matrix.Identity(3)
            for side, sgn in [("Left", 1), ("Right", -1)]:
                if short.startswith(side):
                    part = short[len(side) :]
                    pitch, roll, twist = {
                        "Arm": (0.045, 1.30, 0),
                        "ForeArm": (-0.37, 1.58, 0),
                        "Hand": (-0.26, 1.63, -0.21),
                        "UpLeg": (0, -0.074, 0.12),
                        "Leg": (0, -0.073, 0.1),
                        "Foot": (0, 0, 0.115),
                        "ToeBase": (0, 0, 0.115),
                    }.get(part, (0, 0, 0))
                    turn = (
                        Matrix.Rotation(pitch, 3, "X")
                        @ Matrix.Rotation(roll * sgn, 3, "Y")
                        @ Matrix.Rotation(twist * sgn, 3, "X")
                    )
                    if part in ("UpLeg", "Leg", "Foot", "ToeBase"):
                        turn = Matrix.Rotation(0.115 * sgn, 3, "Z") @ Matrix.Rotation(roll * sgn, 3, "Y")
            if short == "Spine2":
                turn = Matrix.Rotation(0.011 * wave, 3, "X")
            if short == "Head":
                turn = Matrix.Rotation(0.016 * wave, 3, "Z") @ Matrix.Rotation(-0.023, 3, "X")
            M = (turn @ rest[name].to_3x3()).to_4x4()
            if b.parent:
                par = b.parent.name
                M.translation = (pose[par] @ rest[par].inverted() @ rest[name]).translation
            else:
                M.translation = rest[name].translation
            pose[name] = M
        poses.append(pose)
    fr_full = [{} for pose in poses]
    report["RC_Stand"] = bake("RC_Stand", poses)
    print(
        "REPORT",
        json.dumps(
            {
                "bones": len(arm.data.bones),
                "clips": report,
                "hips_rest_height_m": round(rest[P + "Hips"].translation.z, 4),
            }
        ),
    )
