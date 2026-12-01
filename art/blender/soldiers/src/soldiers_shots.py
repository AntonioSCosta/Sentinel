"""Renders the two soldiers of Etapa 0 in the isolated Blender environment (Cycles, CPU).

  python art/blender/soldiers/src/soldiers_shots.py <body.glb> <anim1> <anim2> <kit lus> <kit leg> <textures dir> <out dir>

Same camera, same light, same distance for every pair of shots; only the angle and the pose change, as the brief asks.
The pose comes from the game's own clips: the clips are sampled here and the body is skinned with linear blend
skinning in numpy (the same maths the runtime's mixer does), and each kit piece rides the bone it is mounted on.
`SHOT_RES`, `SHOT_SAMPLES` and `SHOT_ONLY` tune a run (SHOT_ONLY=front,profile renders two views per soldier).
"""

import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy                                                            # noqa: E402
from gltfmath import Gltf                                             # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
BODY, A1, A2, KIT_L, KIT_R, TEXDIR, OUT = argv[:7]
os.makedirs(OUT, exist_ok=True)
RES = int(os.environ.get("SHOT_RES", "900"))
SAMPLES = int(os.environ.get("SHOT_SAMPLES", "24"))
ONLY = [v for v in os.environ.get("SHOT_ONLY", "").split(",") if v]

C = np.array([[1.0, 0, 0, 0], [0, 0, -1, 0], [0, 1, 0, 0], [0, 0, 0, 1]])   # glTF → Blender: (x, y, z) → (x, -z, y)

body = Gltf(BODY)
JOINTS = body.j["skins"][0]["joints"]
NAMES = [body.nodes[i].get("name") for i in JOINTS]
JOINT_OF = {n: k for k, n in enumerate(NAMES)}
NODE_OF = {n: body.node_index(n) for n in NAMES}
BIND = {n: body.world(NODE_OF[n]) for n in NAMES}
IBM = body.acc(body.j["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
POSE_OF_JOINT = {k: np.linalg.inv(IBM[k]) for k in range(len(JOINTS))}        # bind world matrix per joint index
a1, a2 = Gltf(A1), Gltf(A2)


def clip_pose(name, t):
    for src in (a1, a2):
        ci = src.clip(name)
        if ci < 0:
            continue
        over = src.sample(ci, t)
        return {n: src.world(src.node_index(n), over) for n in NAMES}
    return {n: BIND[n] for n in NAMES}


def skin(matrices):
    """Skin matrices per joint index: pose world × inverse bind."""
    return [(matrices[n] @ POSE_OF_JOINT[JOINT_OF[n]]) for n in NAMES]


# --- the body as three posed meshes -----------------------------------------
PRIMS = []
for m in body.j["meshes"]:
    for pr in m["primitives"]:
        a = pr["attributes"]
        PRIMS.append({
            "name": m.get("name"),
            "pos": body.acc(a["POSITION"]).astype(np.float64),
            "uv": body.acc(a["TEXCOORD_0"]).astype(np.float64),
            "j": body.acc(a["JOINTS_0"]).astype(np.int64),
            "w": body.acc(a["WEIGHTS_0"]).astype(np.float64),
            "idx": body.acc(pr["indices"]).astype(np.int64),
            "mat": body.j["materials"][pr["material"]].get("name", "m"),
        })


def posed_vertices(pr, S):
    p = pr["pos"]
    out = np.zeros_like(p)
    for k in range(4):
        w = pr["w"][:, k:k + 1]
        M = np.stack([S[j] for j in pr["j"][:, k]])          # (n, 4, 4)
        out += w * np.einsum("nij,nj->ni", M[:, :3, :], np.hstack([p, np.ones((len(p), 1))]))
    return out


# --- scene -------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.render.resolution_x = RES
sc.render.resolution_y = int(RES * 1.2)
sc.render.film_transparent = False
sc.render.image_settings.file_format = "PNG"
try:
    sc.view_settings.view_transform = "AgX"
except TypeError:
    pass
world = bpy.data.worlds.new("ceu")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.42, 0.50, 0.58, 1)                     # bright overcast sky
bg.inputs[1].default_value = 0.9
sc.world = world
sun = bpy.data.objects.new("sol", bpy.data.lights.new("sol", "SUN"))
sun.data.energy = 3.6
sun.data.angle = math.radians(9)
sun.data.color = (1.0, 0.93, 0.82)
sun.rotation_euler = (math.radians(52), 0, math.radians(35))
sc.collection.objects.link(sun)
fill = bpy.data.objects.new("ceu_luz", bpy.data.lights.new("ceu_luz", "AREA"))
fill.data.energy = 220
fill.data.size = 6
fill.data.color = (0.78, 0.85, 0.95)
fill.location = (3, -4, 4)
fill.rotation_euler = (math.radians(55), 0, math.radians(155))
sc.collection.objects.link(fill)
ground = bpy.data.meshes.new("chao")
ground.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
gm = bpy.data.materials.new("M_chao")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.23, 0.13, 1)
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
ground.materials.append(gm)
sc.collection.objects.link(bpy.data.objects.new("chao", ground))

