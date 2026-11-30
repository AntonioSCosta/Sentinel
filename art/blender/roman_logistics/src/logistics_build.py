"""Builds art/blender/roman_logistics/roman_logistics.blend: the Roman logistics set (2nd c. BCE Iberia).

This is the record of how the pieces were made, not the export step. Once built, the .blend is the source and is
edited in Blender; the game-ready GLBs are produced by export_logistics.py + tools/logistics-postprocess.mjs.

Units: 1 unit = 1 m. Blender Z up, cart front towards +Y (glTF +Z). Pivot: centre of the footprint at ground level
(z = 0); the wheel asset pivots at the hub centre so it can be spun.

Design references (see README.md for the full note):
  - two-wheeled plaustrum, plank bed on two longitudinal beams, low side boards, iron-tyred spoked wheels;
  - wheel Ø 0.92 m, track 1.26 m, bed 1.95 x 1.12 m, drawbar 2.3 m with a yoke for a two-animal team;
  - cargo kept near the documented 250-300 kg of a two-mule cart: 3 grain sacks, 3 Dressel 1A amphorae, 1 crate.

Run:  blender -b --factory-startup -P logistics_build.py -- <out.blend> <texture dir>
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
OUT_BLEND, TEXDIR = ARGS[0], ARGS[1]
os.makedirs(TEXDIR, exist_ok=True)

S = 1024                     # atlas size (px)
MARGIN = 6                   # px kept clear around every tile
WOOD = (0, 512, 512, 512)
CLAY = (512, 512, 512, 512)
LINEN = (0, 0, 341, 512)
ROPE = (341, 0, 341, 512)
IRON = (682, 0, 342, 512)


# ============================================================================================== texture atlas
def tile_rect(t):
    x, y, w, h = t
    return ((x + MARGIN) / S, (y + MARGIN) / S, (w - 2 * MARGIN) / S, (h - 2 * MARGIN) / S)


TILES = {'wood': tile_rect(WOOD), 'clay': tile_rect(CLAY), 'linen': tile_rect(LINEN),
         'rope': tile_rect(ROPE), 'iron': tile_rect(IRON)}


def pnoise(u, v, freqs, seed):
    """Periodic value noise: every term has an integer frequency, so u and v wrap seamlessly."""
    rng = np.random.default_rng(seed)
    out = np.zeros_like(u)
    amp, total = 1.0, 0.0
    for f in freqs:
        for _ in range(3):
            fu, fv = rng.integers(1, f + 1, 2)
            out += amp * np.cos(2 * np.pi * (fu * u + fv * v) + rng.uniform(0, 2 * np.pi))
        total += 3 * amp
        amp *= 0.55
    return out / total


def grid(w, h):
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    return np.meshgrid(u, v)


def wood_tile(w, h):
    """Oak boards: fine, low-contrast grain along u, a little silvering and a few dry cracks."""
    u, v = grid(w, h)
    warp = pnoise(u, v, [3, 7], 11)
    grain = np.sin(2 * np.pi * (108 * v + 2.4 * warp))
    fine = np.sin(2 * np.pi * (260 * v + 9 * warp + 3.0 * pnoise(u, v, [9, 24], 12)))
    weather = pnoise(u, v, [2, 5], 13)
    base = np.array([0.355, 0.258, 0.168])
    tone = 0.90 + 0.045 * grain + 0.040 * weather - 0.025 * np.clip(fine, 0, 1)
    grey = np.clip(pnoise(u, v, [4, 9], 14) * 1.5 - 0.60, 0, 1) * 0.16
    crack = (np.sin(2 * np.pi * (233 * v + 21 * warp)) > 0.994).astype(float) * 0.10
    col = base[None, None, :] * tone[..., None]
    col = col * (1 - grey[..., None]) + np.array([0.43, 0.39, 0.33])[None, None, :] * grey[..., None]
    col -= crack[..., None]
    hgt = 0.5 + 0.05 * grain + 0.03 * fine - 0.2 * crack
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def clay_tile(w, h):
    u, v = grid(w, h)
    rings = np.sin(2 * np.pi * (34 * v + 0.35 * pnoise(u, v, [3, 8], 21))) * (0.45 + 0.55 * pnoise(u, v, [2, 5], 24))
    mottle = pnoise(u, v, [2, 6, 14], 22)
    slip = np.clip(pnoise(u, v, [3, 9], 23) * 1.4 + 0.15, 0, 1)
    speck = (np.sin(2 * np.pi * (137 * u + 191 * v)) * np.sin(2 * np.pi * (79 * u + 61 * v)) > 0.93).astype(float)
    fire = np.array([0.545, 0.175, 0.070])
    pale = np.array([0.660, 0.375, 0.215])
    col = fire[None, None, :] * (0.92 + 0.035 * rings + 0.075 * mottle)[..., None]
    col = col * (1 - 0.35 * slip[..., None]) + pale[None, None, :] * (0.35 * slip)[..., None]
    col -= (0.10 * speck)[..., None]
    hgt = 0.5 + 0.07 * rings + 0.06 * mottle - 0.2 * speck
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def linen_tile(w, h):
    u, v = grid(w, h)
    n = 86
    warp = 0.5 + 0.5 * np.cos(2 * np.pi * n * u)
    weft = 0.5 + 0.5 * np.cos(2 * np.pi * n * v)
    weave = np.where((np.floor(u * n) + np.floor(v * n)) % 2 == 0, warp, weft)
    slub = pnoise(u, v, [5, 13, 31], 31)
    dirt = np.clip(pnoise(u, v, [2, 4], 32) * 1.5 - 0.25, 0, 1)
    base = np.array([0.735, 0.700, 0.610])
    tone = 0.94 + 0.10 * weave + 0.04 * slub - 0.12 * dirt
    col = base[None, None, :] * tone[..., None]
    # mended patches: slightly darker, coarser squares
    patch = ((np.floor(u * 5) == 2) & (np.floor(v * 7) == 5)).astype(float)
    col = col * (1 - 0.10 * patch[..., None])
    hgt = 0.45 + 0.4 * weave + 0.05 * slub
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def rope_tile(w, h):
    u, v = grid(w, h)
    twist = np.sin(2 * np.pi * (7 * u + 4 * v + 0.25 * pnoise(u, v, [3, 7], 41)))
    fibre = np.sin(2 * np.pi * (58 * u + 9 * v + 3 * pnoise(u, v, [8, 21], 42)))
    base = np.array([0.50, 0.40, 0.235])
    tone = 0.80 + 0.16 * twist + 0.08 * fibre
    col = base[None, None, :] * tone[..., None]
    hgt = 0.5 + 0.35 * twist + 0.12 * fibre
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def iron_tile(w, h):
    u, v = grid(w, h)
    rust = np.clip(pnoise(u, v, [2, 5, 11], 51) * 1.8 - 0.30, 0, 1)
    hammer = np.sin(2 * np.pi * (26 * u + 7 * v + 0.6 * pnoise(u, v, [4, 13], 52)))
    pit = (np.sin(2 * np.pi * (163 * u + 97 * v)) * np.sin(2 * np.pi * (59 * u + 127 * v)) > 0.92).astype(float)
    base = np.array([0.115, 0.112, 0.105])
    col = base[None, None, :] * (0.85 + 0.18 * hammer)[..., None]
    col = col * (1 - rust[..., None]) + np.array([0.30, 0.145, 0.065])[None, None, :] * rust[..., None]
    col -= (0.05 * pit)[..., None]
    hgt = 0.5 + 0.12 * hammer + 0.18 * rust - 0.3 * pit
    return np.clip(col, 0, 1), np.clip(hgt, 0, 1)


def compose_atlas():
    generators = {'wood': (WOOD, wood_tile), 'clay': (CLAY, clay_tile), 'linen': (LINEN, linen_tile),
                  'rope': (ROPE, rope_tile), 'iron': (IRON, iron_tile)}
    color = np.zeros((S, S, 3))
    height = np.full((S, S), 0.5)
    for name, (rect, fn) in generators.items():
        x, y, w, h = rect
        c, hh = fn(w, h)
        color[y:y + h, x:x + w] = c
        height[y:y + h, x:x + w] = hh
        # bleed the tile edge outwards so mip levels do not drag the neighbouring tile in
        color[y:y + h, max(0, x - MARGIN):x] = c[:, :1]
        color[y:y + h, x + w:x + w + MARGIN] = c[:, -1:]
    normal = normal_map(height)
    save_png(os.path.join(TEXDIR, 'atlas_color.png'), (color * 255).astype(np.uint8))
    save_png(os.path.join(TEXDIR, 'atlas_normal.png'), normal)
    return os.path.join(TEXDIR, 'atlas_color.png'), os.path.join(TEXDIR, 'atlas_normal.png')


def normal_map(height, strength=2.2):
    dx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    dy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx, ny, nz = -dx * strength, -dy * strength, np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / length, ny / length, nz / length], axis=-1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b''.join(b'\x00' + rgb[h - 1 - y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)

    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(raw, 6))
           + chunk(b'IEND', b''))
    with open(path, 'wb') as fh:
        fh.write(png)


# ============================================================================================== scene helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 800
    scene.render.film_transparent = False
    return scene


def collection(name, parent=None):
    col = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(col)
    return col


def material_atlas(color_path, normal_path):
    mat = bpy.data.materials.new('M_logistica_atlas')
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(color_path)
    tex.image.colorspace_settings.name = 'sRGB'
    tex.interpolation = 'Linear'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    ntex = nt.nodes.new('ShaderNodeTexImage')
    ntex.image = bpy.data.images.load(normal_path)
    ntex.image.colorspace_settings.name = 'Non-Color'
    nmap = nt.nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 0.9
    nt.links.new(ntex.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    bsdf.inputs['Roughness'].default_value = 0.74
    bsdf.inputs['Specular IOR Level'].default_value = 0.5
    return mat


MAT = None
EXP = None


def tile_uv(tile, u, v):
    x0, y0, w, h = tile
    return (x0 + (u - math.floor(u)) * w, y0 + (v - math.floor(v)) * h)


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


def normalise_uvs(ob):
    """Keep exactly one UV layer named 'UVMap' on every part.

    uv_box() lets bmesh create the layer, which Blender 5.3 names 'Float2', while the lathes name theirs 'UVMap'.
    object.join() merges layers by name, so a mismatch silently zeroes the UVs of every part using the other name
    (that was why sacks and amphorae sampled the atlas corner and rendered in the wrong colour).
    """
    layers = ob.data.uv_layers
    if not layers:
        layers.new(name='UVMap')
        return
    layers[0].name = 'UVMap'
    for extra in list(layers)[1:]:
        layers.remove(extra)


def shade(ob, smooth, split=True):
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
                        if e.calc_face_angle(0.0) > math.radians(75):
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


def transform(bm, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    m = (Matrix.Translation(Vector(loc)) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
         @ Matrix.Diagonal(Vector((*scale, 1.0))))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    bm.normal_update()


def uv_box(bm, tile, grain='y', tex=1.8):
    uvl = bm.loops.layers.uv.verify()
    ga = {'x': 0, 'y': 1, 'z': 2}[grain]
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        if ax == ga:
            axes = [i for i in range(3) if i != ga]
        else:
            axes = [ga, [i for i in range(3) if i != ga and i != ax][0]]
        for loop in f.loops:
            co = loop.vert.co
            loop[uvl].uv = tile_uv(tile, co[axes[0]] * tex, co[axes[1]] * tex)


def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), tile=None, grain='y', tex=1.8, smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    transform(bm, loc, rot, size)
    uv_box(bm, tile or TILES['wood'], grain, tex)
    return finish(name, bm, smooth)


def beam(name, p0, p1, w0, h0, w1=None, h1=None, tile=None, grain=None, tex=1.8, up=(0, 0, 1)):
    """Tapered rectangular beam between two points; grain runs along the beam."""
    w1 = w0 if w1 is None else w1
    h1 = h0 if h1 is None else h1
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    length = d.length
    bm = bmesh.new()
    def quad(z, w, h, y):
        return [bm.verts.new((-w / 2, y, -h / 2)), bm.verts.new((w / 2, y, -h / 2)),
                bm.verts.new((w / 2, y, h / 2)), bm.verts.new((-w / 2, y, h / 2))]
    a = quad(0, w0, h0, 0.0)
    b = quad(0, w1, h1, length)
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    for i in range(4):
        bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    uvl = bm.loops.layers.uv.new('UVMap')
    tile = tile or TILES['wood']
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uvl].uv = tile_uv(tile, co.y * tex, (co.z + co.x) * tex)
    rotm = d.normalized().to_track_quat('Y', 'Z').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(p0) @ rotm, verts=bm.verts)
    return finish(name, bm, True)


def lathe(name, profile, segs, tile, loc=(0, 0, 0), rot=(0, 0, 0), vscale=1.0, cap_top=True,
          cap_bottom=False, smooth=True, wobble=0.0, seed=0):
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    rings = []
    for (r, z) in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
            continue
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            rr = r * (1 + wobble * mnoise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, z * 3 + seed))))
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), z)))
        rings.append(ring)
    zmin = profile[0][1]

    def set_uv(f, us, vs):
        for loop, u, v in zip(f.loops, us, vs):
            loop[uvl].uv = tile_uv(tile, u, v)

    for j in range(len(rings) - 1):
        A, B = rings[j], rings[j + 1]
        if len(A) == 1:
            for i in range(segs):
                f = bm.faces.new((A[0], B[(i + 1) % segs], B[i]))
                set_uv(f, [i / segs, (i + 1) / segs, i / segs], [profile[j][1] * vscale] * 3)
        elif len(B) == 1:
            for i in range(segs):
                f = bm.faces.new((A[i], A[(i + 1) % segs], B[0]))
                set_uv(f, [i / segs, (i + 1) / segs, i / segs], [profile[j][1] * vscale] * 3)
        else:
            for i in range(segs):
                f = bm.faces.new((A[i], A[(i + 1) % segs], B[(i + 1) % segs], B[i]))
                u0, u1 = i / segs, (i + 1) / segs
                set_uv(f, [u0, u1, u1, u0],
                       [profile[j][1] * vscale, profile[j][1] * vscale,
                        profile[j + 1][1] * vscale, profile[j + 1][1] * vscale])
    def cap(ring, z, invert):
        f = bm.faces.new(ring[::-1] if invert else ring)
        cx, cy = TILES['clay'][0] + 0.5 * TILES['clay'][2], TILES['clay'][1] + 0.5 * TILES['clay'][3]
        for i, loop in enumerate(f.loops):
            a = 2 * math.pi * i / segs
            loop[uvl].uv = (cx + 0.02 * math.cos(a), cy + 0.02 * math.sin(a))
    if cap_bottom and len(rings[0]) > 1:
        cap(rings[0], profile[0][1], True)
    if cap_top and len(rings[-1]) > 1:
        cap(rings[-1], profile[-1][1], False)
    transform(bm, loc, rot)
    return finish(name, bm, smooth, split=False)


def ring_x(name, r_in, r_out, x_half, segs, tile, loc=(0, 0, 0), tex=1.8, smooth=True):
    """Annulus with a rectangular cross-section, axis along X (tyres, felloe, nave bands)."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    sec = [(r_in, -x_half), (r_out, -x_half), (r_out, x_half), (r_in, x_half)]
    grid_v = []
    for i in range(segs):
        # start at the bottom so a vertex always sits on the ground, whatever the segment count
        a = -math.pi / 2 + 2 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        grid_v.append([bm.verts.new((x, r * ca, r * sa)) for (r, x) in sec])
    for i in range(segs):
        A, B = grid_v[i], grid_v[(i + 1) % segs]
        for k in range(4):
            f = bm.faces.new((A[k], B[k], B[(k + 1) % 4], A[(k + 1) % 4]))
            for loop, (u, v) in zip(f.loops, [(i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)]):
                loop[uvl].uv = tile_uv(tile, u / segs * 4.0, v * 0.25 + 0.1)
    transform(bm, loc)
    return finish(name, bm, smooth)


