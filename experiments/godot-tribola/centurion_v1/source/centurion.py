"""Blender 4.3 / bpy. From experiments/godot-tribola run blender -b -t 2 -P centurion_v1/source/centurion.py"""

import bpy, bmesh, sys
from math import copysign, cos, exp, pi, sin, sqrt, tau
from pathlib import Path
from mathutils import Vector
from collections import defaultdict

sys.path.insert(0, str(Path(__file__).parent))
from retarget import animate, UAL, P

here = Path(__file__).parent
out = here.parent / "models"
out.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath="assets/chars/body.glb")
arm = bpy.data.objects["Armature"]
body = bpy.data.objects["SuperHero_Male"]
eyes = bpy.data.objects["Eyes"]
brows = bpy.data.objects["Eyebrows"]


def active(o):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)


def sat(a):
    return min(1.0, max(0.0, a))


def linear(s):
    return Vector([((int(s[i : i + 2], 16) / 255 + 0.055) / 1.055) ** 2.4 for i in (0, 2, 4)])


def add_color(o, cols):
    layer = o.data.color_attributes.new(name="COLOR_0", type="FLOAT_COLOR", domain="POINT")
    for v, col in zip(layer.data, cols):
        v.color = (*col, 1)
    o.data.color_attributes.active_color_index = 0


def simplify(o, k):
    if k >= 1:
        return
    active(o)
    mod = o.modifiers.new("Reduction", "DECIMATE")
    mod.ratio = k
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)


for o in [body, eyes, brows]:
    # Fold the Quaternius finger chains into the hand for the 28 joint convention.
    for v in o.data.vertices:
        groups = defaultdict(float)
        for g in v.groups:
            n = o.vertex_groups[g.group].name
            if n not in UAL:
                groups["hand_" + n[-1] if n.endswith(("_l", "_r")) else "pelvis"] += g.weight
        for name, w in groups.items():
            o.vertex_groups[name].add([v.index], w, "ADD")
    for g in list(o.vertex_groups):
        if g.name not in UAL:
            o.vertex_groups.remove(g)
active(arm)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
for b in list(eb):
    if b.name not in UAL:
        eb.remove(b)
for b in eb:
    b.name = P + UAL[b.name]
for par, name, head in (
    [("Head", "HeadTop_End", (0, 0.01, 1.81)), ("Head", "HeadFront", (0, -0.116, 1.656))]
    + [(s + "Hand", s + "HandMiddle4", (0.925 * k, 0.052, 1.448)) for s, k in [("Right", -1), ("Left", 1)]]
    + [(s + "ToeBase", s + "Toe_End", (0.114 * k, -0.133, 0.015)) for s, k in [("Right", -1), ("Left", 1)]]
):
    b = eb.new(P + name)
    b.parent = eb[P + par]
    b.head = head
    b.tail = b.head + Vector((0, 0, 0.022))
bpy.ops.object.mode_set(mode="OBJECT")
assert len(arm.data.bones) == 28
for o in [body, eyes, brows]:
    for g in o.vertex_groups:
        if g.name in UAL:
            g.name = P + UAL[g.name]
# Clear geometry hidden by the fitted shirt. Keep the full face, hands and lower legs.
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.delete(
    bm, geom=[v for v in bm.verts if 0.718 < v.co.z < 1.46 and abs(v.co.x) < 0.272], context="VERTS"
)
bm.to_mesh(body.data)
bm.free()
body.data.update()
# Use the leg island below the base character's baked sportswear for the exposed thigh.
uv = body.data.uv_layers.active.data
for lp in body.data.loops:
    z = body.data.vertices[lp.vertex_index].co.z
    if 0.535 < z < 0.74:
        uv[lp.index].uv.y -= copysign(0.34 * (z - 0.535), body.data.vertices[lp.vertex_index].co.x)
