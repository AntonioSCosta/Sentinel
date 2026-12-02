"""Body utilities for the Tribola legionary.

The figure is the CC0 Blender Studio realistic male base mesh.  All the
garments are fitted to its measured surface, so nothing here invents
anatomy: it only reads what the scan-based mesh already has.
"""

import math
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def evaluated_bvh(obj):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(obj, deps)


def world_verts(obj, evaluated=True):
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    if evaluated:
        ev = obj.evaluated_get(deps)
        me = ev.to_mesh()
    else:
        ev = None
        me = obj.data
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    co = (np.hstack([co, np.ones((len(co), 1))]) @ mw.T)[:, :3]
    if ev is not None:
        ev.to_mesh_clear()
    return co


def armless_copy(obj, cut_x=0.235, cut_z=0.60, name="BodyCut"):
    """Evaluated body without the arms.

    Garments are cut and collide on the torso only, so the hanging arms
    cannot inflate the belt line or produce a random hip cut.
    """
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    nv = len(me.vertices)
    co = np.empty(nv * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    nf = len(me.polygons)
    fstart = np.empty(nf, dtype=np.int32)
    ftot = np.empty(nf, dtype=np.int32)
    me.polygons.foreach_get("loop_start", fstart)
    me.polygons.foreach_get("loop_total", ftot)
    loops = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", loops)
    mw = np.array(obj.matrix_world)
    co_w = (np.hstack([co, np.ones((nv, 1))]) @ mw.T)[:, :3]
    keep = np.ones(nf, dtype=bool)
    for fi in range(nf):
        s, t = int(fstart[fi]), int(ftot[fi])
        c = co_w[loops[s:s + t]].mean(axis=0)
        if abs(c[0]) > cut_x and c[2] > cut_z:
            keep[fi] = False
    used = np.zeros(nv, dtype=bool)
    for fi in range(nf):
        if keep[fi]:
            s, t = int(fstart[fi]), int(ftot[fi])
            used[loops[s:s + t]] = True
    remap = -np.ones(nv, dtype=np.int32)
    remap[used] = np.arange(int(used.sum()))
    out_faces = []
    for fi in range(nf):
        if not keep[fi]:
            continue
        s, t = int(fstart[fi]), int(ftot[fi])
        out_faces.append(tuple(int(remap[v]) for v in loops[s:s + t]))
    me2 = bpy.data.meshes.new(name)
    me2.from_pydata(co_w[used].tolist(), [], out_faces)
    me2.update()
    ob = bpy.data.objects.new(name, me2)
    bpy.context.collection.objects.link(ob)
    ev.to_mesh_clear()
    return ob


def slice_stats(obj, z, half=0.004):
    """X/Y extent of the body in a thin horizontal slice."""
    v = world_verts(obj)
    m = (np.abs(v[:, 2] - z) < half)
    if not m.any():
        return None
    s = v[m]
    return s[:, 0].min(), s[:, 0].max(), s[:, 1].min(), s[:, 1].max()


def ray_profile(bvh, z, n_theta, offset):
    """Silhouette of the body at height z, pushed outwards by `offset`.

    Rays start on the vertical axis and march outwards, so the result is
    the outer contour of the torso/hips at that height.  `z` must stay
    below the armpits (arms are separate volumes above that).
    """
    pts, norms = [], []
    origin = Vector((0.0, 0.0, z))
    for i in range(n_theta):
        a = 2.0 * math.pi * i / n_theta
        d = Vector((math.cos(a), math.sin(a), 0.0))
        hit, normal, face, dist = bvh.ray_cast(origin, d, 1.0)
        if hit is None:
            pts.append(None)
            continue
        n = normal.normalized()
        pts.append(hit + n * offset)
        norms.append(n)
    return pts


def make_grid_mesh(name, rows, cols, closed_v=True):
    """Quad grid mesh with placeholder coordinates; returns object and grid."""
    verts = [(0.0, 0.0, 0.0)] * (rows * cols)
    faces = []
    for j in range(rows - 1):
        for i in range(cols if closed_v else cols - 1):
            a = j * cols + i
            b = j * cols + (i + 1) % cols
            c = (j + 1) * cols + (i + 1) % cols
            d = (j + 1) * cols + i
            faces.append((a, b, c, d))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def write_grid(obj, coords):
    """coords: (rows, cols, 3) -> mesh vertices, rows from bottom to top."""
    rows, cols = coords.shape[0], coords.shape[1]
    obj.data.vertices.foreach_set("co", coords.reshape(-1).astype(np.float32))
    obj.data.update()
    return rows, cols


def add_uv_grid(obj, rows, cols):
    uv = obj.data.uv_layers.new(name="GridUV")
    data = np.zeros((rows * cols, 2), dtype=np.float32)
    for j in range(rows):
        for i in range(cols):
            data[j * cols + i] = (i / (cols - 1), j / (rows - 1))
    uv.data.foreach_set("uv", data.reshape(-1))
    return uv


def smoothstep(a, b, x):
    t = np.clip((x - a) / max(b - a, 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def piecewise(values, z):
    """Linear interpolation of (z, value) pairs."""
    zs = [p[0] for p in values]
    vs = [p[1] for p in values]
    return float(np.interp(z, zs, vs))


def offset_duplicate(obj, name, offset, min_z=None, max_z=None, max_abs_x=None,
                     keep_mask=None):
    """Copy of the body mesh, moved outwards along vertex normals.

    Used for the mail shoulders/yoke, where a parametric tube cannot follow
    the shoulder line.  Faces outside the requested band are dropped.
    """
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()

    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    nor = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", nor)
    nor = nor.reshape(-1, 3).astype(np.float64)

    mw = np.array(obj.matrix_world)
    co_w = (np.hstack([co, np.ones((len(co), 1))]) @ mw.T)[:, :3]
    normal_mat = mw[:3, :3]
    nor_w = nor @ normal_mat.T
    nor_w /= np.maximum(np.linalg.norm(nor_w, axis=1, keepdims=True), 1e-9)

    new = co_w + nor_w * offset

    nfaces = len(me.polygons)
    fstart = np.empty(nfaces, dtype=np.int32)
    ftot = np.empty(nfaces, dtype=np.int32)
    me.polygons.foreach_get("loop_start", fstart)
    me.polygons.foreach_get("loop_total", ftot)
    loops = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", loops)

    centers = np.array([[sum(loops[s:s + t]) / t for s, t in zip(fstart, ftot)]], dtype=object)
    keep = np.ones(nfaces, dtype=bool)
    for fi in range(nfaces):
        s, t = int(fstart[fi]), int(ftot[fi])
        idx = loops[s:s + t]
        c = new[idx].mean(axis=0)
        if min_z is not None and c[2] < min_z:
            keep[fi] = False
        elif max_z is not None and c[2] > max_z:
            keep[fi] = False
        elif max_abs_x is not None and abs(c[0]) > max_abs_x:
            keep[fi] = False
        elif keep_mask is not None and not keep_mask(c):
            keep[fi] = False

    used = np.zeros(len(new), dtype=bool)
    for fi in range(nfaces):
        if keep[fi]:
            s, t = int(fstart[fi]), int(ftot[fi])
            used[loops[s:s + t]] = True
    remap = -np.ones(len(new), dtype=np.int32)
    remap[used] = np.arange(used.sum())

    out_verts = new[used]
    out_faces = []
    for fi in range(nfaces):
        if not keep[fi]:
            continue
        s, t = int(fstart[fi]), int(ftot[fi])
        out_faces.append(tuple(int(remap[v]) for v in loops[s:s + t]))

    me2 = bpy.data.meshes.new(name)
    me2.from_pydata([tuple(v) for v in out_verts], [], out_faces)
    me2.update()
    ob = bpy.data.objects.new(name, me2)
    bpy.context.collection.objects.link(ob)
    ev.to_mesh_clear()
    # keep smooth shading and real normals
    me2.polygons.foreach_set("use_smooth", [True] * len(me2.polygons))
    return ob