def tube(name, points, radius, sides, tile, tex=2.0, smooth=True, caps=True):
    pts = [Vector(p) for p in points]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    frames = []
    prev_n = Vector((0, 0, 1))
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        n = prev_n - t * prev_n.dot(t)
        if n.length < 1e-5:
            n = t.orthogonal()
        n.normalize()
        prev_n = n
        b = t.cross(n)
        frames.append((p, n, b))
    rings = []
    for i, (p, n, b) in enumerate(frames):
        rings.append([bm.verts.new(p + n * (radius * math.cos(2 * math.pi * k / sides))
                                   + b * (radius * math.sin(2 * math.pi * k / sides))) for k in range(sides)])
    for i in range(len(rings) - 1):
        for k in range(sides):
            f = bm.faces.new((rings[i][k], rings[i][(k + 1) % sides],
                              rings[i + 1][(k + 1) % sides], rings[i + 1][k]))
            for loop, (u, v) in zip(f.loops, [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]):
                loop[uvl].uv = tile_uv(tile, u * tex, v / sides)
    if caps:
        for ring in (rings[0][::-1], rings[-1]):
            f = bm.faces.new(ring)
            for loop in f.loops:
                loop[uvl].uv = tile_uv(tile, 0.5, 0.5)
    return finish(name, bm, smooth, split=False)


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
    # Joining leaves custom split normals from the merged parts, and any part without them ends up shaded
    # with a zero normal (black under the BSDF although the geometry is correct). Clear the layer so every
    # face is shaded from its own normals and the sharp edges split in shade().
    if ob.data.has_custom_normals:
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except (RuntimeError, AttributeError) as err:
            print('could not clear custom normals on', name, err)
    # Rebuild the corner normals after the merge. Without this, parts of a joined mesh can keep a zero
    # vertex normal and render black under the BSDF even though their geometry and UVs are correct.
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return ob