for o in [body, eyes, brows]:
    colors = []
    for v in o.data.vertices:
        x, y, z = v.co
        u = abs(x)
        if u > 0.805 and z > 1.36:
            l = u - 0.805
            angle = l * 8.0
            v.co.x = copysign(0.805 + sin(angle) / 8 + (z - 1.45) * sin(angle), x)
            v.co.z = 1.45 + (z - 1.45) * cos(angle) - (1 - cos(angle)) / 8
        if z > 1.55 and u < 0.121:
            # Lower the inner brows and upper lid. Keep the two eyes registered with the skin.
            if abs(z - 1.699) < 0.033 and y < -0.035:
                v.co.z -= 0.0045 * exp(-(((z - 1.707) / 0.009) ** 2) - ((u - 0.031) / 0.022) ** 2)
                if o == brows:
                    v.co.z -= 0.003 * sat((0.045 - u) / 0.022)
                    v.co.y -= 0.0015
            v.co.x *= 1 + 0.04 * exp(-(((z - 1.651) / 0.046) ** 2))
            v.co.y -= 0.003 * exp(-(((z - 1.71) / 0.01) ** 2))
            # Squared lower jaw and nose bridge, heavier brow. Keep eyelids registered.
            v.co.x *= 1 + 0.105 * exp(-(((z - 1.602) / 0.042) ** 2))
            v.co.y -= 0.005 * exp(-(((z - 1.645) / 0.026) ** 2) - (x / 0.015) ** 2)
            v.co.y -= 0.005 * exp(-(((z - 1.584) / 0.025) ** 2))
            v.co.z += 0.003 * sat((u - 0.015) / 0.038) if o == brows else 0
        if o == brows:
            v.co.z = 1.703 + (v.co.z - 1.703) * 0.745
            v.co.y += 0.0015
        if o == body:
            # Taper the covered portion of the thigh under the tunic.
            if 0.31 < u < 0.67 and 1.35 < z < 1.53:
                # Soften the emphatic superhero forearm and bring the upper-arm line into the elbow.
                v.co.z += 0.011 * exp(-(((u - 0.388) / 0.081) ** 2)) - 0.009 * exp(
                    -(((u - 0.502) / 0.053) ** 2)
                )
                v.co.z -= (z - 1.446) * 0.093 * exp(-(((u - 0.50) / 0.052) ** 2))
            if 0.56 < z < 0.74:
                shrink = 0.25 * sat((z - 0.56) / 0.15)
                v.co.x = copysign(0.115 + (u - 0.115) * (1 - shrink), x)
                v.co.y = 0.055 + (y - 0.055) * (1 - shrink)
            # Grey at the sideburns, stubble on the chin and a receding crop.
            hair = sat((z - 1.623 + min(0.12, y) * 0.82) * 94) if y > 0.001 and z > 1.591 else 0
            hair = max(hair, sat((z - 1.758 + 0.036 * sat(u / 0.067)) * 155) * sat((z - 1.725) * 80))
            beard = (
                sat((1.622 - z + 0.028 * sat((u - 0.024) / 0.043)) * 155)
                * sat((z - 1.55) * 120)
                * sat((-y + 0.024) * 60)
            )
            beard = max(
                beard,
                0.78
                * sat((0.03 - u) * 370)
                * sat((z - 1.619) * 390)
                * sat((1.641 - z) * 230)
                * sat((-y - 0.06) * 80),
            )
            tone = Vector((0.68, 0.62, 0.56)).lerp(Vector((0.12, 0.15, 0.17)), beard * 0.83)
            if z < 1.49:
                tone = Vector((0.65, 0.61, 0.58)) * (0.74 + 0.26 * sat(z * 4))
            if z > 1.55 and u < 0.118:
                tone = tone.lerp(Vector((0.125, 0.135, 0.16)), hair)
            if 1.635 < z < 1.735 and y < -0.037:
                # Under-eye trough and diagonal nasolabial shadow.
                tone *= 1 - 0.32 * exp(
                    -(((z - 1.682 + 0.005 * cos(100 * u)) / 0.005) ** 2) - ((u - 0.035) / 0.022) ** 2
                )
                tone *= 1 - 0.25 * exp(
                    -(((z - 1.637) / 0.019) ** 2) - ((u - 0.03 + 0.59 * (z - 1.637)) / 0.005) ** 2
                )
                tone *= 1 - 0.48 * exp(-(((z - 1.705) / 0.013) ** 2) - ((u - 0.031) / 0.024) ** 2)
            colors.append(tone)
    if colors:
        add_color(o, colors)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.update()
