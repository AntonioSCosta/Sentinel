"""Texture-space helpers for the Viriato body (headless bpy + numpy + Pillow).

A region is chosen in 3D (rest pose, metres, Blender Z-up, character facing -Y, left at +X) as a set of faces;
uv_mask() rasterises those faces into a mask of the base-colour texture so colour edits touch only that region.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def mesh_arrays(ob):
    """World-space vertex positions, per-face vertex ids, per-face UVs (n, 3, 2) and face centres."""
    me = ob.data
    me.calc_loop_triangles()
    co = np.array([ob.matrix_world @ v.co for v in me.vertices])
    uvl = me.uv_layers.active.data
    tri = np.array([t.vertices[:] for t in me.loop_triangles])
    tuv = np.array([[uvl[li].uv[:] for li in t.loops] for t in me.loop_triangles])
    return co, tri, tuv, co[tri].mean(1)


def uv_mask(tuv, faces, size, grow=3, blur=0):
    """Float mask (H, W) in [0, 1] covering the UV triangles of `faces`; image row 0 is the top (v = 1)."""
    im = Image.new("L", (size, size), 0)
    dr = ImageDraw.Draw(im)
    for f in np.flatnonzero(faces) if faces.dtype == bool else faces:
        dr.polygon([(u * size, (1 - v) * size) for u, v in tuv[f]], fill=255)
    if grow:
        im = im.filter(ImageFilter.MaxFilter(grow * 2 + 1))
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(im, dtype=np.float32) / 255.0


def box(c, lo, hi):
    """Faces whose centre lies inside the axis box [lo, hi]."""
    lo, hi = np.asarray(lo), np.asarray(hi)
    return np.all((c >= lo) & (c <= hi), axis=1)


def to_uv(bvh, ob, tri, tuv, p):
    """UV of the surface point closest to world point p (barycentric on the hit triangle)."""
    from mathutils.geometry import barycentric_transform  # noqa: F401  (bpy-only import)
    loc, _n, idx, _d = bvh.find_nearest(p)
    a, b, c = (ob.matrix_world @ ob.data.vertices[i].co for i in tri[idx])
    va, vb, vc = (np.array(x) for x in (a, b, c))
    v0, v1, v2 = vb - va, vc - va, np.array(loc) - va
    d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
    den = d00 * d11 - d01 * d01
    w1 = (d11 * d20 - d01 * d21) / den
    w2 = (d00 * d21 - d01 * d20) / den
    w0 = 1 - w1 - w2
    return w0 * tuv[idx][0] + w1 * tuv[idx][1] + w2 * tuv[idx][2]


def position_map(co, tri, tuv, size):
    """Rasterise the mesh in UV space: (H, W, 3) rest-pose position of each texel (NaN outside), face id (-1 outside).

    Row 0 is the top of the image (v = 1), matching Pillow/OpenCV arrays of the texture."""
    pos = np.full((size, size, 3), np.nan, np.float32)
    fid = np.full((size, size), -1, np.int32)
    px = np.stack([tuv[..., 0] * size - 0.5, (1 - tuv[..., 1]) * size - 0.5], -1)  # pixel centres
    for f in range(len(tri)):
        p = px[f]
        x0, y0 = np.floor(p.min(0)).astype(int)
        x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        (ax, ay), (bx, by), (cx, cy) = p
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        v = co[tri[f]]
        pt = w0[inside, None] * v[0] + w1[inside, None] * v[1] + w2[inside, None] * v[2]
        pos[gy[inside], gx[inside]] = pt
        fid[gy[inside], gx[inside]] = f
    return pos, fid


def hsv(rgb):
    """Vectorised RGB (..., 3) in [0, 1] -> H, S, V arrays."""
    mx, mn = rgb.max(-1), rgb.min(-1)
    d = mx - mn + 1e-6
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    return h, d / (mx + 1e-6), mx


def blend(img, target, mask):
    """img * (1 - mask) + target * mask, mask broadcast over channels."""
    m = mask[..., None]
    return img * (1 - m) + target * m
