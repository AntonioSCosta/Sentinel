"""Viriato V1 kit (headless bpy + numpy): the LUS-EQ-005 javelin, a falcata scabbard, the shield sling on the body,
and the rest sockets of the carried kit, each placed against the body mesh with a measured clearance.

LUS-EQ-005, javelin (one model, carried x2): an ash shaft with a socketed iron head, a short leaf blade with two barbs
(the hooked javelin of Iberian and Lusitanian finds), an iron butt ferrule and a leather grip binding at the balance
point. Strabo (Geography 3.3.6) gives the Lusitanian foot soldier several javelins and a small round shield slung from
the shoulder by thongs; the dimensions here are a design choice inside that, not a copy of one find.
Frame (glTF): origin at the grip (balance point), point along +Z, metres.

Scabbard: leather over the kit falcata's own blade profile (assets/kit/models/falcata.glb, 6 mm clear of it), bronze
throat and chape, two suspension rings. Its frame IS the sheathed falcata's frame: sheathing = falcata at the scabbard.

Shield sling (telamon): a leather strap on the body from the right shoulder across the chest to the left hip and back up
the back, weighted from the torso only (not the goatskin, hair or arms) so the arms never drag it. The caetra hangs on
the back from it; the strap stays on in every loadout.

Sockets (written to --sockets, glTF model space at the T-pose rest, with the bone that carries each):
  caetra_back (Spine2): the kit caetra hung by its grip on the sling, face out, GAP_M clear of the body, hair included.
  scabbard (Hips): at the left hip behind the dagger, hilt forward and up for the cross draw.

usage: python build_kit.py -- <body.glb> <kit falcata.glb> <kit caetra.glb> <out dir> [--preview]
  writes <out dir>/LUS-EQ-005_javelin.glb, viriato_scabbard.glb, viriato_v1_kit.glb (body + sling),
  viriato_kit_sockets.json and, with --preview, kit_preview_{front,back,side}.png
Blender axes: character faces -Y, left at +X; glTF: faces +Z, left at +X (x, y, z)_gltf = (x, z, -y)_blender."""
import json
import math
import os
import sys

import bpy  # noqa: I001  (bpy first: it provides bmesh and mathutils)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial import cKDTree

JAV = {"length_m": 1.55, "grip_from_butt_m": 0.90, "shaft_r_m": (0.0095, 0.0080), "head_len_m": 0.135,
       "socket_len_m": 0.060, "blade_w_m": 0.024, "barb_m": 0.012, "ferrule_m": 0.035, "binding_m": 0.12}
GAP_M = 0.010  # shield inner side to body (hair, goatskin) at rest
SHIELD_AT = (0.0, 0.14, 1.25)  # where the grip meets the sling on the back (Blender axes)
LEATHER_RECT = ((448 + 12) / 4096, 1 - (896 + 180) / 4096, (448 + 180) / 4096, 1 - 908 / 4096)  # fix_body.py swatch
TORSO = {"Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"}
B2G = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))  # Blender -> glTF


def mat_list(m):
    return [list(map(float, r)) for r in m]