for o in (eyes, brows):
    o.data.materials[0].node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.67
add_color(
    brows,
    [
        linear("332820").lerp(linear("755e4a"), sat((abs(v.co.x) - 0.038) / 0.024))
        for v in brows.data.vertices
    ],
)
add_color(eyes, [Vector((0.32, 0.29, 0.26)) for v in eyes.data.vertices])
body.name = "Veteran"
simplify(eyes, 0.38)
simplify(brows, 0.35)


# All new pieces share three small repeatable material pairs.
def fabric(kind, metal, rough):
    m = bpy.data.materials.new(kind)
    m.use_nodes = True
    m.use_backface_culling = False
    n = m.node_tree.nodes
    bs = n.get("Principled BSDF")
    link = m.node_tree.links.new
    bs.inputs["Metallic"].default_value = metal
    bs.inputs["Roughness"].default_value = rough
    for suf in ("_c", "_n"):
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(here / "tiles" / (kind + suf + ".png")))
        if suf == "_c":
            link(t.outputs[0], bs.inputs["Base Color"])
        else:
            t.image.colorspace_settings.name = "Non-Color"
            a = n.new("ShaderNodeNormalMap")
            link(t.outputs[0], a.inputs["Color"])
            link(a.outputs[0], bs.inputs["Normal"])
    return m


metal = fabric("patina", 0.61, 0.53)
wool = fabric("wool", 0.0, 0.92)
mail = fabric("links", 0.68, 0.56)


def mix(a, b, t):
    t = sat(t)
    return {a: 1 - t, b: t} if a != b else {a: 1}


def torso(p):
    x, y, z = p
    if z < 0.97:
        s = "Left" if x > 0 else "Right"
        return mix("Hips", s + "UpLeg", sat((0.98 - z) / 0.26) * (0.51 + 0.45 * sat(abs(x) / 0.086)))
    if z < 1.12:
        return mix("Hips", "Spine", (z - 0.97) / 0.15)
    if z < 1.27:
        return mix("Spine", "Spine1", (z - 1.12) / 0.15)
    return mix("Spine1", "Spine2", (z - 1.27) / 0.12)


class Part:
    def __init__(self, name, mat):
        self.name = name
        self.mat = mat
        self.v = []
        self.uv = []
        self.c = []
        self.w = []
        self.f = []

    def point(self, p, uv, col, w):
        self.v.append(tuple(p))
        self.uv.append(uv)
        self.c.append(linear(col) if isinstance(col, str) else col)
        self.w.append(w(p) if callable(w) else {w: 1} if isinstance(w, str) else w)
        return len(self.v) - 1

    def grid(self, n, m, fn, flip=False):
        prev = None
        for j in range(m + 1):
            row = [self.point(*fn(i / n, j / m, i, j)) for i in range(n + 1)]
            if j:
                for i in range(n):
                    q = (prev[i], prev[i + 1], row[i + 1], row[i])
                    self.f.append(q[::-1] if flip else q)
            prev = row

    def sphere(self, c, r, col, weight, n=10, m=6):
        def pt(u, v, *_):
            t = u * tau
            h = pi * (v - 0.5) * 0.995
            return (
                (c[0] + r[0] * sin(t) * cos(h), c[1] - r[1] * cos(t) * cos(h), c[2] + r[2] * sin(h)),
                (u, v),
                col,
                weight,
            )

        self.grid(n, m, pt)

    def tube(self, pts, r, col, w, n=6):
        pts = list(map(Vector, pts))
        frames = []
        last = None
        for i, p in enumerate(pts):
            v = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if last is None:
                last = Vector((0, 1, 0)) if abs(v.y) < 0.8 else Vector((1, 0, 0))
            a = (last - v * last.dot(v)).normalized()
            b = v.cross(a)
            frames.append((a, b))
            last = a

        def pt(u, v, i, j):
            a, b = frames[j]
            return pts[j] + (a * cos(u * tau) + b * sin(u * tau)) * r, (u, v), col, w

        self.grid(n, len(pts) - 1, pt)

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        me.update()
        o = bpy.data.objects.new(self.name, me)
        sc.collection.objects.link(o)
        o.parent = arm
        me.materials.append(self.mat)
        uv = me.uv_layers.new(name="UVMap")
        for l in me.loops:
            uv.data[l.index].uv = self.uv[l.vertex_index]
        for f in me.polygons:
            f.use_smooth = True
        add_color(o, self.c)
        for i, ws in enumerate(self.w):
            for name, k in ws.items():
                if k < 1e-6:
                    continue
                assert P + name in arm.data.bones, name
                (o.vertex_groups.get(P + name) or o.vertex_groups.new(name=P + name)).add([i], k, "REPLACE")
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.000035)
        bm.to_mesh(me)
        bm.free()
        me.update()
        o.modifiers.new("Skin", "ARMATURE").object = arm
        return o


