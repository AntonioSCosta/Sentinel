"""Cut garments on the body: torso tube plus a skirt that clears both legs."""

import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import body as B


# ---------------------------------------------------------------------------
# torso rings from the body silhouette
# ---------------------------------------------------------------------------
def torso_rings(body, bvh, z_levels, n_theta, offset, front=0.0, back=0.0):
    """Silhouette rings, with more cloth in front of the chest than behind."""
    rings = []
    for z in z_levels:
        pts = B.ray_profile(bvh, z, n_theta, offset)
        ring = []
        for i, p in enumerate(pts):
            if p is None:
                ring.append([0.0, 0.0])
                continue
            x, y = float(p.x), float(p.y)
            a = 2.0 * math.pi * i / n_theta
            extra = front if y < 0.0 else back
            if extra:
                x += math.cos(a) * extra
                y += math.sin(a) * extra
            ring.append([x, y])
        rings.append(np.array(ring))
    return np.array(rings)


def ellipse_radius(angles, rx, ry):
    c = np.cos(angles)
    s = np.sin(angles)
    return (rx * ry) / np.sqrt((ry * c) ** 2 + (rx * s) ** 2)


def skirt_rings(waist_ring, waist_z, hem_z, hem_rx, hem_ry, rows, flare=0.03,
                folds=0.0):
    """Interpolate the waist silhouette into a hem ellipse that clears both legs."""
    n = len(waist_ring)
    angles = np.linspace(-math.pi / 2.0, 3.0 * math.pi / 2.0, n, endpoint=False)
    base = np.linalg.norm(waist_ring, axis=1)
    hem = ellipse_radius(angles, hem_rx, hem_ry)
    out = []
    for j in range(rows):
        t = (j + 1) / float(rows)
        z = waist_z + (hem_z - waist_z) * t
        r = base * (1.0 - t) + hem * t + flare * t ** 1.6
        if folds:
            r = r + folds * np.sin(angles * 9.0 + 1.3) * t ** 2
        out.append([[float(np.cos(a) * rr), float(np.sin(a) * rr)]
                    for a, rr in zip(angles, r)])
    return np.array(out), np.linspace(waist_z, hem_z, rows)


def build(name, rings, z_levels, close_top=False, smooth=True):
    """Build a tube surface from a ring stack (rows x n_theta x 2)."""
    rows, cols = len(rings), len(rings[0])
    me = bpy.data.meshes.new(name)
    verts = [(float(p[0]), float(p[1]), float(z))
             for row, z in zip(rings, z_levels) for p in row]
    faces = []
    for j in range(rows - 1):
        for i in range(cols):
            a = j * cols + i
            b = j * cols + (i + 1) % cols
            c = (j + 1) * cols + (i + 1) % cols
            d = (j + 1) * cols + i
            faces.append((a, b, c, d))
    if close_top:
        top = rows * cols
        verts.append((0.0, 0.0, float(z_levels[-1])))
        for i in range(cols):
            faces.append((top, i, (i + 1) % cols))
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return ob


def garment(name, body, bvh, top_z, waist_z, hem_z, hem_rx, hem_ry, n_theta,
            offset, front=0.0, back=0.0, rows_up=26, rows_down=30, flare=0.03,
            folds=0.012):
    z_up = np.linspace(top_z, waist_z, rows_up)
    up = torso_rings(body, bvh, z_up, n_theta, offset, front, back)
    waist = up[-1][None, :]
    down, z_down = skirt_rings(waist[0], waist_z, hem_z, hem_rx, hem_ry,
                               rows_down, flare=flare, folds=folds)
    rings = np.concatenate([up[:-1], down], axis=0)
    levels = np.concatenate([z_up[:-1], z_down])
    ob = build(name, rings, levels)
    return ob


# ---------------------------------------------------------------------------
# cloth and pinning
# ---------------------------------------------------------------------------
def pin_rows(obj, rows, cols, n_top, weight=1.0):
    vg = obj.vertex_groups.new(name="pin")
    idx = [i for i in range(min(n_top, rows) * cols)]
    vg.add(idx, weight, 'REPLACE')
    return vg


def cloth(obj, collider, frames=30, quality=5, mass=1.0, bending=10.0,
          pin_group="pin", distance=0.01):
    mesh = obj.modifiers.new("cloth", 'CLOTH')
    coll = obj.modifiers.new("collider", 'COLLISION')
    s = mesh.settings
    s.quality = quality
    s.time_scale = 1.0
    s.mass = mass
    s.air_damping = 1.0
    s.tension_stiffness = 12.0
    s.compression_stiffness = 12.0
    s.shear_stiffness = 6.0
    s.bending_stiffness = bending
    s.vertex_group_mass = pin_group
    s.pin_stiffness = 1.0
    c = coll.settings
    c.thickness_outer = distance
    c.thickness_inner = distance * 0.8
    c.cloth_friction = 6.0
    c.distance_min = 0.004
    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    print("CLOTH", obj.name, frames)


def bulk_mesh(name, centres, radii, sides=6, material=None):
    """Build the rings with one bulk mesh (no per-ring objects)."""
    centres = np.asarray(centres, dtype=np.float64)
    radii = np.asarray(radii, dtype=np.float64)
    n = len(centres)
    ang = np.linspace(0.0, 2.0 * math.pi, sides, endpoint=False)
    verts = np.zeros((n, sides, 3))
    for k, a in enumerate(ang):
        verts[:, k, 0] = centres[:, 0] + radii * math.cos(a)
        verts[:, k, 1] = centres[:, 1] + radii * math.sin(a)
        verts[:, k, 2] = centres[:, 2]
    me = bpy.data.meshes.new(name)
    faces = []
    for j in range(n - 1):
        for i in range(sides):
            a = j * sides + i
            b = j * sides + (i + 1) % sides
            c = (j + 1) * sides + (i + 1) % sides
            d = (j + 1) * sides + i
            faces.append((a, b, c, d))
    me.from_pydata(verts.reshape(-1, 3).tolist(), [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    if material is not None:
        me.materials.append(material)
    return ob