# ============================================================================================== assets
def wheel(lod, origin=(0, 0, 0), tag='wheel'):
    """Spoked iron-tyred wheel. Pivot at the hub centre, axle along X."""
    segs = 16 if lod == 0 else 10
    parts = []
    R = 0.455
    if lod == 0:
        parts.append(ring_x(f'{tag}_tyre', 0.447, 0.462, 0.030, segs, TILES['iron'], tex=2.2))
        parts.append(ring_x(f'{tag}_felloe', 0.394, 0.449, 0.043, segs, TILES['wood'], tex=2.0))
        for i in range(8):
            a = 2 * math.pi * i / 8 + 0.19
            rm = (0.085 + 0.398) / 2
            parts.append(box(f'{tag}_spoke{i}', (0.048, 0.315, 0.042),
                             loc=(0, rm * math.cos(a), rm * math.sin(a)), rot=(a, 0, 0),
                             grain='y', tex=3.0, smooth=False))
        parts.append(lathe(f'{tag}_hub', [(0, -0.105), (0.070, -0.105), (0.088, -0.080),
                                          (0.088, 0.080), (0.070, 0.105), (0, 0.105)],
                           8, TILES['wood'], rot=(0, math.pi / 2, 0), cap_top=False, smooth=True))

    else:
        parts.append(ring_x(f'{tag}_tyre', 0.440, 0.462, 0.032, segs, TILES['iron'], tex=2.2))
        parts.append(ring_x(f'{tag}_felloe', 0.386, 0.444, 0.044, segs, TILES['wood'], tex=2.0))
        for i in range(6):
            a = 2 * math.pi * i / 6 + 0.19
            rm = 0.235
            parts.append(box(f'{tag}_spoke{i}', (0.046, 0.30, 0.040),
                             loc=(0, rm * math.cos(a), rm * math.sin(a)), rot=(a, 0, 0),
                             grain='y', tex=3.0, smooth=False))
        parts.append(lathe(f'{tag}_hub', [(0, -0.10), (0.085, -0.10), (0.085, 0.10), (0, 0.10)],
                           8, TILES['wood'], rot=(0, math.pi / 2, 0), cap_top=False, smooth=True))
    # bake the hub position into the meshes (everything stays at the object origin)
    m = Matrix.Translation(origin)
    for p in parts:
        p.data.transform(m)
    return parts