def loop(p, rows, n, col, w, scale=0.24, pleat=0.0):
    def vertex(u, v, i, j):
        t = tau * u
        z, xr, yr, cy = rows[j][:4]
        f = pleat * (0.56 * cos(17 * t + 0.6 * z) + 0.27 * sin(11 * t - 4 * z) + 0.28 * sin(7 * t + 2 * z))
        if z < 1.1:
            f += 0.006 * sin(13 * t + 1.9 * z) + 0.003 * cos(21 * t - 3 * z)
            z += 0.009 * sin(t * 5 + 1) + 0.004 * cos(t * 9)
        x = (xr + f) * sin(t)
        y = cy - (yr + f) * cos(t)
        c = col if len(rows[j]) < 5 else rows[j][4]
        return (
            (x, y, z),
            (u * round(tau * max(k[1] for k in rows) / scale), z / scale),
            linear(c) * (1 + f * 10),
            w,
        )

    p.grid(n, len(rows) - 1, vertex)


iron = Part("Hamata", mail)
trim = Part("Leather", wool)
brass = Part("Fittings", metal)
fibula = Part("Fibula", metal)
drape = Part("Sagum", wool)
hat = Part("Montefortino", metal)
plume = Part("Insignia", wool)
red = "732420"
gold = "f5be66"
edge = "e5ae5d"
brown = "5b3324"
rust = "7a4329"
loop(
    iron,
    [
        (0.745, 0.245, 0.19, 0.022, "504b48"),
        (0.756, 0.244, 0.189, 0.022),
        (0.82, 0.232, 0.186, 0.022),
        (0.91, 0.212, 0.172, 0.019),
        (1, 0.192, 0.15, 0.02),
        (1.087, 0.176, 0.143, 0.01),
        (1.12, 0.174, 0.144, 0.009),
        (1.16, 0.193, 0.151, 0.012),
        (1.24, 0.197, 0.159, 0.017),
        (1.33, 0.226, 0.173, 0.018),
        (1.395, 0.243, 0.18, 0.018),
        (1.45, 0.242, 0.161, 0.026),
        (1.493, 0.217, 0.138, 0.032),
        (1.53, 0.168, 0.113, 0.034),
        (1.55, 0.09, 0.092, 0.032),
    ],
    40,
    "77746f",
    torso,
    0.168,
    0.009,
)
loop(
    trim,
    [
        (0.639, 0.249, 0.190, 0.024, "a77a3f"),
        (0.652, 0.249, 0.19, 0.024, "ba8c54"),
        (0.669, 0.247, 0.189, 0.024, "874b27"),
        (0.677, 0.246, 0.188, 0.024),
        (0.723, 0.24, 0.181, 0.023),
        (0.81, 0.228, 0.177, 0.022),
    ],
    48,
    "926338",
    torso,
    0.24,
    0.012,
)
loop(
    trim,
    [
        (1.061, 0.188, 0.155, 0.012, "46271a"),
        (1.067, 0.191, 0.157, 0.012, "a17043"),
        (1.077, 0.189, 0.157, 0.012),
        (1.117, 0.188, 0.156, 0.01),
        (1.124, 0.187, 0.156, 0.01, "ad7245"),
        (1.13, 0.185, 0.153, 0.01),
    ],
    32,
    brown,
    torso,
)
for i in [-2, -1, 1, 2, 3]:
    x = i * 0.037
    brass.sphere(
        (x, 0.01 - 0.157 * sqrt(1 - (x / 0.189) ** 2), 1.095), (0.011, 0.005, 0.011), gold, torso, 8, 4
    )
