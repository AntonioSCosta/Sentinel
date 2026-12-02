"""Parametric gear: lathed helmet bowl, curved scutum, straps and blades."""

import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix


def obj_from(name, verts, faces, smooth=True, material=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(float(c) for c in v) for v in verts], [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    if material is not None:
        me.materials.append(material)
    return ob


def lathe(name, profile, n=56, close_bottom=False, close_top=False,
          material=None, offset=(0.0, 0.0, 0.0)):
    """Revolve a (z, radius) profile around Z, bottom to top.
    profile entries are (z_from_bottom, radius_in_world_units)."""
    verts, faces = [], []
    rows = len(profile)
    for z, r in profile:
        for i in range(n):
            a = 2.0 * math.pi * i / n
            verts.append((offset[0] + r * math.cos(a),
                          offset[1] + r * math.sin(a),
                          offset[2] + z))
    for j in range(rows - 1):
        for i in range(n):
            a = j * n + i
            b = j * n + (i + 1) % n
            c = (j + 1) * n + (i + 1) % n
            d = (j + 1) * n + i
            faces.append((a, b, c, d))
    if close_bottom:
        cb = len(verts)
        verts.append((offset[0], offset[1], offset[2]))
        for i in range(n):
            faces.append((cb, (i + 1) % n, i))
    if close_top:
        ct = len(verts)
        verts.append((offset[0], offset[1], offset[2] + profile[-1][0]))
        base = (rows - 1) * n
        for i in range(n):
            faces.append((ct, base + i, base + (i + 1) % n))
    return obj_from(name, verts, faces, material=material)


def box(name, size, loc, rot=(0.0, 0.0, 0.0), material=None, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        m = ob.modifiers.new("bev", 'BEVEL')
        m.width = bevel
        m.segments = 2
    if material is not None:
        ob.data.materials.append(material)
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def curved_panel(name, centre, radius, arc, z_bottom, z_top, rows, cols,
                 material=None, thickness=0.012, taper=None):
    """Section of a vertical cylinder: the scutum's curved face."""
    ang0 = -arc / 2.0
    verts = []
    for j in range(rows + 1):
        t = j / rows
        z = z_bottom + (z_top - z_bottom) * t
        if taper is not None:
            a = arc * taper(t)
        else:
            a = arc
        for i in range(cols + 1):
            s = i / cols
            ang = ang0 + a * s
            r = radius
            verts.append((centre[0] - r * math.cos(ang),
                          centre[1] + r * math.sin(ang),
                          z))
    faces = []
    for j in range(rows):
        for i in range(cols):
            a = j * (cols + 1) + i
            b = a + 1
            c = a + cols + 2
            d = a + cols + 1
            faces.append((a, b, c, d))
    ob = obj_from(name, verts, faces, material=material)
    # give it a real thickness (solidify) so the rim reads
    m = ob.modifiers.new("thick", 'SOLIDIFY')
    m.thickness = thickness
    m.offset = -1.0
    return ob


def cylinder(name, r, z0, z1, loc=(0.0, 0.0, 0.0), n=24, material=None):
    verts, faces = [], []
    for z in (z0, z1):
        for i in range(n):
            a = 2.0 * math.pi * i / n
            verts.append((loc[0] + r * math.cos(a), loc[1] + r * math.sin(a),
                          loc[2] + z))
    for i in range(n):
        faces.append((i, (i + 1) % n, n + (i + 1) % n, n + i))
    faces.append(tuple(range(n - 1, -1, -1)))
    faces.append(tuple(range(n, 2 * n)))
    return obj_from(name, verts, faces, material=material)


def strap(name, a, b, width=0.012, thick=0.004, material=None):
    """Flat strap between two points, facing outwards in X."""
    a = Vector(a)
    b = Vector(b)
    d = b - a
    length = d.length
    if length < 1e-6:
        return None
    mid = (a + b) * 0.5
    rot = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    ob = box(name, (width, thick, length), mid, material=material)
    ob.matrix_world = rot @ Matrix.Translation((0, 0, 0))
    ob.location = mid
    ob.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    return ob


def flared_arc(name, cx, cy, a0, a1, r0, r1, z0, z1, rows, cols,
               material=None, thickness=0.004):
    """Curved plate whose radius and height both change with the row.

    Used for the neck guard and the cheek pieces, which flare away from
    the head instead of following a straight cylinder.
    """
    verts = []
    for j in range(rows + 1):
        t = j / rows
        r = r0 + (r1 - r0) * t
        z = z0 + (z1 - z0) * t
        for i in range(cols + 1):
            s = i / cols
            a = a0 + (a1 - a0) * s
            verts.append((cx + r * math.cos(a), cy + r * math.sin(a), z))
    faces = []
    for j in range(rows):
        for i in range(cols):
            a = j * (cols + 1) + i
            faces.append((a, a + 1, a + cols + 2, a + cols + 1))
    ob = obj_from(name, verts, faces, material=material)
    m = ob.modifiers.new("thick", 'SOLIDIFY')
    m.thickness = thickness
    m.offset = -1.0
    return ob


def band(name, rings, z0, z1, material=None):
    """Wrap a silhouette ring into a belt band of height z1 - z0."""
    n = len(rings)
    verts = []
    for z in (z0, z1):
        for p in rings:
            verts.append((float(p[0]), float(p[1]), z))
    faces = []
    for i in range(n):
        a = i
        b = (i + 1) % n
        faces.append((a, b, n + b, n + a))
    return obj_from(name, verts, faces, material=material)


def mirror_x(ob):
    """Duplicate across the YZ plane, keeping materials."""
    me = ob.data.copy()
    copy = bpy.data.objects.new(ob.name + ".R", me)
    bpy.context.collection.objects.link(copy)
    copy.location = (-ob.location.x, ob.location.y, ob.location.z)
    copy.rotation_euler = (-ob.rotation_euler.x, ob.rotation_euler.y,
                           -ob.rotation_euler.z)
    copy.scale = (-ob.scale.x, ob.scale.y, ob.scale.z)
    return copy


def join(name, objects, material=None):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    if material is not None:
        ob.data.materials.clear()
        ob.data.materials.append(material)
    return ob