def sack(lod, loc=(0, 0, 0), tag='sack', rot_z=0.0):
    segs = 8 if lod == 0 else 6
    profile = [(0.0, 0.0), (0.150, 0.008), (0.202, 0.040), (0.208, 0.150), (0.205, 0.300),
               (0.170, 0.440), (0.100, 0.510), (0.052, 0.548), (0.060, 0.575), (0.0, 0.596)]
    if lod == 1:
        profile = [(0.0, 0.0), (0.16, 0.03), (0.196, 0.17), (0.17, 0.33), (0.08, 0.47),
                   (0.052, 0.55), (0.0, 0.58)]
    ob = lathe(f'{tag}', profile, segs, TILES['linen'], vscale=1.5, wobble=0.035 if lod == 0 else 0.0,
               seed=3.0)
    # lay the sack on its side (axis along Y), settle it on the ground, then wrinkle it like cloth
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    transform(bm, rot=(math.radians(-90), 0, math.radians(rot_z)), scale=(1.0, 1.0, 0.70))
    bm.normal_update()
    zmin = min(v.co.z for v in bm.verts)
    bmesh.ops.translate(bm, vec=Vector((0, 0, -zmin)), verts=bm.verts)
    if lod == 0:
        for v in bm.verts:
            n = v.normal.copy()
            v.co += n * (0.013 * mnoise.noise(v.co * 8.0) + 0.005 * mnoise.noise(v.co * 24.0))
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def amphora(lod, loc=(0, 0, 0), tag='amphora', rot_z=0.0, axis='z'):
    """Dressel 1A: fusiform body, solid spike, long neck, two ribbon handles (~1.02 m tall)."""
    segs = 9 if lod == 0 else 6
    profile = [(0.018, 0.0), (0.050, 0.100), (0.098, 0.220), (0.133, 0.400), (0.136, 0.560),
               (0.115, 0.700), (0.072, 0.800), (0.056, 0.860), (0.054, 0.965), (0.072, 0.995),
               (0.060, 1.010)]
    # the spike tip is closed: an open profile makes the normal recalculation ambiguous
    # and the hull would render inside-out
    if lod == 1:
        profile = [(0.03, 0.0), (0.10, 0.19), (0.149, 0.50), (0.11, 0.76), (0.058, 0.86),
                   (0.058, 0.99), (0.070, 1.02)]
    parts = [lathe(tag, profile, segs, TILES['clay'], vscale=1.0, cap_top=True, cap_bottom=True)]
    if lod == 0:
        for side in (-1, 1):
            pts = [(side * 0.060, 0, 0.972), (side * 0.110, 0, 0.900),
                   (side * 0.094, 0, 0.830), (side * 0.068, 0, 0.808)]
            parts.append(tube(f'{tag}_handle{side}', pts, 0.022, 3, TILES['clay'], tex=2.0, caps=False))
    body = join(parts, tag)
    m = Matrix.Rotation(math.radians(rot_z), 4, 'Z')
    if axis == 'x':
        m = Matrix.Rotation(math.radians(90), 4, 'Y') @ m
        body.data.transform(m)
        xs = [v.co.x for v in body.data.vertices]
        zs = [v.co.z for v in body.data.vertices]
        body.data.transform(Matrix.Translation((-(max(xs) + min(xs)) / 2, 0, -min(zs))))
    else:
        body.data.transform(m)
    body.data.transform(Matrix.Translation(loc))
    return body