brass.tube(
    [
        (-0.025, -0.152, 1.071),
        (0.024, -0.152, 1.071),
        (0.024, -0.152, 1.12),
        (-0.025, -0.152, 1.12),
        (-0.025, -0.152, 1.071),
    ],
    0.005,
    gold,
    torso,
)
for sign, side in [(1, "Left"), (-1, "Right")]:

    def sleeve(u, v, i, j):
        t = tau * u
        x, r = [(0.133, 0.102), (0.202, 0.1), (0.251, 0.096), (0.30, 0.09), (0.333, 0.086), (0.343, 0.087)][
            j
        ]
        return (
            (x * sign, 0.068 - r * 1.04 * cos(t), 1.448 - r * sin(t)),
            (u * 4, v * 1.55),
            ("77746f" if j < 5 else "65462e"),
            mix("Spine2", side + "Arm", (x - 0.14) / 0.094),
        )

    iron.grid(20, 5, sleeve, sign < 0)
    # Leather footwear with shaped soles, ankle wraps and crossed straps.
    foot = side + "Foot"
    leg = side + "Leg"

    def sole(u, v, i, j):
        t = u * tau
        z, r = [(-0.016, 0.005), (-0.016, 0.98), (-0.011, 1), (0.008, 1), (0.011, 0.96), (0.011, 0.005)][j]
        return (
            (
                sign * (0.126 - 0.005 * cos(t) ** 3)
                + copysign(abs(sin(t)) ** 0.61, sin(t)) * (0.062 + 0.009 * cos(t)) * r,
                0.008 - 0.15 * r * copysign(abs(cos(t)) ** 0.69, cos(t)),
                z,
            ),
            (u, v * 0.1),
            ["392821", "462c1c", "644529", "986644", "69462e", "483020"][j],
            foot,
        )

    trim.grid(20, 5, sole)
    for h, r in [(0.09, 0.049), (0.125, 0.042)]:

        def strap(u, v, *_):
            t = u * tau
            return (
                (sign * 0.119 + r * sin(t), 0.082 - (r + 0.012) * cos(t), h + 0.023 * (v - 0.5)),
                (u, v * 0.15),
                brown,
                mix(foot, leg, (h - 0.075) / 0.06),
            )

        trim.grid(14, 1, strap)
    for k in range(4):

        def band(u, v, *_):
            t = (u - 0.5) * pi
            yy = -0.097 + k * 0.042 + v * 0.024
            return (
                (
                    sign * (0.132 - 0.003 * k) + sin(t) * (0.062 - 0.001 * k),
                    yy + 0.013 * sin(t) * (-1) ** k,
                    0.007 + (0.038 + 0.016 * k + 0.012 * v) * max(0, cos(t)) ** 0.74,
                ),
                (u, v * 0.18),
                rust if k == 1 else brown,
                foot,
            )

        trim.grid(10, 1, band)

    def heel(u, v, *_):
        t = (u - 0.5) * pi
        return (
            (
                sign * 0.12 + 0.049 * sin(t),
                0.082 + 0.07 * cos(t) - v * 0.008,
                0.009 + v * (0.068 + 0.015 * cos(t)),
            ),
            (u, v * 0.4),
            brown,
            foot,
        )

    trim.grid(12, 2, heel, True)
    for k in (-1, 1):
        trim.tube(
            [
                (sign * 0.126 + k * 0.046, 0.122, 0.007),
                (sign * 0.12 + k * 0.044, 0.102, 0.056),
                (sign * 0.12 + k * 0.044, 0.079, 0.12),
            ],
            0.009,
            brown,
            foot,
        )
    brass.sphere((sign * 0.164, 0.067, 0.117), (0.005, 0.013, 0.012), edge, leg, 8, 4)