# materials of the body come from the GLB (skin, eyes, brows); the game paints the body texture per side
bpy.ops.import_scene.gltf(filepath=BODY)
MATS = {}
for o in list(sc.objects):
    if o.type == "MESH" and o.data.materials:
        MATS[o.data.materials[0].name] = o.data.materials[0]
    if o.type in ("MESH", "ARMATURE"):
        o.hide_render = True
BODY_MATS = [MATS.get(p["mat"]) or bpy.data.materials.new(p["mat"]) for p in PRIMS]


def outfit_image(name):
    path = os.path.join(TEXDIR, name)
    return bpy.data.images.load(path, check_existing=True) if os.path.exists(path) else None


def set_outfit(mat, image):
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and "Normal" not in n.image.name and "Rough" not in n.image.name:
            if image:
                n.image = image
            return


def build_body(S, texture):
    objs = []
    for k, pr in enumerate(PRIMS):
        mat = BODY_MATS[k]
        if pr["mat"] == "MI_Superhero_Male" and texture:
            set_outfit(mat, texture)
        verts = posed_vertices(pr, S)
        co = [(float(x), float(-z), float(y)) for x, y, z in verts]
        faces = [tuple(int(i) for i in pr["idx"][t:t + 3]) for t in range(0, len(pr["idx"]), 3)]
        name = "corpo_%d" % k
        me = bpy.data.meshes.get(name) or bpy.data.meshes.new(name)
        me.clear_geometry()
        me.from_pydata(co, [], faces)
        uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
        loop_v = [0] * len(me.loops)
        for poly in me.polygons:
            for li in poly.loop_indices:
                loop_v[li] = me.loops[li].vertex_index
        uv = pr["uv"]
        for li, vi in enumerate(loop_v):
            uvl.data[li].uv = (float(uv[vi][0]), 1.0 - float(uv[vi][1]))
        for poly in me.polygons:
            poly.use_smooth = True
        me.materials.clear()
        me.materials.append(mat)
        me.update()
        ob = bpy.data.objects.get(name)
        if not ob:
            ob = bpy.data.objects.new(name, me)
            sc.collection.objects.link(ob)
        ob.data = me
        ob.hide_render = False
        objs.append(ob)
    return objs


# --- the kit -----------------------------------------------------------------
kits = {}
for side, path in (("lusitano", KIT_L), ("legionario", KIT_R)):
    before = set(sc.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    pieces = []
    for o in sc.objects:
        if o in before or o.type != "MESH":
            continue
        mount = o.get("mount")
        if not mount:
            continue
        o.hide_render = True
        pieces.append((o, mount))
    kits[side] = pieces
    print(side, "pieces", [m for _, m in pieces])


def camera_view(name):
    views = {
        "front":   ((0.0, -2.35, 1.45), (0, 0, 1.35), 55),
        "profile": ((2.35, 0.0, 1.45), (0, 0, 1.32), 55),
        "back":    ((0.0, 2.35, 1.45), (0, 0, 1.34), 55),
        "march":   ((1.70, -2.55, 1.30), (0, 0, 1.02), 50),
        "combat":  ((1.45, -2.45, 1.30), (0, 0, 1.10), 50),
        "attack":  ((-1.75, -2.25, 1.50), (0, 0, 1.28), 50),
        "far":     ((0.0, -9.5, 1.70), (0, 0, 1.05), 32),
    }
    return views[name]


cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam


def shoot(eye, target, lens, path):
    cam.location = eye
    cam.data.lens = lens
    cam.data.sensor_width = 36
    d = np.array(target, float) - np.array(eye, float)
    cam.rotation_euler = (math.atan2(math.hypot(d[0], d[1]), -d[2]), 0, math.atan2(d[0], d[1]))
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


SHOTS = [("front", "Idle_Loop", .5, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("profile", "Idle_Loop", .5, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("back", "Idle_Loop", .5, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("march", "Walk_Loop", .62, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("combat", "Idle_Shield_Loop", 1.0, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("attack", "Sword_Regular_A", .30, "body_lusitano.jpg", "body_roman_mail.jpg"),
         ("far", "Idle_Shield_Loop", 1.0, "body_lusitano.jpg", "body_roman_mail.jpg")]

for side in ("lusitano", "legionario"):
    for view, clip, t, texL, texR in SHOTS:
        if ONLY and view not in ONLY:
            continue
        mats = clip_pose(clip, t)
        S = skin(mats)
        build_body(S, outfit_image(texL if side == "lusitano" else texR))
        for other, pieces in kits.items():
            for o, mount in pieces:
                o.hide_render = other != side
                if other == side:
                    delta = mats[mount] @ np.linalg.inv(BIND[mount])
                    o.matrix_world = C @ delta @ np.linalg.inv(C)
        eye, target, lens = camera_view(view)
        shoot(eye, target, lens, os.path.join(OUT, "%s-%s.png" % (side, view)))
        print("rendered", side, view)