def crate(lod, loc=(0, 0, 0), tag='crate'):
    w, d, h = 0.52, 0.36, 0.28
    parts = []
    if lod == 0:
        parts.append(box(f'{tag}_body', (w, d, h), loc=(0, 0, h / 2), grain='x', tex=2.4))
        for sx in (-1, 1):
            for sy in (-1, 1):
                parts.append(box(f'{tag}_batten{sx}{sy}', (0.045, 0.045, h + 0.012),
                                 loc=(sx * (w / 2 - 0.015), sy * (d / 2 - 0.015), h / 2),
                                 grain='z', tex=3.0))
        for sx in (-1, 1):
            parts.append(box(f'{tag}_strap{sx}', (0.020, d + 0.012, 0.030),
                             loc=(sx * 0.13, 0, h - 0.035), grain='y', tex=3.0))
    else:
        parts.append(box(f'{tag}_body', (w, d, h), loc=(0, 0, h / 2), grain='x', tex=2.4))
    m = Matrix.Translation(loc)
    for p in parts:
        p.data.transform(m)
    return parts


def rope_coil(lod, loc=(0, 0, 0), tag='rope', rot=(0, math.pi / 2, 0)):
    major, minor = 0.165, 0.026
    nmaj = 12 if lod == 0 else 8
    nmin = 5 if lod == 0 else 3
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    rows = []
    turns = 2.15
    for i in range(nmaj + 1):
        a = 2 * math.pi * turns * i / nmaj
        c = Vector((major * math.cos(a), major * math.sin(a) * 0.94, 0.030 * math.sin(a * 2)))
        t = Vector((-math.sin(a), math.cos(a) * 0.94, 0)).normalized()
        n = Vector((math.cos(a), math.sin(a) * 0.94, 0)).normalized()
        b = t.cross(n).normalized()
        row = []
        for k in range(nmin):
            ang = 2 * math.pi * k / nmin
            row.append(bm.verts.new(c + n * (minor * math.cos(ang)) + b * (minor * 0.82 * math.sin(ang))))
        rows.append((row, i / nmaj * turns))
    for i in range(len(rows) - 1):
        A, B = rows[i][0], rows[i + 1][0]
        for k in range(nmin):
            f = bm.faces.new((A[k], A[(k + 1) % nmin], B[(k + 1) % nmin], B[k]))
            for loop, (u, v) in zip(f.loops, [(rows[i][1], k), (rows[i][1], k + 1),
                                              (rows[i + 1][1], k + 1), (rows[i + 1][1], k)]):
                loop[uvl].uv = tile_uv(TILES['rope'], u * 2.2, v / nmin)
    for row, _ in (rows[0], rows[-1]):
        f = bm.faces.new(row)
        for loop in f.loops:
            loop[uvl].uv = tile_uv(TILES['rope'], 0.5, 0.5)
    transform(bm, loc, rot)
    return finish(tag, bm, True)