# Spun bronze profile, rolled lip, crown and low nape guard.
loop(
    hat,
    [
        (1.712, 0.101, 0.121, 0.009, "805134"),
        (1.717, 0.108, 0.13, 0.009, "f3b95d"),
        (1.722, 0.108, 0.13, 0.009, "db9c54"),
        (1.726, 0.103, 0.124, 0.009, "724527"),
        (1.735, 0.102, 0.123, 0.009, "ac723c"),
        (1.752, 0.100, 0.121, 0.011),
        (1.777, 0.092, 0.111, 0.011),
        (1.802, 0.077, 0.096, 0.011),
        (1.826, 0.05, 0.067, 0.011),
        (1.836, 0.026, 0.032, 0.011),
        (1.838, 0.001, 0.001, 0.011),
    ],
    32,
    "a68051",
    "Head",
)
loop(
    hat,
    [
        (1.83, 0.019, 0.019, 0.011),
        (1.837, 0.022, 0.022, 0.011),
        (1.844, 0.022, 0.022, 0.011, "f4bc6c"),
        (1.85, 0.012, 0.012, 0.011),
        (1.863, 0.015, 0.015, 0.011),
        (1.868, 0.001, 0.001, 0.011),
    ],
    12,
    "bc8343",
    "Head",
)


def nape(u, v, *_):
    t = (u - 0.5) * 2.29
    return (
        (
            sin(t) * (0.095 + 0.017 * v),
            0.009 + cos(t) * (0.119 + 0.024 * v),
            1.724 - v * (0.057 - 0.012 * t * t),
        ),
        (u, v * 0.3),
        "c38845",
        "Head",
    )


hat.grid(18, 3, nape)
hat.tube([nape(i / 18, 1)[0] for i in range(19)], 0.003, gold, "Head", 5)
for s in [1, -1]:

    def cheek(u, v, i, j):
        z, half, cy, x = [
            (1.577, 0.006, -0.066, 0.062),
            (1.58, 0.017, -0.064, 0.066),
            (1.602, 0.029, -0.059, 0.073),
            (1.637, 0.031, -0.052, 0.081),
            (1.66, 0.023, -0.043, 0.086),
            (1.686, 0.018, -0.044, 0.09),
            (1.714, 0.025, -0.04, 0.097),
        ][j]
        t = 2 * u - 1
        return (
            ((x + 0.009 * (1 - t * t) + t * 0.008) * s, cy + t * half, z),
            (u * 0.27, v * 0.65),
            "a68051",
            "Head",
        )

    hat.grid(5, 6, cheek, s < 0)
    for u in [0, 1]:
        hat.tube([cheek(u, j / 6, 0, j)[0] for j in range(7)], 0.0024, edge, "Head", 5)
    for j in [2, 5]:
        hat.sphere(cheek(0.5, j / 6, 0, j)[0], (0.0048, 0.006, 0.006), gold, "Head", 8, 4)
    # small hammer points on the brow band
    for k in range(1, 5):
        t = k * 0.57 * s
        hat.sphere((sin(t) * 0.102, 0.009 - cos(t) * 0.123, 1.732), (0.0032,) * 3, edge, "Head", 6, 3)
# Three individual vanes, with notches, taper and central rachis.
for k in [-1, 0, 1]:

    def shaft(v):
        return (
            k * (0.082 * v + 0.016 * v * v),
            0.011 + 0.012 * v + 0.055 * v**3,
            (1.853 + (0.256 - 0.046 * abs(k)) * v),
        )

    def feather(u, v, i, j):
        x, y, z = shaft(v)
        s = u * 2 - 1
        w = (
            0.025
            * (sin(v * pi) ** 0.65)
            * min(1, v * 6)
            * (0.62 if j in (4 + 2 * k, 12 - k) and s * k > 0 else 1)
        )
        return (
            (x + s * w, y + abs(s) * 0.008 + 0.003 * sin(v * 13) * s, z - 0.012 * abs(s) * sin(pi * v)),
            (u * 0.18, v),
            "453039" if i == 1 else ("221923" if i == 0 else "19151e"),
            "Head",
        )

    plume.grid(2, 16, feather)
    plume.tube([shaft(i / 8) for i in range(9)], 0.0019, "825741", "Head", 4)


