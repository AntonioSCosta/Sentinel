"""Builds the draft ox (LOD0/LOD1), its skeleton and two animation clips, plus the review bench.

  blender -b --factory-startup -P art/blender/roman_logistics/src/draft_build.py -- <out.blend> <texture dir>

The ox is a small Roman-period working ox (withers ~1.31 m, the height the yoke on the cart expects), built from
lofts so the silhouette reads at tactical distance. It carries a 20-bone skeleton (spine, neck, head, tail, three
bones per leg) with distance-weighted skinning, plus «Idle» and «Walk» actions so the shape can be animated later
without re-rigging. Front is +Y in Blender before the export flip (glTF front becomes +Z, like the cart).

Scale: metres. Pivot: ground, centre of the footprint between the hooves.
"""
import math
import os
import struct
import sys
import zlib

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils import noise as mnoise

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT_BLEND = ARGS[0]
TEXDIR = ARGS[1]
os.makedirs(TEXDIR, exist_ok=True)
os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)

S = 1024
MARGIN = 6
HIDE = (0, 512, 512, 512)
HIDE_LIGHT = (512, 512, 512, 512)
HORN = (0, 0, 512, 512)
HOOF = (512, 0, 512, 512)


def tile_rect(t):
    x, y, w, h = t
    return ((x + MARGIN) / S, (y + MARGIN) / S, (w - 2 * MARGIN) / S, (h - 2 * MARGIN) / S)


TILES = {'hide': tile_rect(HIDE), 'hide_light': tile_rect(HIDE_LIGHT), 'horn': tile_rect(HORN), 'hoof': tile_rect(HOOF)}


def grid(w, h):
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    return np.meshgrid(u, v)


def pnoise(u, v, freqs, seed):
    rng = np.random.default_rng(seed)
    out = np.zeros_like(u)
    amp, total = 1.0, 0.0
    for f in freqs:
        for _ in range(3):
            fu, fv = rng.integers(1, f + 1, 2)
            out += amp * np.cos(2 * np.pi * (fu * u + fv * v) + rng.uniform(0, 2 * np.pi))
            total += amp
        amp *= 0.55
    return out / total


# --------------------------------------------------------------------------------------------- textures
def hide_tile(w, h):
    u, v = grid(w, h)
    # short hair strokes: stretched noise plus a directional comb
    comb = np.sin(2 * np.pi * (34 * v + 0.35 * pnoise(u, v, [3, 7], 3))) * (0.4 + 0.6 * pnoise(u, v, [2, 6], 6))
    hair = pnoise(u, v, [6, 18, 40], 4)
    mottle = pnoise(u, v, [2, 5], 5)
    base = np.array([0.250, 0.150, 0.090])
    dark = np.array([0.145, 0.082, 0.050])
    tone = 0.92 + 0.07 * hair + 0.025 * comb + 0.10 * mottle
    col = base[None, None, :] * tone[..., None]
    col = col * (1 - 0.35 * np.clip(0.35 - hair, 0, 1)[..., None]) + dark[None, None, :] * 0.0
    # lighter brow and flank patches stay subtle; the muzzle uses the pale tile
    col = np.clip(col + dark[None, None, :] * np.clip(-hair * 0.6, 0, 1)[..., None], 0, 1)
    hgt = 0.5 + 0.10 * comb + 0.18 * hair
    return col, np.clip(hgt, 0, 1)