# ============================================================================================== cart
BED_Z = 0.800
TRACK = 1.26


def chassis(lod):
    parts = []
    if lod == 0:
        for i in range(4):
            x = -0.4125 + i * 0.275
            parts.append(box(f'plank{i}', (0.262, 1.90, 0.045), loc=(x, 0, BED_Z - 0.023),
                             grain='y', tex=2.0))
        for sx in (-1, 1):
            parts.append(box(f'beam{sx}', (0.095, 2.02, 0.105), loc=(sx * 0.50, 0, 0.722),
                             grain='y', tex=1.7))
        for y in (-0.86, 0.0, 0.86):
            parts.append(box(f'cross{y}', (1.05, 0.085, 0.080), loc=(0, y, 0.725), grain='x', tex=1.9))
        for sx in (-1, 1):
            parts.append(box(f'standard{sx}', (0.10, 0.15, 0.33), loc=(sx * 0.42, 0, 0.585),
                             grain='z', tex=2.2))
        # side boards, tilted out a touch, on three stakes, with a top rail
        for sx in (-1, 1):
            for row, zc in ((0, 0.845), (1, 1.005)):
                parts.append(box(f'side{sx}{row}', (0.034, 1.90, 0.150), loc=(sx * 0.556, 0, zc),
                                 rot=(0, math.radians(-4 * sx), 0), grain='y', tex=1.9))
            for y in (-0.78, 0.78):
                parts.append(box(f'stake{sx}{y}', (0.050, 0.072, 0.370),
                                 loc=(sx * 0.575, y, 0.930), grain='z', tex=2.8))
            parts.append(box(f'rail{sx}', (0.065, 1.905, 0.058), loc=(sx * 0.582, 0, 1.088),
                             grain='y', tex=2.2))
        parts.append(box('headboard', (1.05, 0.035, 0.235), loc=(0, 0.945, 0.895), grain='x', tex=2.0))
        # iron corner straps
        for sx in (-1, 1):
            parts.append(box(f'strap{sx}', (0.012, 0.075, 0.115),
                             loc=(sx * 0.577, 0.82, 0.985), grain='z', tex=3.4))
        # rear prop, stowed under the bed
        parts.append(beam('prop', (0.0, -0.88, 0.720), (0.0, -1.38, 0.590), 0.055, 0.055, 0.045, 0.045,
                          tex=2.4))
    else:
        parts.append(box('bed', (1.10, 1.92, 0.05), loc=(0, 0, BED_Z - 0.025), grain='y', tex=2.0))
        for sx in (-1, 1):
            parts.append(box(f'beam{sx}', (0.095, 2.02, 0.10), loc=(sx * 0.50, 0, 0.722), grain='y'))
            parts.append(box(f'side{sx}', (0.04, 1.90, 0.36), loc=(sx * 0.565, 0, 0.985), grain='y'))
        parts.append(box('headboard', (1.05, 0.04, 0.22), loc=(0, 0.945, 0.90), grain='x'))
    # axle and its fittings
    parts.append(lathe('axle', [(0, -0.675), (0.050, -0.675), (0.050, 0.675), (0, 0.675)],
                       10 if lod == 0 else 6, TILES['wood'], loc=(0, 0, 0.462),
                       rot=(0, math.pi / 2, 0), cap_top=False))
    # drawbar: rises from the bed and stops at the yoke's rear face (overlapping the box makes Cycles
    # shadow the whole yoke, so the two meet instead of intersecting)
    parts.append(beam('drawbar', (0, 0.80, 0.640), (0, 2.975, 0.897), 0.105, 0.115, 0.075, 0.085,
                      tex=1.5))
    parts.append(box('drawbar_shoe', (0.115, 0.10, 0.10), loc=(0, 0.84, 0.635), grain='y', tex=2.4))
    # The cart is shown unhitched: the yoke belongs to the animal team, which is out of scope for this delivery.
    return parts