# Folded wool. Asymmetric lower contour and two woven gold bands.
def cloak(u, v, i, j):
    v = [
        0,
        0.016,
        0.037,
        0.046,
        0.054,
        0.072,
        0.088,
        0.1,
        0.135,
        0.2,
        0.3,
        0.42,
        0.55,
        0.68,
        0.77,
        0.85,
        0.91,
        0.96,
        1,
    ][j]
    a = 2 * u - 1
    x = a * (0.269 - 0.07 * v**2) + 0.026 * sin(4 * v) + 0.023
    z0 = 0.679 + 0.22 * u + 0.041 * sin(u * 7.7) - 0.11 * sin(u * pi)
    z = z0 * (1 - v) + (1.551 - 0.075 * a * a) * v
    fold = 0.022 * sin(26 * u + 3 * v) + 0.013 * sin(43 * u - 1.6 * v) + 0.009 * cos(16 * u + v)
    y = 0.235 + 0.091 * (1 - v) ** 2 + fold * (1.45 - 0.61 * v) - 0.076 * a * a - 0.022 * v**9
    col = linear("b57c40" if j in (3, 4, 6, 7) else ("662319" if j == 0 else red)) * (
        0.86 + fold * 6 + 0.08 * sin(4 * u)
    )
    return (x, y, z), (u * 2, v * 3.2), col, mix("Hips", "Spine2", (v - 0.13) / 0.68)


drape.grid(32, 18, cloak, True)


# Shoulder yoke goes over both trapezius muscles into a diagonally gathered front.
def shawl(u, v, i, j):
    t = u * tau
    sn = sin(t)
    cs = cos(t)
    left = (sn + 1) * 0.5
    fall = (0.05 + 0.28 * left**1.42) * max(0.35, cs * 0.47 + 0.58)
    f = (0.014 * sin(21 * v + 4 * sn) + 0.006 * sin(35 * v - 3 * sn)) * sin(pi * v)
    xr = 0.074 + (0.22 + 0.03 * sn) * sin(v * 1.64)
    yr = 0.086 + 0.123 * sin(v * 1.67)
    z = (
        1.554
        + 0.035 * sin(v * pi)
        - 0.022 * v * sn
        - v**1.7 * fall
        - 0.008 * v
        + 0.012 * sin(3 * t) * v
        + f
        - 0.068 * max(0, sn) ** 2 * max(cs, 0) * v**2
        + 0.015 * sn**2
    )
    x = sn * (xr + f)
    y = 0.034 - cs * (yr + f) + 0.03 * min(cs, 0) ** 2
    z += 0.016 * sat((abs(sn) - 0.52) / 0.38) * sin(pi * v) ** 0.6
    if sn > 0 and cs > 0:
        y -= 0.024 * sat((sn - 0.12) / 0.51) * sat(v * 2.7)
        # reserve room for the sleeve below the left shoulder
    if cs > 0:
        y -= 0.042 * (sin(t) ** 2) * v + 0.01 * v
    if cs < 0:
        y += 0.049 * (sin(t) ** 2) * v
    if cs > 0:
        gather = exp(-(((x + 0.116) / 0.071) ** 2))
        z = z * (1 - gather * 0.72) + (1.493 + 0.026 * (0.5 - v)) * gather * 0.72
        y = y * (1 - gather * 0.80) - 0.171 * gather * 0.80
        y -= 0.012 * sin(25 * v + 3 * sn) * max(0, sn + 0.41)
    tone = 0.92 + 0.15 * sin(21 * v + sn * 4) - 0.08 * (j == 14)
    tone *= 0.87 + 0.165 * sin(25 * v + 3 * sn) + 0.05 * (j == 14)
    return (
        (x, y, z),
        (u * 5, v),
        linear(red) * tone,
        mix("Spine2", ("Left" if x > 0 else "Right") + "Arm", max(0, (abs(x) - 0.146) / 0.122) * 0.93),
    )


drape.grid(36, 14, shawl, True)
# Folded outer edge and collar.
for j in [0]:
    drape.tube([shawl(i / 36, j / 14, i, j)[0] for i in range(37)], 0.005, "822519", "Spine2", 4)
