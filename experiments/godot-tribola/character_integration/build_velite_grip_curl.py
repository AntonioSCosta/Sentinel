"""Procedural Grip_Left / Grip_Right shape keys for the Roman Light velite (Blender, background).

The donor transfer used for the Lusitanian crumples this hand (different finger topology), so the fist is
built geometrically: fingers beyond the knuckle line wrap around a handle cylinder under the palm (bend
deformer, thickness preserved), and the thumb swings forward under the fingers. Prints the handle line in
glTF model space (Y-up) for the attachment profile.
usage: blender -b --factory-startup -P build_velite_grip_curl.py -- <in.glb> <out.glb>"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
R = 0.028          # wrap radius to the finger centre line; handle radius ~= R - finger half thickness
CAP = math.radians(245)
THUMB = math.radians(18)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
arm = [o for o in sc.objects if o.type == "ARMATURE"][0]
m = [o for o in sc.objects if o.type == "MESH"][0]
me = m.data
assert not me.shape_keys, "input already has shape keys"
mw = m.matrix_world
inv = mw.inverted()
m.shape_key_add(name="Basis", from_mix=False)


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


for side, sg in (("Left", 1), ("Right", -1)):
    gi = m.vertex_groups["mixamorig:" + side + "Hand"].index
    w = [next((g.weight for g in v.groups if g.group == gi), 0.0) for v in me.vertices]
    pts = [(i, mw @ v.co) for i, v in enumerate(me.vertices) if w[i] > 0.02]
    wrist = (arm.matrix_world @ arm.data.bones["mixamorig:" + side + "Hand"].head_local)
    s_of = lambda p: (p.x - wrist.x) * sg
    # knuckle line: where the hanging thumb/palm block ends and the thin finger slab begins
    tip = max(s_of(p) for _, p in pts)
    fingers = [p for _, p in pts if s_of(p) > tip * 0.62]
    zf = sum(p.z for p in fingers) / len(fingers)
    yf = sum(p.y for p in fingers) / len(fingers)
    thick = max(p.z for p in fingers) - min(p.z for p in fingers)
    sk = tip * 0.53
    zc = zf - R
    key = m.shape_key_add(name="Grip_" + side, from_mix=False)
    moved = 0
    ring = []
    for i, p in pts:
        s = s_of(p) - sk
        q = p.copy()
        if s > -0.012:
            h = p.z - zf
            th = min(max(s, 0.0) / R, CAP)
            extra = max(0.0, s - CAP * R)
            r = R + h
            x = r * math.sin(th) - extra * math.cos(th)
            z = r * math.cos(th) + extra * math.sin(th)
            bent = Vector((wrist.x + sg * (sk + x), p.y, zc + z))
            q = p.lerp(bent, smooth(-0.012, 0.004, s))
            if math.radians(70) < th < math.radians(200) and abs(h) < thick * 0.25:
                ring.append(((q.x - wrist.x) * sg, q.z))
        elif p.z < zf - thick * 0.55 and p.y < yf - 0.02:   # thumb hangs below the palm on the front side
            base = Vector((wrist.x + sg * 0.03, p.y, zf))
            rot = Matrix.Rotation(-sg * THUMB, 3, "Y")
            q = base + rot @ (p - base)
            q = p.lerp(q, smooth(0.0, 0.03, zf - p.z))
        q = p.lerp(q, min(1.0, w[i] * 1.5))
        if (q - p).length > 1e-6:
            key.data[i].co = inv @ q
            moved += 1
    # handle axis = the bend axis: the palm rests on it and the fingers wrap around it
    dd = [math.hypot(x - sk, z - zc) for x, z in ring]
    center = Vector((wrist.x + sg * sk, yf, zc))
    print("CURL", side, "finger centre lines at", round(sum(dd) / len(dd), 4), "m from the handle axis")
    print("CURL", side, "moved", moved, "knuckle_s", round(sk, 4), "finger_z", round(zf, 4), "thickness", round(thick, 4))
    print("CURL", side, "handle_center_gltf", [round(center.x, 4), round(center.z, 4), round(-center.y, 4)],
          "axis_gltf", [0.0, 0.0, -1.0], "radius", round(R - thick / 2, 4))
for kb in me.shape_keys.key_blocks:
    kb.value = 0.0
for o in bpy.context.view_layer.objects:
    o.select_set(o in (arm, m))
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=True, export_morph=True,
                          export_animation_mode="ACTIONS", export_apply=False)
print("CURL wrote", dst)