def build_cart(lod):
    """The cart body keeps its movable parts as child nodes, so a consumer can spin the wheels by distance
    travelled and show the load in any state without shipping one model per state:

      wheel_L / wheel_R   pivot at the hub centre (geometry centred on the node origin)
      cargo_sack_1..3 / cargo_amphora_1..3 / cargo_crate / cargo_rope
    """
    body = join(chassis(lod), f'log_cart_LOD{lod}')
    # wheels are built at their own origin and placed by the node transform, not baked into the body
    for sx, side in ((-1, 'L'), (1, 'R')):
        w = join(wheel(lod, origin=(0, 0, 0), tag=f'cw{lod}{side}'), f'cw{lod}{side}')
        w.name = f'wheel_{side}_L{lod}'
        w.location = (sx * TRACK / 2, 0, 0.462)
        w.parent = body

    cargo = [(sack(lod, loc=(-0.255, -0.32, BED_Z), tag='sackL', rot_z=0.0), 'cargo_sack_1'),
             (sack(lod, loc=(0.255, -0.30, BED_Z), tag='sackR', rot_z=0.0), 'cargo_sack_2'),
             (sack(lod, loc=(0.0, -0.34, BED_Z + 0.200), tag='sackT', rot_z=math.pi), 'cargo_sack_3')]
    # amphorae travel lying across the bed, nested in the load and held by the lashing
    for i, (y, z, flip) in enumerate(((0.66, BED_Z + 0.148, 0.0), (0.34, BED_Z + 0.148, math.pi),
                                     (0.50, BED_Z + 0.410, 0.0))):
        cargo.append((amphora(lod, loc=(0, y, z), tag=f'amph{i}', rot_z=flip, axis='x'),
                      f'cargo_amphora_{i + 1}'))
    cargo.append((join(crate(lod, loc=(0, -0.76, BED_Z), tag='crate'), f'crate{lod}'), 'cargo_crate'))
    if lod == 0:
        cargo.append((rope_coil(lod, loc=(-0.650, -0.55, 0.895), tag='rope'), 'cargo_rope'))
    for ob, name in cargo:
        ob.name = f'{name}_L{lod}'
        ob.parent = body
    return body


def yoke(lod):
    """Wooden neck yoke for a pair of oxen, with its pivot on the coupling ring where the cart's drawbar meets it.

    The beam lies across X at 0.35 above the pivot; the two bows hang around the oxen's necks. Distances from the
    pivot are documented in assets/roman-logistics/manifest.json so the hitch transforms stay in one place.
    """
    # the beam rides 0.45 above the coupling ring, which is where the oxen's necks sit (1.35 m with the cart's pole
    # tip at 0.897 m)
    parts = [box('yoke_beam', (1.78, 0.085, 0.115), loc=(0, 0, 0.508), grain='x', tex=2.0)]
    for sx in (-1, 1):
        parts.append(box(f'yoke_band{sx}', (0.055, 0.095, 0.125), loc=(sx * 0.80, 0, 0.508),
                         tile=TILES['iron'], grain='x', tex=3.0))
        parts.append(box(f'yoke_end{sx}', (0.09, 0.075, 0.10), loc=(sx * 0.89, 0, 0.505),
                         grain='x', tex=2.4))
    # the bows: an arc of ash over each neck, pinned into the beam
    for sx in (-1, 1):
        x = sx * 0.52
        pts = [(x, -0.150, 0.470), (x, -0.215, 0.330), (x, -0.190, 0.150), (x, 0.0, 0.070),
               (x, 0.190, 0.150), (x, 0.215, 0.330), (x, 0.150, 0.470)]
        parts.append(tube(f'yoke_bow{sx}', pts, 0.023, 6 if lod == 0 else 4, TILES['wood'], tex=2.6))
    # iron link down to the cart's drawbar and its coupling ring
    parts.append(box('yoke_link', (0.05, 0.05, 0.40), loc=(0, 0, 0.25), tile=TILES['iron'], grain='z', tex=3.2))
    parts.append(box('yoke_collar', (0.11, 0.11, 0.045), loc=(0, 0, 0.445), tile=TILES['iron'], grain='y', tex=3.2))
    ring = ring_x('yoke_ring', 0.038, 0.055, 0.014, 12 if lod == 0 else 8, TILES['iron'], tex=3.4)
    ring.data.transform(Matrix.Rotation(math.pi / 2, 4, 'Z'))
    return join(parts + [ring], f'log_yoke_LOD{lod}')