for radius, dep, c in [
    (0.031, -0.171, "6f4120"),
    (0.028, -0.177, "f2be6c"),
    (0.022, -0.182, "8a5827"),
    (0.016, -0.186, "df9f4d"),
]:
    fibula.sphere((-0.117, dep, 1.492), (radius, 0.007, radius), c, "Spine2", 12, 4)
for part in [hat, plume]:
    part.v = [(x, y, z + 0.016) for x, y, z in part.v]
for part in [iron, trim, brass, fibula, drape, hat, plume]:
    part.finish()
animate(arm, sc)


def grips(o):
    o.shape_key_add(name="Basis")
    for side, sg in [("Left", 1), ("Right", -1)]:
        key = o.shape_key_add(name="Grip_" + side)
        for v in key.data:
            x, y, z = v.co
            l = sg * x - 0.813
            if l > 0 and z > 1.3 and z < 1.53:
                a = l * 22
                v.co.x = sg * (0.813 + sin(a) * 0.045 + (z - 1.451) * sin(a))
                v.co.z = 1.451 + (z - 1.451) * cos(a) - 0.045 * (1 - cos(a))


def blend_preview():
    # Make Blender's Material Preview show the GLB's vertex colour multiplication.
    for mat in {o.data.materials[0] for o in sc.objects if o.type == "MESH" and o.parent == arm}:
        nodes = mat.node_tree.nodes
        target = nodes.get("Principled BSDF").inputs["Base Color"]
        if not target.is_linked:
            continue
        texture = target.links[0].from_socket
        color = nodes.new("ShaderNodeVertexColor")
        color.layer_name = "COLOR_0"
        color.location = (-700, 480)
        mul = nodes.new("ShaderNodeMixRGB")
        mul.blend_type = "MULTIPLY"
        mul.inputs[0].default_value = 1
        mul.location = (-300, 360)
        mat.node_tree.links.new(texture, mul.inputs[1])
        mat.node_tree.links.new(color.outputs[0], mul.inputs[2])
        mat.node_tree.links.new(mul.outputs[0], target)
    for track in arm.animation_data.nla_tracks:
        track.mute = track.name != "RC_Stand"
    sc.frame_start = 0
    sc.frame_end = 89
    sc.frame_set(12)
    arm.show_in_front = False
    active(arm)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(here / "Centurion.blend"), compress=True, copy=True)


def export(level):
    objs = [o for o in sc.objects if o.type == "MESH" and o.parent == arm]
    active(arm)
    for o in objs:
        o.select_set(True)
    name = "Centurion_LOD" + str(level)
    print("MESHES", [(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in objs])
    bpy.ops.export_scene.gltf(
        filepath=str(out / (name + ".glb")),
        export_format="GLB",
        use_selection=True,
        export_animation_mode="NLA_TRACKS",
        export_apply=False,
        export_force_sampling=True,
        export_frame_step=1,
        export_try_sparse_sk=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_image_format="AUTO",
    )


# Separate mode preserves the production export exactly when building the editable .blend.
for lod in range(1 if "--save-source" in sys.argv else 3):
    if lod:
        body.shape_key_clear()
        for o in list(sc.objects):
            if o.type != "MESH" or o.parent != arm:
                continue
            factor = [1, 0.425, 0.36][lod]
            if o.name == "Insignia":
                factor = 0.71
            simplify(o, factor)
    # Keep at most four nonzero influences and reject invalid topology before export.
    for obj in [o for o in sc.objects if o.type == "MESH" and o.parent == arm]:
        obj.data.validate(verbose=True)
        for v in obj.data.vertices:
            weights = sorted([(g.weight, g.group) for g in v.groups], reverse=True)
            total = sum(w for w, i in weights[:4])
            assert total > 0, (obj.name, v.index)
            for w, i in weights[4:]:
                obj.vertex_groups[i].remove([v.index])
            for w, i in weights[:4]:
                obj.vertex_groups[i].add([v.index], w / total, "REPLACE")
    grips(body)
    if "--save-source" in sys.argv:
        blend_preview()
    else:
        export(lod)