# ---- procedural textures ----------------------------------------------------------------------------------------
def noise2(h, w, scale, seed):
    rng = np.random.default_rng(seed)
    g = rng.random((h // scale + 2, w // scale + 2)).astype(np.float32)
    yi, xi = np.mgrid[0:h, 0:w].astype(np.float32) / scale
    y0, x0 = yi.astype(int), xi.astype(int)
    fy, fx = yi - y0, xi - x0
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = g[y0, x0] * (1 - fx) + g[y0, x0 + 1] * fx
    b = g[y0 + 1, x0] * (1 - fx) + g[y0 + 1, x0 + 1] * fx
    return a * (1 - fy) + b * fy


def image(name, rgb):
    h, w, _ = rgb.shape
    img = bpy.data.images.new(name, w, h, alpha=False)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px[::-1].ravel())
    img.pack()
    return img


def material(name, base_img, rough, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = base_img
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def wood_tex():
    h, w = 512, 64  # v along the shaft
    n = noise2(h, w, 6, 11)
    grain = 0.5 + 0.5 * np.sin(np.linspace(0, 1, w)[None, :] * 40 + n * 6 + noise2(h, w, 40, 12) * 3)
    base = np.array((0.47, 0.34, 0.21)) * (0.82 + 0.18 * grain[..., None]) * (0.9 + 0.2 * noise2(h, w, 60, 13)[..., None])
    grime = np.clip(noise2(h, w, 30, 14) - 0.55, 0, 1)[..., None] * 0.6  # handled, rained on
    return base * (1 - grime) + np.array((0.25, 0.19, 0.13)) * grime


def iron_tex():
    h, w = 128, 128
    n = noise2(h, w, 8, 21) * 0.6 + noise2(h, w, 30, 22) * 0.4
    rust = np.clip(n - 0.62, 0, 1)[..., None] * 2.0
    return np.array((0.24, 0.235, 0.225)) * (0.85 + 0.3 * n[..., None]) * (1 - rust) + np.array((0.33, 0.2, 0.12)) * rust


def leather_tex(col):
    h, w = 128, 128
    n = noise2(h, w, 4, 31) * 0.5 + noise2(h, w, 20, 32) * 0.5
    return np.array(col) * (0.85 + 0.3 * n[..., None])


def bronze_tex():
    h, w = 128, 128
    n = noise2(h, w, 10, 41)
    ver = np.clip(0.35 - n, 0, 1)[..., None] * 1.3
    return np.array((0.36, 0.27, 0.15)) * (0.9 + 0.2 * n[..., None]) * (1 - ver) + np.array((0.24, 0.33, 0.27)) * ver


# ---- geometry helpers (built directly in glTF axes, converted on the way in) ------------------------------------
def new_object(name, verts, faces, uvs, mat):
    """verts in glTF axes; uvs per face-corner list aligned with faces."""
    me = bpy.data.meshes.new(name)
    bv = [(x, -z, y) for x, y, z in verts]
    me.from_pydata(bv, [], faces)
    me.uv_layers.new(name="UVMap")
    uvl = me.uv_layers[0].data
    k = 0
    for f, fu in zip(me.polygons, uvs):
        for li, uv in zip(f.loop_indices, fu):
            uvl[li].uv = uv
            k += 1
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def lathe(name, profile, mat, n=12, v_scale=1.0):
    """Surface of revolution about glTF +Z: profile = [(z, r)], capped ends. UV u around, v along z."""
    verts, faces, uvs = [], [], []
    for z, r in profile:
        for i in range(n):
            a = 2 * math.pi * i / n
            verts.append((r * math.cos(a), r * math.sin(a), z))
    z0 = profile[0][0]
    for j in range(len(profile) - 1):
        for i in range(n):
            i2 = (i + 1) % n
            faces.append((j * n + i, j * n + i2, (j + 1) * n + i2, (j + 1) * n + i))
            va, vb = (profile[j][0] - z0) * v_scale, (profile[j + 1][0] - z0) * v_scale
            uvs.append([(i / n, va), ((i + 1) / n, va), ((i + 1) / n, vb), (i / n, vb)])
    for j, rev in ((0, True), (len(profile) - 1, False)):
        if profile[j][1] > 1e-5:
            f = tuple(j * n + i for i in range(n))
            faces.append(f[::-1] if rev else f)
            uvs.append([(0.5 + 0.5 * math.cos(2 * math.pi * i / n), 0.5 + 0.5 * math.sin(2 * math.pi * i / n)) for i in range(n)][::-1 if rev else 1])
    return new_object(name, verts, faces, uvs, mat)


def loft(name, sections, mat):
    """Closed loft through cross-sections (each a list of glTF points, same count). UV u around, v along."""
    n = len(sections[0])
    verts = [p for s in sections for p in s]
    faces, uvs = [], []
    for j in range(len(sections) - 1):
        for i in range(n):
            i2 = (i + 1) % n
            faces.append((j * n + i, j * n + i2, (j + 1) * n + i2, (j + 1) * n + i))
            v0, v1 = j / (len(sections) - 1), (j + 1) / (len(sections) - 1)
            uvs.append([(i / n, v0), ((i + 1) / n, v0), ((i + 1) / n, v1), (i / n, v1)])
    for j, rev in ((0, True), (len(sections) - 1, False)):
        f = tuple(j * n + i for i in range(n))
        faces.append(f[::-1] if rev else f)
        uvs.append([(0.5, 0.5)] * n)
    return new_object(name, verts, faces, uvs, mat)


def join(objs, name):
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def export(objs, path):
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="AUTO")


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


# ---- LUS-EQ-005 --------------------------------------------------------------------------------------------------
def build_javelin(path):
    j = JAV
    butt, tip = -j["grip_from_butt_m"], j["length_m"] - j["grip_from_butt_m"]
    head0 = tip - j["head_len_m"]
    r0, r1 = j["shaft_r_m"]
    wood = material("ash", image("ash", wood_tex()), 0.62, 0.0)
    iron = material("iron", image("iron", iron_tex()), 0.45, 0.85)
    leather = material("leather", image("leather", leather_tex((0.21, 0.15, 0.10))), 0.75, 0.0)
    zs = np.linspace(butt + j["ferrule_m"] * 0.6, head0 + 0.01, 16)
    shaft = lathe("shaft", [(z, r0 + (r1 - r0) * (z - butt) / (head0 - butt)) for z in zs], wood, 10, 0.6)
    ferrule = lathe("ferrule", [(butt, 0.0035), (butt + 0.006, 0.0075), (butt + j["ferrule_m"], r0 + 0.0012)], iron, 10)
    sock = head0 + j["socket_len_m"]
    socket = lathe("socket", [(head0, r1 + 0.0013), (head0 + 0.01, r1 + 0.0008), (sock, 0.0055), (sock + 0.006, 0.0045)], iron, 10)
    bind = j["binding_m"]
    binding = lathe("binding", [(z, r0 + 0.0022 + 0.0006 * math.sin(z * 900)) for z in np.linspace(-bind * 0.45, bind * 0.55, 14)], leather, 10, 2.0)
    # blade: leaf with a midrib (diamond section), two barbs at its base pointing back
    L = tip - sock
    secs = []
    for k in range(13):
        t = k / 12
        z = sock + t * L
        half = j["blade_w_m"] / 2 * (math.sin(math.pi * min(1.0, t * 1.25)) ** 0.8 if t < 0.8 else (1 - t) / 0.2 * 0.59)
        half = max(half, 0.0006)
        if t < 0.06:  # the barbs, swept back from the socket's mouth
            half = 0.0045 + (j["barb_m"]) * t / 0.06
        th = 0.0042 * (1 - t) + 0.0008
        secs.append([(half, 0, z), (0, th, z), (-half, 0, z), (0, -th, z)])
    blade = loft("blade", secs, iron)
    barbs = []
    for s in (1, -1):  # barb spurs: thin triangles from the blade base back along the socket
        x0 = s * (0.0045 + j["barb_m"])
        verts = [(x0, 0.0, sock + 0.004), (s * 0.0055, 0.0012, sock + 0.006), (s * 0.0055, -0.0012, sock + 0.006),
                 (s * 0.006, 0.0, sock - 0.012)]
        faces = [(0, 1, 3), (0, 3, 2), (0, 2, 1), (1, 2, 3)]
        barbs.append(new_object(f"barb{s}", verts, faces, [[(0, 0), (1, 0), (0, 1)]] * 4, iron))
    jav = join([shaft, ferrule, socket, binding, blade] + barbs, "LUS-EQ-005_javelin")
    export([jav], path)
    tris = sum(len(p.vertices) - 2 for p in jav.data.polygons)
    return {"triangles": tris, "length_m": j["length_m"], "grip_from_butt_m": j["grip_from_butt_m"], "tip_z_m": tip, "butt_z_m": butt}


# ---- scabbard ----------------------------------------------------------------------------------------------------
def build_scabbard(falcata_glb, path):
    bpy.ops.import_scene.gltf(filepath=falcata_glb)
    blade = bpy.data.objects["blade"]
    v = np.array([blade.matrix_world @ x.co for x in blade.data.vertices])
    g = np.c_[v[:, 0], v[:, 2], -v[:, 1]]
    clear_scene()
    z0, z1 = 0.083, float(g[:, 2].max())
    zs = np.linspace(z0, z1 + 0.012, 22)
    leather = material("scabbard_leather", image("scab_leather", leather_tex((0.17, 0.12, 0.085))), 0.72, 0.0)
    bronze = material("scabbard_bronze", image("scab_bronze", bronze_tex()), 0.5, 0.75)
    secs = []
    for z in zs:
        m = np.abs(g[:, 2] - min(z, z1 - 0.004)) < 0.012
        ylo, yhi = (g[m, 1].min(), g[m, 1].max()) if m.any() else (0.07, 0.08)
        ylo, yhi = ylo - 0.006, yhi + 0.006
        if z > z1 - 0.03:  # round the tip
            k = (z - (z1 - 0.03)) / 0.042
            c = 0.5 * (ylo + yhi)
            ylo, yhi = c + (ylo - c) * (1 - k * k * 0.8), c + (yhi - c) * (1 - k * k * 0.8)
        th = 0.0085
        yc, yh = 0.5 * (ylo + yhi), 0.5 * (yhi - ylo)
        sec = []
        for i in range(12):  # rounded-rectangle section, flat faces along x
            a = 2 * math.pi * i / 12
            sec.append((th * math.cos(a) * (1.0 if abs(math.cos(a)) > 0.5 else 0.9), yc + yh * math.copysign(abs(math.sin(a)) ** 0.35, math.sin(a)), z))
        secs.append(sec)
    body = loft("scabbard", secs, leather)

    def band(name, za, zb, grow):
        s2 = []
        for z in (za, zb):  # the nearest leather section, grown about its centre
            sec = np.array(secs[int(np.argmin(np.abs(zs - z)))])
            c = sec.mean(0)
            s2.append([(c[0] + (x - c[0]) * (1 + grow / 0.0085), c[1] + (y - c[1]) * (1 + grow / 0.02), z) for x, y, _ in sec])
        return loft(name, s2, bronze)
    throat = band("throat", z0 - 0.002, z0 + 0.03, 0.0015)
    chape = band("chape", z1 - 0.05, z1 + 0.013, 0.0012)
    rings = []
    for zr in (z0 + 0.045, z0 + 0.16):  # suspension rings on the back (hook-side) edge
        j = int(np.argmin(np.abs(zs - zr)))
        yb = max(q[1] for q in secs[j]) + 0.008
        ring = [(0.0, yb + 0.007 * math.cos(2 * math.pi * i / 10), zr + 0.007 * math.sin(2 * math.pi * i / 10)) for i in range(10)]
        rs = [[(px + dx, py, pz) for px, py, pz in ring] for dx in (-0.0018, 0.0018)]
        rings.append(loft(f"ring{zr:.2f}", rs, bronze))
    scab = join([body, throat, chape] + rings, "viriato_scabbard")
    export([scab], path)
    gv = np.array([(scab.matrix_world @ x.co) for x in scab.data.vertices])
    return {"triangles": sum(len(p.vertices) - 2 for p in scab.data.polygons), "z_range_m": [round(z0, 3), round(float(-gv[:, 1].max()), 3)]}


# ---- body: shield sling ------------------------------------------------------------------------------------------
def body_arrays(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    co = np.array([ob.matrix_world @ v.co for v in ob.data.vertices])
    bvh = BVHTree.FromObject(ob, dg)
    return co, bvh


def sling_path():
    """Control points (Blender axes) of the sling, snapped onto the body afterwards."""
    return [(-0.115, 0.005, 1.475), (-0.07, -0.105, 1.40), (-0.01, -0.135, 1.29), (0.06, -0.135, 1.17),
            (0.13, -0.115, 1.065), (0.175, -0.06, 1.00), (0.19, 0.02, 0.985), (0.16, 0.09, 1.02),
            (0.08, 0.125, 1.15), (0.0, 0.13, 1.28), (-0.07, 0.115, 1.39), (-0.115, 0.06, 1.46)]


def build_sling(ob, rep):
    co, bvh = body_arrays(ob)
    groups = {vg.index: vg.name.split(":")[-1] for vg in ob.vertex_groups}
    torso = np.array([sum(g.weight for g in v.groups if groups[g.group] in TORSO) >= 0.92 for v in ob.data.vertices])
    tree = cKDTree(co[torso])
    tidx = np.nonzero(torso)[0]
    ctrl = np.array(sling_path())
    # closed Catmull-Rom through the control points, then each sample pushed onto the surface along its normal
    pts = []
    n = len(ctrl)
    for i in range(n):
        p0, p1, p2, p3 = ctrl[(i - 1) % n], ctrl[i], ctrl[(i + 1) % n], ctrl[(i + 2) % n]
        for t in np.linspace(0, 1, 9, endpoint=False):
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    rows = []
    for p in pts:
        hit, nrm, _, _ = bvh.find_nearest(Vector(p))
        # outermost surface along the normal (the goatskin and belt lie over the tunic): cast inward from outside
        out = hit + nrm * 0.06
        h2 = bvh.ray_cast(out, -nrm, 0.12)
        if h2[0] is not None:
            hit, nrm = h2[0], h2[1]
        if not rows or np.linalg.norm(np.array(hit) - rows[-1][0]) > 0.004:  # snapped samples can coincide
            rows.append((np.array(hit), np.array(nrm)))
    m = len(rows)
    width, thick = 0.034, 0.0032
    verts, faces = [], []
    for i, (h, nr) in enumerate(rows):
        tang = rows[(i + 1) % m][0] - rows[i - 1][0]
        tang /= np.linalg.norm(tang)
        side = np.cross(nr, tang)
        side /= np.linalg.norm(side)
        for s in (-1, 1):
            for d in (0.0035, 0.0035 + thick):
                verts.append(tuple(h + nr * d + side * s * width / 2))
    for i in range(m):
        j = (i + 1) % m
        a, b = 4 * i, 4 * j
        faces += [(a + 1, b + 1, b + 3, a + 3), (a, a + 2, b + 2, b), (a, b, b + 1, a + 1), (a + 2, a + 3, b + 3, b + 2)]
    # add to the body: one material, leather swatch, per-vertex weights from the nearest torso vertex
    me = ob.data
    bm_ = bmesh.new()
    bm_.from_mesh(me)
    start = len(bm_.verts)
    inv = ob.matrix_world.inverted()
    nv = [bm_.verts.new(inv @ Vector(p)) for p in verts]
    bm_.verts.ensure_lookup_table()
    uvl = bm_.loops.layers.uv.verify()
    u0, v0, u1, v1 = LEATHER_RECT
    for fi, f in enumerate(faces):
        face = bm_.faces.new([nv[k] for k in f])
        face.smooth = True
        for c, l in zip(((0, 0), (1, 0), (1, 1), (0, 1)), face.loops):
            l[uvl].uv = (u0 + (u1 - u0) * (0.2 + 0.6 * c[0]), v0 + (v1 - v0) * ((fi // 4) % 8 + c[1]) / 9)
    bm_.to_mesh(me)
    bm_.free()
    _, near = tree.query(np.array(verts))
    for k, vi in enumerate(near):
        src = ob.data.vertices[int(tidx[vi])]
        for g in src.groups:
            if g.weight > 0.01:
                ob.vertex_groups[g.group].add([start + k], g.weight, "REPLACE")
    lift = [float(np.dot(np.array(verts[4 * i]) - rows[i][0], rows[i][1])) for i in range(m)]
    rep["sling"] = {"samples": m, "verts": len(verts), "faces": len(faces), "width_m": width, "offset_m": round(min(lift), 4)}
    return rows


# ---- placements --------------------------------------------------------------------------------------------------
def place_caetra(co, rows, caetra_glb, rep):
    """Kit caetra hung on the back by its grip: the grip bar lies along the sling where it crosses the shoulder blades
    (the strap is threaded through it), the face out along the body's normal there. The kit's grip stands 7.3 cm
    behind the board, so the board stands that far off the back; it is pushed further out if any body vertex under it
    (hair and goatskin included) comes nearer than GAP_M to its inner side."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=caetra_glb)
    new = [o for o in bpy.context.scene.objects if o not in before]
    cv = []
    for o in new:
        if o.type == "MESH":
            cv += [tuple(o.matrix_world @ x.co) for x in o.data.vertices]
    for o in new:
        bpy.data.objects.remove(o)
    cv = np.array(cv)
    cg = np.c_[cv[:, 0], cv[:, 2], -cv[:, 1]]  # caetra local, glTF axes: face +Z, grip along X
    hits = np.array([r[0] for r in rows])
    back = [i for i in range(len(rows)) if hits[i, 1] > 0.05]
    i = min(back, key=lambda k: np.linalg.norm(hits[k] - np.array(SHIELD_AT)))
    hit, nrm = hits[i], rows[i][1]
    nrm = nrm + np.array((0.0, 1.0, 0.0))  # between the local surface and straight back
    nrm /= np.linalg.norm(nrm)
    tang = hits[(i + 2) % len(rows)] - hits[i - 2]
    xax = tang - nrm * tang.dot(nrm)
    xax /= np.linalg.norm(xax)
    up = np.cross(nrm, xax)
    if up[2] < 0:  # keep the board's local +Y up
        xax, up = -xax, -up
    R = np.c_[xax, up, nrm]
    grip_back = cg[:, 2].min()  # the grip's inner side, -0.073
    centre = hit + nrm * (0.0035 + 0.0032 + 0.002 - grip_back)
    pts = (co - centre) @ R  # body in the shield frame
    under = np.hypot(pts[:, 0], pts[:, 1]) < 0.285
    cells = {}
    for lx, ly, lz in cg:
        key = (int(math.floor(lx / 0.02)), int(math.floor(ly / 0.02)))
        cells[key] = min(cells.get(key, 9.0), lz)
    gaps = []
    for bx, by, bz in pts[under]:
        key = (int(math.floor(bx / 0.02)), int(math.floor(by / 0.02)))
        inner = min((cells.get((key[0] + a, key[1] + b), 9.0) for a in (-1, 0, 1) for b in (-1, 0, 1)), default=9.0)
        if inner < 9.0:
            gaps.append(inner - bz)
    push = max(0.0, GAP_M - min(gaps))
    centre = centre + nrm * push
    M = Matrix.Identity(4)
    for r in range(3):
        for k in range(3):
            M[r][k] = R[r, k]
        M[r][3] = centre[r]
    tilt = math.degrees(math.asin(-nrm[2]))
    roll = math.degrees(math.atan2(xax[2], -xax[0]))
    rep["caetra_back"] = {"centre_blender": centre.round(4).tolist(), "face_tilt_down_deg": round(tilt, 1),
                          "grip_roll_deg": round(roll, 1), "pushed_out_m": round(push, 4),
                          "min_gap_body_m": round(min(gaps) + push, 4)}
    return M


def place_scabbard(co, rep):
    """At the left hip behind the dagger: mouth by the belt, the blade down and back and a little out from the thigh.
    The hilt then points forward and up, toward the right hand, for the cross draw."""
    axis = np.array((0.16, 0.36, -0.92))  # Blender: tip out, back, down
    axis /= np.linalg.norm(axis)
    side = np.array((-1.0, 0.0, 0.0))  # flats face the thigh; with -X the curved blade (local +Y) lies back, clear of the dagger
    yax = np.cross(axis, side)
    yax /= np.linalg.norm(yax)
    side = np.cross(yax, axis)
    # falcata local (x, y, z) in glTF axes = Blender (x, -z?) : build the frame in glTF directly
    mouth = np.array((0.215, 0.035, 0.985))
    grip = mouth - axis * 0.083  # the falcata's grip origin sits 8.3 cm out of the mouth (guard at z = 0.083)
    Mb = Matrix.Identity(4)
    # local glTF X->side, Y->yax (hook side), Z->axis; expressed in Blender, then converted for the socket
    for i in range(3):
        Mb[i][0], Mb[i][1], Mb[i][2], Mb[i][3] = side[i], yax[i], axis[i], grip[i]
    rel = co - grip
    along = rel @ axis
    radial = np.linalg.norm(rel - np.outer(along, axis), axis=1)
    on = (along > 0.08) & (along < 0.66)
    rep["scabbard"] = {"grip_blender": grip.round(4).tolist(), "axis_blender": axis.round(3).tolist(),
                       "closest_body_to_axis_m": round(float(radial[on].min()), 4)}
    return Mb


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    body_glb, falcata_glb, caetra_glb, out_dir = argv[:4]
    preview = "--preview" in argv
    os.makedirs(out_dir, exist_ok=True)
    rep = {"javelin": JAV}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rep["javelin_built"] = build_javelin(os.path.join(out_dir, "LUS-EQ-005_javelin.glb"))
    clear_scene()
    rep["scabbard_built"] = build_scabbard(falcata_glb, os.path.join(out_dir, "viriato_scabbard.glb"))
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(body_glb))
    bpy.context.scene.render.fps, bpy.context.scene.render.fps_base = 30, 1.0
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    if arm.animation_data:
        arm.animation_data.action = None
    arm.data.pose_position = "REST"
    co_before, _ = body_arrays(ob)
    rows = build_sling(ob, rep)
    co, _ = body_arrays(ob)
    keep = set(bpy.context.scene.objects)
    M_caetra = place_caetra(co, rows, caetra_glb, rep)
    M_scab = place_scabbard(co_before, rep)
    for o in list(bpy.context.scene.objects):
        if o not in keep:
            bpy.data.objects.remove(o)
    sockets = {}
    for key, M, bone in (("caetra_back", M_caetra, "Spine2"), ("scabbard", M_scab, "Hips")):
        # M maps the item's own glTF axes to Blender model space; B2G @ M maps them to glTF model space
        sockets[key] = {"bone": "mixamorig_" + bone, "model_rest_gltf": mat_list(B2G @ M)}
    sockets["falcata_sheathed"] = dict(sockets["scabbard"], note="the falcata's frame when sheathed = the scabbard's")
    with open(os.path.join(out_dir, "viriato_kit_sockets.json"), "w") as f:
        json.dump({"units": "metres", "space": "glTF model space at the T-pose rest", "sockets": sockets, "report": rep}, f, indent=2)
    arm.data.pose_position = "POSE"
    # keep every clip (NLA tracks, as fix_body.py)
    if arm.animation_data is None:
        arm.animation_data_create()
    have = {s.action.name for t in arm.animation_data.nla_tracks for s in t.strips if s.action}
    for act in bpy.data.actions:
        if act.name not in have:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, int(act.frame_range[0]), act)
    arm.animation_data.action = None
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, arm))
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "viriato_v1_kit.glb"), export_format="GLB", use_selection=True,
                              export_animation_mode="NLA_TRACKS", export_apply=False, export_force_sampling=True,
                              export_frame_step=1, export_image_format="AUTO")
    if preview:
        render_preview(out_dir, caetra_glb, falcata_glb, M_caetra, M_scab, arm)
    print("REPORT", json.dumps(rep))


def render_preview(out_dir, caetra_glb, falcata_glb, M_caetra, M_scab, arm):
    arm.data.pose_position = "REST"
    for glb, M in ((caetra_glb, M_caetra), (os.path.join(out_dir, "viriato_scabbard.glb"), M_scab), (falcata_glb, M_scab)):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=glb)
        new = [o for o in bpy.context.scene.objects if o not in before and o.parent is None]
        root = bpy.data.objects.new("root", None)
        bpy.context.scene.collection.objects.link(root)
        for o in new:
            o.parent = root
        # item glTF frame -> Blender: import already converted glTF Y-up to Z-up, so the item local frame in Blender
        # is B2G^-1-conjugated; M holds the frame (x, y, z)_gltf columns expressed in Blender axes
        root.matrix_world = M @ B2G
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.device = "CPU"
    sc.render.resolution_x, sc.render.resolution_y = 640, 900
    world = bpy.data.worlds.new("w")
    world.color = (0.8, 0.8, 0.82)
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.1
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, loc in (("front", (0.0, -3.0, 1.15)), ("back", (0.0, 3.0, 1.15)), ("side", (3.0, 0.0, 1.15)), ("b34", (2.1, 2.1, 1.25))):
        cam.location = loc
        d = Vector((0, 0, 1.15)) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, f"kit_preview_{name}.png")
        bpy.ops.render.render(write_still=True)


main()