def hide_light_tile(w, h):
    u, v = grid(w, h)
    hair = pnoise(u, v, [6, 18, 40], 7)
    mottle = pnoise(u, v, [2, 6], 8)
    base = np.array([0.48, 0.40, 0.32])
    tone = 0.94 + 0.10 * hair + 0.08 * mottle
    col = base[None, None, :] * tone[..., None]
    hgt = 0.5 + 0.16 * hair
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def horn_tile(w, h):
    u, v = grid(w, h)
    rings = np.sin(2 * np.pi * (26 * v + 0.4 * pnoise(u, v, [3, 9], 11)))
    grain = pnoise(u, v, [8, 24], 12)
    base = np.array([0.52, 0.47, 0.38])
    tip = np.array([0.24, 0.21, 0.17])
    col = base[None, None, :] * (0.95 + 0.05 * rings + 0.04 * grain)[..., None]
    col = col * (1 - 0.45 * np.clip(v - 0.45, 0, 1)[..., None]) + tip[None, None, :] * (0.45 * np.clip(v - 0.45, 0, 1)[..., None])
    hgt = 0.5 + 0.12 * rings + 0.05 * grain
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def hoof_tile(w, h):
    u, v = grid(w, h)
    crack = np.abs(pnoise(u, v, [4, 10, 22], 14))
    base = np.array([0.115, 0.105, 0.098])
    col = base[None, None, :] * (1.0 + 0.25 * crack)[..., None]
    hgt = 0.5 + 0.2 * pnoise(u, v, [6, 14], 15)
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def write_png(path, rgb):
    h, w, _ = rgb.shape
    data = (np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    raw = b''.join(b'\x00' + data[y].tobytes() for y in range(h - 1, -1, -1))

    def chunk(tag, data):
        c = tag + data
        return struct.pack('>I', len(data)) + c + struct.pack('>I', zlib.crc32(c) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    open(path, 'wb').write(png)


def compose_atlas():
    color = np.zeros((S, S, 3), dtype=float)
    height = np.zeros((S, S), dtype=float)
    for rect, fn in ((HIDE, hide_tile), (HIDE_LIGHT, hide_light_tile), (HORN, horn_tile), (HOOF, hoof_tile)):
        x, y, w, h = rect
        c, hg = fn(w, h)
        color[y:y + h, x:x + w] = c
        height[y:y + h, x:x + w] = hg
    normal = np.zeros((S, S, 3), dtype=float)
    gy, gx = np.gradient(height * 2.0)
    strength = 3.0
    nx, ny = -gx * strength, -gy * strength
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal[..., 0] = nx / ln * 0.5 + 0.5
    normal[..., 1] = ny / ln * 0.5 + 0.5
    normal[..., 2] = nz / ln * 0.5 + 0.5
    write_png(os.path.join(TEXDIR, 'draft_atlas_color.png'), color)
    write_png(os.path.join(TEXDIR, 'draft_atlas_normal.png'), normal)
    print('atlas written')


# --------------------------------------------------------------------------------------------- scene helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    return scene


def collection(name):
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


EXP = None
MAT = None


def material_atlas(color_path, normal_path):
    mat = bpy.data.materials.new('M_logistica_atlas')
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 0.82
    bsdf.inputs['Specular IOR Level'].default_value = 0.5
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(color_path)
    tex.image.colorspace_settings.name = 'sRGB'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    ntex = nt.nodes.new('ShaderNodeTexImage')
    ntex.image = bpy.data.images.load(normal_path)
    ntex.image.colorspace_settings.name = 'Non-Color'
    nmap = nt.nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 0.7
    nt.links.new(ntex.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def tile_uv(tile, u, v):
    x0, y0, w, h = tile
    return (x0 + (u - math.floor(u)) * w, y0 + (v - math.floor(v)) * h)


def normalise_uvs(ob):
    layers = ob.data.uv_layers
    if not layers:
        layers.new(name='UVMap')
        return
    layers[0].name = 'UVMap'
    for extra in list(layers)[1:]:
        layers.remove(extra)


def shade(ob, smooth=True, split=True):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    if smooth:
        for f in bm.faces:
            f.smooth = True
        sharp = []
        if split:
            for e in bm.edges:
                if len(e.link_faces) == 2:
                    try:
                        if e.calc_face_angle(0.0) > math.radians(72):
                            sharp.append(e)
                    except ValueError:
                        pass
        if sharp:
            bmesh.ops.split_edges(bm, edges=sharp)
    else:
        for f in bm.faces:
            f.smooth = False
    bm.to_mesh(me)
    bm.free()


def finish(name, bm, smooth=True, split=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    EXP.objects.link(ob)
    ob.data.materials.append(MAT)
    shade(ob, smooth, split)
    normalise_uvs(ob)
    return ob


def loft(name, sections, segs, tile, tex=1.6, cap_start=True, cap_end=True, smooth=True):
    """Section = (y, centre z, half width, half height); rings are ellipses in the XZ plane."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    rings = []
    for (y, cz, hw, hh) in sections:
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            ring.append(bm.verts.new((hw * math.cos(a), y, cz + hh * math.sin(a))))
        rings.append(ring)

    def uv(f, us, vs):
        for loop, u, v in zip(f.loops, us, vs):
            loop[uvl].uv = tile_uv(tile, u * tex, v * tex)

    total = 0.0
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        for i in range(segs):
            f = bm.faces.new((A[i], A[(i + 1) % segs], B[(i + 1) % segs], B[i]))
            u0, u1 = i / segs, (i + 1) / segs
            uv(f, [u0, u1, u1, u0], [sections[j][0], sections[j][0], sections[j + 1][0], sections[j + 1][0]])
    for ring, cap in ((rings[0], cap_start), (rings[-1], cap_end)):
        if not cap:
            continue
        f = bm.faces.new(ring[::-1] if cap is True else ring)
        c = (0.5, 0.5)
        for loop in f.loops:
            loop[uvl].uv = tile_uv(tile, c[0], c[1])
    return finish(name, bm, smooth)


def limb(name, points, radii, sides, tile, tex=2.0, smooth=True):
    """Tapered tube along a polyline (legs, horns, tail)."""
    pts = [Vector(p) for p in points]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    rings = []
    for idx, p in enumerate(pts):
        if idx == 0:
            d = (pts[1] - pts[0]).normalized()
        elif idx == len(pts) - 1:
            d = (pts[-1] - pts[-2]).normalized()
        else:
            d = (pts[idx + 1] - pts[idx - 1]).normalized()
        ref = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
        n1 = d.cross(ref).normalized()
        n2 = d.cross(n1).normalized()
        r = radii[idx]
        rings.append([bm.verts.new(p + n1 * (r * math.cos(2 * math.pi * i / sides))
                                     + n2 * (r * math.sin(2 * math.pi * i / sides))) for i in range(sides)])
    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        for i in range(sides):
            f = bm.faces.new((A[i], A[(i + 1) % sides], B[(i + 1) % sides], B[i]))
            u0, u1 = i / sides, (i + 1) / sides
            vs = [j / len(pts), j / len(pts), (j + 1) / len(pts), (j + 1) / len(pts)]
            for loop, u, v in zip(f.loops, [u0, u1, u1, u0], vs):
                loop[uvl].uv = tile_uv(tile, u * tex, v * tex)
    for ring, cap in ((rings[0], True), (rings[-1], False)):
        if cap:
            f = bm.faces.new(ring[::-1])
            for loop in f.loops:
                loop[uvl].uv = tile_uv(tile, 0.5, 0.5)
    return finish(name, bm, smooth)


def cube(name, size, loc=(0, 0, 0), rot=(0, 0, 0), tile=None, tex=2.0, smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = (Matrix.Translation(Vector(loc)) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
         @ Matrix.Diagonal(Vector((*size, 1.0))))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uvl].uv = tile_uv(tile or TILES['hide'], co.x * tex, co.z * tex)
    return finish(name, bm, smooth)


# --------------------------------------------------------------------------------------------- the ox
BODY = [
    (-0.86, 1.085, 0.150, 0.130),
    (-0.76, 1.045, 0.265, 0.245),
    (-0.50, 0.995, 0.320, 0.315),
    (-0.12, 0.985, 0.335, 0.355),
    (0.20, 0.995, 0.320, 0.345),
    (0.40, 1.040, 0.280, 0.300),
    (0.54, 1.090, 0.215, 0.240),
]

NECK = [
    (0.52, 1.100, 0.205, 0.195),
    (0.64, 1.150, 0.195, 0.185),
    (0.76, 1.190, 0.170, 0.165),
    (0.86, 1.200, 0.150, 0.150),
]

HEAD = [
    (0.85, 1.240, 0.148, 0.160),
    (0.96, 1.255, 0.142, 0.165),
    (1.07, 1.235, 0.115, 0.130),
    (1.17, 1.210, 0.092, 0.098),
    (1.25, 1.190, 0.080, 0.074),
]

LEGS = {
    'fl': {'pts': [(0.210, 0.40, 1.060), (0.210, 0.38, 0.800), (0.210, 0.42, 0.520), (0.210, 0.40, 0.090)],
           'r': [0.125, 0.100, 0.062, 0.050]},
    'fr': {'pts': [(-0.210, 0.40, 1.060), (-0.210, 0.38, 0.800), (-0.210, 0.42, 0.520), (-0.210, 0.40, 0.090)],
           'r': [0.125, 0.100, 0.062, 0.050]},
    'hl': {'pts': [(0.225, -0.66, 1.060), (0.235, -0.58, 0.820), (0.225, -0.745, 0.540), (0.225, -0.680, 0.090)],
           'r': [0.135, 0.105, 0.060, 0.048]},
    'hr': {'pts': [(-0.225, -0.66, 1.060), (-0.235, -0.58, 0.820), (-0.225, -0.745, 0.540), (-0.225, -0.680, 0.090)],
           'r': [0.135, 0.105, 0.060, 0.048]},
}


def build_ox(lod):
    seg_body = 24 if lod == 0 else 12
    seg_neck = 16 if lod == 0 else 8
    seg_head = 16 if lod == 0 else 8
    sides = 14 if lod == 0 else 7
    parts = [loft(f'ox{lod}_body', BODY, seg_body, TILES['hide'], tex=1.4),
             loft(f'ox{lod}_neck', NECK, seg_neck, TILES['hide'], tex=1.6)]
    # the head carries the dark hide; only the muzzle and jaw use the pale tile
    parts.append(loft(f'ox{lod}_head', HEAD, seg_head, TILES['hide'], tex=2.2))
    # jaw and cheek, a bovine wedge under the head (kept inside the head's silhouette: the pale tile only shows as a
    # narrow chin line, not as a plate across the muzzle)
    parts.append(loft(f'ox{lod}_jaw', [(0.92, 1.165, 0.098, 0.070), (1.05, 1.145, 0.086, 0.062),
                                       (1.16, 1.128, 0.062, 0.048)], 10 if lod == 0 else 6,
                      TILES['hide'], tex=2.6))
    # ears
    for sx, side in ((1, 'l'), (-1, 'r')):
        parts.append(limb(f'ox{lod}_ear_{side}',
                          [(sx * 0.115, 0.930, 1.355), (sx * 0.175, 0.890, 1.375), (sx * 0.205, 0.850, 1.360)],
                          [0.032, 0.040, 0.014], 8 if lod == 0 else 5, TILES['hide'], tex=3.0))
    # horns: short, thick, curving up and out
    for sx, side in ((1, 'l'), (-1, 'r')):
        parts.append(limb(f'ox{lod}_horn_{side}',
                          [(sx * 0.105, 0.985, 1.380), (sx * 0.165, 0.970, 1.430),
                           (sx * 0.215, 0.930, 1.470), (sx * 0.235, 0.895, 1.490)],
                          [0.042, 0.034, 0.021, 0.008], 12 if lod == 0 else 7, TILES['horn'], tex=2.2))
    # eyes
    for sx, side in ((1, 'l'), (-1, 'r')):
        parts.append(cube(f'ox{lod}_eye_{side}', (0.024, 0.030, 0.024),
                          loc=(sx * 0.120, 1.000, 1.285), tile=TILES['hoof'], tex=6.0, smooth=True))
    # dewlap under the throat
    parts.append(loft(f'ox{lod}_dewlap', [(0.55, 0.980, 0.085, 0.110), (0.68, 1.030, 0.070, 0.090),
                                          (0.82, 1.075, 0.050, 0.060)], 10 if lod == 0 else 6,
                      TILES['hide'], tex=2.4))
    # legs and cloven hooves
    for key, leg in LEGS.items():
        parts.append(limb(f'ox{lod}_leg_{key}', leg['pts'], leg['r'], sides, TILES['hide'], tex=1.8))
        hx, hy = leg['pts'][-1][0], leg['pts'][-1][1]
        # cloven hoof: two toes that overlap the bottom of the leg, so the joint reads as one limb
        for toe in (-1, 1):
            parts.append(cube(f'ox{lod}_hoof_{key}{toe}', (0.058, 0.132, 0.140),
                              loc=(hx + toe * 0.030, hy + 0.010, 0.070), tile=TILES['hoof'], tex=4.0,
                              smooth=False))
    # tail with a switch
    parts.append(limb(f'ox{lod}_tail', [(0, -0.855, 1.120), (0, -0.925, 0.980), (0, -0.955, 0.810),
                                       (0, -0.955, 0.690)], [0.044, 0.030, 0.022, 0.018],
                      8 if lod == 0 else 5, TILES['hide'], tex=3.0))
    parts.append(loft(f'ox{lod}_switch', [(-0.955, 0.680, 0.032, 0.060), (-0.960, 0.590, 0.040, 0.075)],
                      8 if lod == 0 else 5, TILES['hide'], tex=3.0))
    return parts


BONES = [
    ('root', (0, 0.2, 0.02), (0, 0.2, 0.35), None),
    ('pelvis', (0, -0.62, 0.98), (0, -0.16, 0.99), 'root'),
    ('spine', (0, -0.16, 0.99), (0, 0.30, 1.02), 'pelvis'),
    ('chest', (0, 0.30, 1.02), (0, 0.52, 1.10), 'spine'),
    ('neck', (0, 0.52, 1.10), (0, 0.86, 1.20), 'chest'),
    ('head', (0, 0.86, 1.20), (0, 1.25, 1.19), 'neck'),
    ('tail1', (0, -0.855, 1.10), (0, -0.935, 0.90), 'pelvis'),
    ('tail2', (0, -0.935, 0.90), (0, -0.955, 0.62), 'tail1'),
    ('leg_fl_upper', (0.210, 0.40, 1.06), (0.210, 0.38, 0.80), 'chest'),
    ('leg_fl_lower', (0.210, 0.38, 0.80), (0.210, 0.42, 0.52), 'leg_fl_upper'),
    ('leg_fl_foot', (0.210, 0.42, 0.52), (0.210, 0.40, 0.05), 'leg_fl_lower'),
    ('leg_fr_upper', (-0.210, 0.40, 1.06), (-0.210, 0.38, 0.80), 'chest'),
    ('leg_fr_lower', (-0.210, 0.38, 0.80), (-0.210, 0.42, 0.52), 'leg_fr_upper'),
    ('leg_fr_foot', (-0.210, 0.42, 0.52), (-0.210, 0.40, 0.05), 'leg_fr_lower'),
    ('leg_hl_upper', (0.225, -0.66, 1.06), (0.235, -0.58, 0.82), 'pelvis'),
    ('leg_hl_lower', (0.235, -0.58, 0.82), (0.225, -0.745, 0.54), 'leg_hl_upper'),
    ('leg_hl_foot', (0.225, -0.745, 0.54), (0.225, -0.68, 0.05), 'leg_hl_lower'),
    ('leg_hr_upper', (-0.225, -0.66, 1.06), (-0.235, -0.58, 0.82), 'pelvis'),
    ('leg_hr_lower', (-0.235, -0.58, 0.82), (-0.225, -0.745, 0.54), 'leg_hr_upper'),
    ('leg_hr_foot', (-0.225, -0.745, 0.54), (-0.225, -0.68, 0.05), 'leg_hr_lower'),
]


def dist_to_segment(p, a, b):
    ab = b - a
    t = 0.0 if ab.length_squared == 0 else max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def armature():
    global BONES
    data = bpy.data.armatures.new('ox_rig')
    arm = bpy.data.objects.new('ox_rig', data)
    EXP.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    flip = Matrix.Rotation(math.pi, 4, 'Z')
    for name, head, tail, parent in BONES:
        b = data.edit_bones.new(name)
        b.head = flip @ Vector(head)
        b.tail = flip @ Vector(tail)
        if parent:
            b.parent = data.edit_bones[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def skin(mesh, arm):
    for name, _, _, _ in BONES:
        if name not in mesh.vertex_groups:
            mesh.vertex_groups.new(name=name)
    segs = [(name, Vector(h), Vector(t)) for name, h, t, _ in BONES]
    for v in mesh.data.vertices:
        ds = sorted(((dist_to_segment(v.co, h, t), name) for name, h, t in segs), key=lambda x: x[0])[:3]
        inv = [(1.0 / (d + 0.045) ** 4, name) for d, name in ds]
        total = sum(w for w, _ in inv)
        for w, name in inv:
            if w / total > 0.002:
                mesh.vertex_groups[name].add([v.index], w / total, 'REPLACE')
    mesh.parent = arm
    mod = mesh.modifiers.new('Armature', 'ARMATURE')
    mod.object = arm


def key_bone(arm, name, frame, rot=None, loc=None):
    pb = arm.pose.bones[name]
    pb.rotation_mode = 'XYZ'
    if rot is not None:
        pb.rotation_euler = Euler(rot, 'XYZ')
        pb.keyframe_insert('rotation_euler', frame=frame)
    if loc is not None:
        pb.location = Vector(loc)
        pb.keyframe_insert('location', frame=frame)


def make_actions(arm):
    scene = bpy.context.scene
    scene.render.fps = 24
    arm.animation_data_create()

    def action(name, length, frames):
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        for frame, cb in frames:
            cb(frame)
        act.frame_range  # touch
        return act

    # idle: slow breathing, head sway, tail swish
    def idle(frame):
        phase = {1: 0.0, 24: 1.0, 48: 0.0}
        t = phase[frame]
        key_bone(arm, 'head', frame, rot=(0.03 * t, 0.0, 0.05 * t))
        key_bone(arm, 'neck', frame, rot=(-0.02 * t, 0.0, 0.04 * t))
        key_bone(arm, 'tail1', frame, rot=(0.0, 0.0, 0.18 * t))
        key_bone(arm, 'tail2', frame, rot=(0.0, 0.0, 0.12 * t))
        key_bone(arm, 'chest', frame, rot=(0.012 * t, 0, 0))
        key_bone(arm, 'spine', frame, rot=(0.010 * t, 0, 0))

    action('Idle', 48, [(f, idle) for f in (1, 24, 48)])

    # walk: four-beat, each leg 25% out of phase, body bobbing twice per cycle
    phases = {'leg_fl': 0.0, 'leg_hr': 0.25, 'leg_fr': 0.5, 'leg_hl': 0.75}
    LEN = 32

    def walk(frame):
        t = (frame - 1) / LEN
        for leg, ph in phases.items():
            a = 2 * math.pi * (t + ph)
            swing = 0.34 * math.sin(a)
            knee = 0.22 * max(0.0, math.sin(a + 0.9))
            key_bone(arm, f'{leg}_upper', frame, rot=(swing, 0, 0))
            key_bone(arm, f'{leg}_lower', frame, rot=(-knee, 0, 0))
            key_bone(arm, f'{leg}_foot', frame, rot=(0.12 * math.sin(a + 1.9), 0, 0))
        bob = 0.012 * math.cos(4 * math.pi * t)
        key_bone(arm, 'root', frame, loc=(0, 0, bob))
        key_bone(arm, 'chest', frame, rot=(0.02 * math.sin(4 * math.pi * t), 0, 0))
        key_bone(arm, 'neck', frame, rot=(0.03 * math.sin(2 * math.pi * t), 0, 0))
        key_bone(arm, 'head', frame, rot=(0.04 * math.sin(2 * math.pi * t + 0.8), 0, 0.03 * math.sin(2 * math.pi * t)))
        key_bone(arm, 'tail1', frame, rot=(0, 0, 0.12 * math.sin(2 * math.pi * t)))

    frames = list(range(1, LEN + 1, 2)) + [LEN + 1]
    action('Walk', LEN, [(f, walk) for f in frames])
    arm.animation_data.action = None


def build():
    global EXP, MAT
    scene = reset()
    EXP = collection('export')
    compose_atlas()
    MAT = material_atlas(os.path.join(TEXDIR, 'draft_atlas_color.png'), os.path.join(TEXDIR, 'draft_atlas_normal.png'))

    # glTF maps Blender +Y to -Z; the ox is built with its head towards +Y and turned here, meshes and skeleton
    # together, so the exported front is +Z like the cart.
    flip = Matrix.Rotation(math.pi, 4, 'Z')
    for lod in (0, 1):
        ob = join(build_ox(lod), f'log_ox_LOD{lod}')
        ob.name = f'log_ox_LOD{lod}'
        ob.data.transform(flip)
        ob.data.update()

    arm = armature()
    for lod in (0, 1):
        skin(bpy.data.objects[f'log_ox_LOD{lod}'], arm)

    make_actions(arm)

    for ob in sorted(EXP.objects, key=lambda o: o.name):
        if ob.type == 'MESH':
            ob.data.calc_loop_triangles()
            print(f'TRIS {ob.name:24s} {len(ob.data.loop_triangles):5d} verts {len(ob.data.vertices):5d}')
    print('bones', len(arm.data.bones), 'actions', [a.name for a in bpy.data.actions])
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)
    print('saved', OUT_BLEND)


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    normalise_uvs(ob)
    if ob.data.has_custom_normals:
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except (RuntimeError, AttributeError):
            pass
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return ob


build()
