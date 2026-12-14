"""Viriato V1 skin-weight fixes (headless bpy): hair, goatskin, tunic skirt, rigid belt kit; 4 influences, normalised.

  hair (dark texels in the hair region, and the leather tie): Head above the nape, ramping through Neck to Spine2
    where the long hair lies on the back, so turning the head does not swing the hair off the shoulders;
  goatskin (left shoulder): Spine2 -> LeftShoulder -> LeftArm by distance along the arm, then smoothed over the
    skin's own edges, so raising the arm stretches it evenly instead of tearing at one bone border;
  tunic skirt: Hips with up to 50 % of the nearer UpLeg at the hem (left/right blended across the centre line),
    which removes the membrane between the legs in wide stances;
  dagger and sheath, pouch: rigid on the hips with a quarter of the nearer thigh.
usage: python fix_weights.py -- <in.glb> <out.glb> [--report out.json]
Blender axes: character faces -Y, left at +X, metres, rest pose."""
import json
import os
import sys

import bpy  # noqa: I001  (bpy first: it provides bmesh and mathutils)
import bmesh
import numpy as np

P = "mixamorig:"


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def texel_colours(ob):
    """Base-colour of each vertex, sampled at its UV."""
    me = ob.data
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image
               and "normal" not in n.image.name and "metallic" not in n.image.name)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    uv = np.zeros((len(me.vertices), 2))
    for lp in me.loops:
        uv[lp.vertex_index] = me.uv_layers.active.data[lp.index].uv
    return px[np.clip((uv[:, 1] * h).astype(int), 0, h - 1), np.clip((uv[:, 0] * w).astype(int), 0, w - 1), :3], uv