# ============================================================================================== bench + save
def bench(scene):
    col = collection('bench')
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = 'bench_ground'
    mat = bpy.data.materials.new('M_bench_ground')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (0.21, 0.19, 0.155, 1)
    bsdf.inputs['Roughness'].default_value = 0.92
    ground.data.materials.append(mat)
    for ob in [ground]:
        for c in list(ob.users_collection):
            c.objects.unlink(ob)
        col.objects.link(ob)
    world = bpy.data.worlds.new('bench_world')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.58, 0.64, 0.72, 1)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.95
    scene.world = world
    sun = bpy.data.lights.new('bench_sun', 'SUN')
    sun.energy = 2.9
    sun.angle = math.radians(2.0)
    sun.color = (1.0, 0.965, 0.92)
    so = bpy.data.objects.new('bench_sun', sun)
    # the light travels towards the far side, so the camera side of the cart is the lit one
    so.rotation_euler = Vector((0.52, 0.52, -0.68)).to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(so)
    area = bpy.data.lights.new('bench_fill', 'AREA')
    area.energy = 420
    area.size = 5.0
    ao = bpy.data.objects.new('bench_fill', area)
    ao.location = (-3.2, 2.6, 3.4)
    ao.rotation_euler = Euler((math.radians(52), 0, math.radians(52)))
    col.objects.link(ao)
    rim = bpy.data.lights.new('bench_rim', 'AREA')
    rim.energy = 170
    rim.size = 3.0
    rim.color = (0.80, 0.88, 1.0)
    ro = bpy.data.objects.new('bench_rim', rim)
    ro.location = (2.6, -1.4, 3.2)
    ro.rotation_euler = Euler((math.radians(48), 0, math.radians(-128)))
    col.objects.link(ro)
    try:
        scene.view_settings.look = 'AgX - Medium High Contrast'
    except TypeError:
        pass
    for name, loc, lens, look in (
            ('cam_distant', (-5.45, -5.50, 3.15), 52, (0, -0.85, 0.80)),
            ('cam_medium', (-3.30, -3.35, 2.05), 55, (0, -0.35, 1.00)),
            ('cam_close', (-2.05, -2.05, 1.90), 50, (0, -0.18, 1.02))):
        cam = bpy.data.cameras.new(name)
        cam.lens = lens
        co = bpy.data.objects.new(name, cam)
        co.location = loc
        co.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        col.objects.link(co)
    scene.camera = bpy.data.objects['cam_distant']


def main():
    global MAT, EXP
    scene = reset()
    EXP = collection('export')
    color, normal = compose_atlas()
    MAT = material_atlas(color, normal)

    # --- standalone reusable pieces (pivot at ground centre unless noted) ---
    for lod in (0, 1):
        wheel(lod, origin=(0, 0, 0.462), tag=f'w{lod}')
    join([o for o in EXP.objects if o.name.startswith('w0')], 'log_wheel_LOD0')
    join([o for o in EXP.objects if o.name.startswith('w1')], 'log_wheel_LOD1')
    # the wheel's pivot is the hub centre, as documented
    for n in ('log_wheel_LOD0', 'log_wheel_LOD1'):
        ob = bpy.data.objects[n]
        ob.data.transform(Matrix.Translation((0, 0, -0.462)))
        ob.location = (0, 0, 0)

    for lod in (0, 1):
        s = sack(lod, loc=(0, 0, 0), tag=f's{lod}')
        s.name = f'log_sack_grain_LOD{lod}'
        a = amphora(lod, loc=(0, 0, 0), tag=f'a{lod}')
        a.name = f'log_amphora_dressel1_LOD{lod}'
    for lod in (0, 1):
        c = join(crate(lod, loc=(0, 0, 0), tag=f'c{lod}'), f'log_crate_LOD{lod}')
        r = rope_coil(lod, loc=(0, 0, 0), tag=f'r{lod}')
        r.name = f'log_rope_coil_LOD{lod}'

    # --- the loaded cart and the draft yoke ---
    for lod in (0, 1):
        ob = build_cart(lod)
        ob.location = (0, 0, 0)
        yoke(lod)

    # glTF maps Blender +Y to -Z, so the pieces are turned 180° to keep the project convention
    # (front +Z in glTF = -Y in Blender, as on the strategic map).
    flip = Matrix.Rotation(math.pi, 4, 'Z')
    for ob in EXP.objects:
        ob.data.transform(flip)
        ob.data.update()

    bench(scene)
    # report triangle counts
    for ob in sorted(EXP.objects, key=lambda o: o.name):
        ob.data.calc_loop_triangles()
        print(f'TRIS {ob.name:28s} {len(ob.data.loop_triangles):5d} verts {len(ob.data.vertices):5d}')
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)
    print('saved', OUT_BLEND)


main()