def components(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    cid = np.full(len(bm.verts), -1)
    n = 0
    for v in bm.verts:
        if cid[v.index] >= 0:
            continue
        st = [v]
        cid[v.index] = n
        while st:
            x = st.pop()
            for e in x.link_edges:
                o = e.other_vert(x)
                if cid[o.index] < 0:
                    cid[o.index] = n
                    st.append(o)
        n += 1
    nbrs = [[e.other_vert(v).index for e in v.link_edges] for v in bm.verts]
    bm.free()
    return cid, nbrs


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, out = argv[0], argv[1]
    rep_path = argv[argv.index("--report") + 1] if "--report" in argv else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
    bpy.context.scene.render.fps, bpy.context.scene.render.fps_base = 30, 1.0  # clips are 30 fps: no resampling
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    arm = ob.parent
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    me = ob.data
    nv = len(me.vertices)
    co = np.array([ob.matrix_world @ v.co for v in me.vertices])
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    groups = [g.name for g in ob.vertex_groups]
    gi = {g: i for i, g in enumerate(groups)}
    W = np.zeros((nv, len(groups)), np.float32)
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    col, uv = texel_colours(ob)
    mx, mn = col.max(1), col.min(1)
    val, sat = mx, (mx - mn) / (mx + 1e-6)
    cid, nbrs = components(ob)
    rep = {"vertices": nv}

    def setw(mask, weights):
        W[mask] = 0
        for name, w in weights.items():
            W[mask, gi[P + name]] = w if np.isscalar(w) else w[mask] if len(w) == nv else w

    # hair (and the tie laid on it): Head -> Neck -> Spine2 down the back
    hair = ((val < 0.2) & (sat < 0.55) & (((z > 1.62) & (y > -0.05)) | ((y > 0.0) & (z > 1.28) & (np.abs(x) < 0.14))
                                         | ((np.abs(x) > 0.065) & (z > 1.45) & (y > -0.03))))
    tie = (z > 1.47) & (z < 1.53) & (y > 0.06) & (np.abs(x) < 0.07) & (val < 0.3)
    hair |= tie
    h_head = smoothstep(1.47, 1.56, z)
    h_sp = smoothstep(1.43, 1.35, z)
    h_neck = np.clip(1 - h_head - h_sp, 0, 1)
    setw(hair, {"Head": h_head, "Neck": h_neck, "Spine2": h_sp})
    rep["hair_vertices"] = int(hair.sum())

    # goatskin: Spine2 -> LeftShoulder -> LeftArm along +X, smoothed inside the skin
    goat = (x > 0.04) & (x < 0.34) & (z > 1.04) & (z < 1.52) & (val > 0.33) & (col[:, 0] - col[:, 1] < 0.085) & \
        (col[:, 0] - col[:, 2] > 0.06) & (sat < 0.45) & ~hair
    a_sh = smoothstep(0.05, 0.14, x)
    a_arm = smoothstep(0.16, 0.30, x)
    setw(goat, {"Spine2": 1 - a_sh, "LeftShoulder": a_sh * (1 - a_arm), "LeftArm": a_arm})
    gidx = np.flatnonzero(goat)
    for _ in range(6):
        Wn = W.copy()
        for i in gidx:
            nb = [j for j in nbrs[i] if goat[j]]
            if nb:
                Wn[i] = 0.5 * W[i] + 0.5 * W[nb].mean(0)
        W = Wn
    rep["goat_vertices"] = int(goat.sum())

    # tunic skirt: Hips + up to half of the nearer UpLeg at the hem, left/right blended across the centre
    skirt = (z > 0.56) & (z < 0.92) & (val > 0.15) & (val < 0.55) & (np.abs(x) < 0.24) & ~goat
    skin = (col[:, 0] - col[:, 1] > 0.085) & (val > 0.42)
    skirt &= ~skin
    a = smoothstep(0.92, 0.62, z) * 0.5
    left = smoothstep(-0.035, 0.035, x)
    setw(skirt, {"Hips": 1 - a, "LeftUpLeg": a * left, "RightUpLeg": a * (1 - left)})
    rep["skirt_vertices"] = int(skirt.sum())

    # rigid kit: whole components inside the dagger and pouch boxes
    def comps_in(lo, hi):
        m = np.zeros(nv, bool)
        for c in np.unique(cid[np.all((co >= lo) & (co <= hi), 1)]):
            sel = cid == c
            if np.all((co[sel] >= np.array(lo) - 0.01) & (co[sel] <= np.array(hi) + 0.01)):
                m |= sel
        return m

    dagger = comps_in((0.085, -0.2, 0.75), (0.19, -0.02, 1.1))
    setw(dagger, {"Hips": 0.75, "LeftUpLeg": 0.25})
    pouch = comps_in((-0.22, -0.2, 0.8), (-0.07, 0.0, 1.06))
    setw(pouch, {"Hips": 0.8, "RightUpLeg": 0.2})
    rep["dagger_vertices"], rep["pouch_vertices"] = int(dagger.sum()), int(pouch.sum())

    # four influences, normalised
    order = np.argsort(-W, 1)
    keep = np.zeros_like(W, bool)
    np.put_along_axis(keep, order[:, :4], True, 1)
    W = np.where(keep & (W > 0.01), W, 0)
    s = W.sum(1, keepdims=True)
    rep["unweighted_vertices"] = int((s[:, 0] == 0).sum())
    W = W / np.maximum(s, 1e-8)
    for g in ob.vertex_groups:
        g.remove(list(range(nv)))
    for j, g in enumerate(ob.vertex_groups):
        nz = np.flatnonzero(W[:, j])
        for i in nz:
            g.add([int(i)], float(W[i, j]), "REPLACE")

    if arm.animation_data is None:
        arm.animation_data_create()
    have = {s_.action.name for t in arm.animation_data.nla_tracks for s_ in t.strips if s_.action}
    for act in bpy.data.actions:
        if act.name not in have:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, int(act.frame_range[0]), act)
    arm.animation_data.action = None
    arm.data.pose_position = "POSE"
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, arm))
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", use_selection=True,
                              export_animation_mode="NLA_TRACKS", export_apply=False, export_force_sampling=True,
                              export_frame_step=1)
    print("REPORT", json.dumps(rep))
    if rep_path:
        with open(rep_path, "w") as f:
            json.dump(rep, f, indent=2)


main()
