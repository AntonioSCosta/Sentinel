"""Viriato V1 body fixes from the art-director review (headless bpy + numpy + OpenCV).

Texture (edited per texel through a rest-pose position map, so every region is chosen in 3D):
  sun-tanned skin, darker goatskin with a worn edge, hair broken into locks and strands, old centre scar removed and a
  thin scar painted on the left side of the chin, wool leg wraps, leather sheath with bronze throat and chape over the
  bare blade, grime on the tunic hem and the feet.
Geometry: the long strap end under the buckle and the sling cord hanging from the right wrist are deleted; added are an
Iberian bronze hook belt plate over the frame buckle, a leather thong round the hair at the nape and a sling wound round
the left wrist. New parts are UV-mapped onto bronze and leather swatches painted in free atlas space: one material.

usage: python fix_body.py -- <in rig.glb> <out.glb> [--report out.json]
Blender axes: character faces -Y, left at +X, metres, rest pose."""
import json
import math
import os
import sys

import bpy  # noqa: I001  (bpy first: it provides bmesh and mathutils)
import bmesh
import cv2
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vtex  # noqa: E402

TUNE = {
    "skin_mul": (0.87, 0.78, 0.69),          # rosy -> sun-tanned
    "goat_value": 0.80, "goat_desat": 0.0, "goat_warm": (1.0, 0.94, 0.84), "goat_edge_m": 0.018, "goat_edge_dark": 0.30,
    "hair_base": (0.118, 0.090, 0.068), "hair_lock_m": 0.019, "hair_strand_m": 0.0026,
    "wool": (0.355, 0.318, 0.262), "wool_rough": 0.93,
    "sheath": (0.185, 0.132, 0.098), "bronze": (0.34, 0.255, 0.15), "leather": (0.20, 0.142, 0.103),
    "scar": ((0.020, 1.517), (0.035, 1.501)), "scar_half_width_m": 0.0011,
    "plate_wh_m": (0.064, 0.047), "tie_z_m": 1.50, "tie_h_m": 0.024,
    "sling_bands_x_from_hand_m": (0.030, 0.047, 0.064), "sling_band_w_m": 0.016,
}
SEED = 7
STRAP_BOX = ((-0.045, 0.73), (0.06, 0.978))  # (x, z) min and max of the strap end under the buckle


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def vnoise(p, scale, seed):
    """Smooth 3D value noise in [0, 1] at points p (..., 3), cell size `scale` metres."""
    rng = np.random.default_rng(seed)
    perm = rng.permutation(4096)
    q = np.nan_to_num(p) / scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)

    def h(dx, dy, dz):
        k = (i[..., 0] + dx) * 73856093 ^ (i[..., 1] + dy) * 19349663 ^ (i[..., 2] + dz) * 83492791
        return perm[np.abs(k) % 4096] / 4095.0

    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * \
                    (f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * h(dx, dy, dz)
    return out


def load_images(mat):
    """The base colour, metallic-roughness and normal images of the glTF material, as float arrays (row 0 = top)."""
    imgs = {}
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            name = n.image.name
            key = "normal" if "normal" in name else ("mr" if "metallic" in name else "base")
            w, h = n.image.size
            a = np.array(n.image.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1].copy()
            imgs[key] = (n.image, a)
    return imgs


def store(img, a):
    img.pixels[:] = a[::-1].ravel()
    img.update()
    img.pack()


def free_square(fid, side):
    """Top-left (row, col) of a side x side block with no texel in use (and a 16 px margin)."""
    used = (fid >= 0).astype(np.uint8)
    used = cv2.dilate(used, np.ones((33, 33), np.uint8))
    ii = cv2.integral(used)
    n = fid.shape[0]
    for r in range(0, n - side, 32):
        for c in range(0, n - side, 32):
            if ii[r + side, c + side] - ii[r, c + side] - ii[r + side, c] + ii[r, c] == 0:
                return r, c
    raise RuntimeError("no free atlas block")


def free_rect(fid, rects, h, w, n):
    """Top-left of an h x w block clear of UV islands (16 px margin) and of the swatches already placed."""
    used = (fid >= 0).astype(np.uint8)
    for u0, v0, u1, v1 in rects.values():
        used[int((1 - v1) * n) - 16:int((1 - v0) * n) + 16, int(u0 * n) - 16:int(u1 * n) + 16] = 1
    used = cv2.dilate(used, np.ones((33, 33), np.uint8))
    ii = cv2.integral(used)
    for r in range(0, n - h, 16):
        for c in range(0, n - w, 16):
            if ii[r + h, c + w] - ii[r, c + w] - ii[r + h, c] + ii[r, c] == 0:
                return r, c
    raise RuntimeError("no free atlas block")


def texture_pass(pos, fid, base, mr, nrm, rep, strap_box):
    """All texel edits. Returns the swatch rectangles (bronze, leather) in UV space."""
    ok = fid >= 0
    pos = np.where(ok[..., None], pos, 0.0).astype(np.float32)  # empty texels: no NaN may reach a blend (0 * NaN)
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]

    rgb = base[..., :3]
    h, s, v = vtex.hsv(rgb)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)

    # --- old scar (light line down the middle of the chin) -> beard, also in the normal map
    chin = ok & (np.abs(x) < 0.016) & (z > 1.486) & (z < 1.521) & (y < -0.05)  # mouth at ~1.54
    rows, cols = np.nonzero(chin)
    r0, r1, c0, c1 = rows.min(), rows.max() + 1, cols.min(), cols.max() + 1
    crop = (np.clip(rgb[r0:r1, c0:c1], 0, 1) * 255).astype(np.uint8)
    med = cv2.medianBlur(crop, 31).astype(np.float32) / 255
    lc = lum[r0:r1, c0:c1]
    lm = med @ np.array([0.299, 0.587, 0.114], np.float32)
    scar_old = chin[r0:r1, c0:c1] & (lc > lm + 0.05)
    scar_old = cv2.dilate(scar_old.astype(np.uint8), np.ones((9, 9), np.uint8))
    rep["old_scar_texels"] = int(scar_old.sum())
    for arr in (base, nrm):
        c8 = (np.clip(arr[r0:r1, c0:c1, :3], 0, 1) * 255).astype(np.uint8)
        fixed = cv2.inpaint(c8, scar_old, 6, cv2.INPAINT_TELEA).astype(np.float32) / 255
        arr[r0:r1, c0:c1, :3] = fixed
    rgb = base[..., :3]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h, s, v = vtex.hsv(rgb)

    # --- skin: rosy -> sun-tanned. Chosen by 3D region (face, neck, arms, knees) with a soft weight, so the whole
    # face tans evenly; multiplying keeps beard and brows dark. Eye whites and the goatskin stay out.
    head = (z > 1.47) & (y < 0.02) & (np.abs(x) < 0.1) & (v > 0.2)
    neck = (z > 1.28) & (z <= 1.47) & (np.abs(x) < 0.12) & (y < 0.06) & (v > 0.42) & (r - g > 0.06)
    arms = (np.abs(x) > 0.2) & (z > 1.2) & (v > 0.38) & (r - g > 0.06)
    knees = (z > 0.36) & (z < 0.64) & (v > 0.42) & (r - g > 0.06)
    eyes = (s < 0.14) & (v > 0.55)
    goat0 = (x > 0.04) & (x < 0.34) & (z > 1.04) & (z < 1.52) & (r - g < 0.085) & (v > 0.40)
    skin = ok & (head | neck | arms | knees) & ~eyes & ~goat0
    skin_m = cv2.GaussianBlur(skin.astype(np.float32), (0, 0), 2.0)
    tan = rgb * np.array(TUNE["skin_mul"], np.float32)
    weather = 0.94 + 0.12 * vnoise(pos, 0.035, SEED)  # uneven sun and dirt
    rgb[:] = vtex.blend(rgb, tan * weather[..., None], skin_m)
    rep["skin_texels"] = int(skin.sum())

    # --- new scar: thin, pale, on the left side of the chin (+X), through the beard
    (ax, az), (bx, bz) = TUNE["scar"]
    d = np.array([bx - ax, bz - az])
    t = np.clip(((x - ax) * d[0] + (z - az) * d[1]) / (d @ d), 0, 1)
    dist = np.hypot(x - (ax + t * d[0]), z - (az + t * d[1]))
    hw = TUNE["scar_half_width_m"] * (0.6 + 0.4 * np.sin(np.pi * t))
    scar = ok & (y < -0.04) & (dist < hw * 2.2)
    sm = np.where(scar, smoothstep(hw * 2.2, hw * 0.5, dist), 0).astype(np.float32)
    pale = np.array((0.66, 0.50, 0.42), np.float32)
    rgb[:] = vtex.blend(rgb, pale, sm * 0.85)
    nrm[..., :3] = vtex.blend(nrm[..., :3], np.array((0.5, 0.5, 1.0), np.float32), sm * 0.7)
    rep["scar_texels"] = int(scar.sum())

    # --- goatskin: darker, less saturated, worn darker edge (edge measured in 3D, not across UV seams)
    goat = ok & (x > 0.04) & (x < 0.34) & (z > 1.04) & (z < 1.52) & (v > 0.40) & (r - g < 0.085) & (r - b > 0.08) & (s < 0.42) \
        & ~skin
    gl = lum[..., None]
    gcol = rgb * TUNE["goat_value"]
    gcol = gcol * (1 - TUNE["goat_desat"]) + gl * TUNE["goat_value"] * TUNE["goat_desat"]
    gcol = gcol * np.array(TUNE["goat_warm"], np.float32)
    gp = pos[goat]
    near = ok & ~goat & (x > 0.0) & (z > 1.1) & (z < 1.6)
    tree = cKDTree(pos[near][::7])
    dd, _ = tree.query(gp, k=1)
    edge = np.zeros(goat.shape, np.float32)
    edge[goat] = smoothstep(TUNE["goat_edge_m"], 0.0, dd) * (0.6 + 0.4 * vnoise(gp, 0.012, SEED + 1))
    gm = cv2.GaussianBlur(goat.astype(np.float32), (0, 0), 1.2)
    rgb[:] = vtex.blend(rgb, gcol * (1 - TUNE["goat_edge_dark"] * edge)[..., None], gm)
    rep["goat_texels"] = int(goat.sum())

    # --- hair: warm very dark brown, broken into locks and strands; beard untouched
    hair = ok & (v < 0.2) & (s < 0.5) & (((z > 1.62) & (y > -0.05)) | ((y > 0.0) & (z > 1.28) & (np.abs(x) < 0.14))
                                         | ((np.abs(x) > 0.065) & (z > 1.45) & (y > -0.03)))
    coord = x + 0.004 * np.sin(z * 31)  # hair falls down the back and back over the crown: locks vary along X
    lock = 0.5 + 0.5 * np.sin(2 * np.pi * coord / TUNE["hair_lock_m"] + 6.0 * vnoise(pos, 0.05, SEED + 2))
    strand = 0.5 + 0.5 * np.sin(2 * np.pi * coord / TUNE["hair_strand_m"] + 9.0 * vnoise(pos, 0.02, SEED + 3))
    groove = smoothstep(0.18, 0.0, lock)  # dark separations between locks
    shade = (0.72 + 0.42 * lock + 0.22 * strand - 0.35 * groove) * (0.85 + 0.3 * vnoise(pos, 0.03, SEED + 4))
    orig = np.clip(lum / 0.1, 0.6, 1.6)
    hcol = np.array(TUNE["hair_base"], np.float32) * (shade * (0.6 + 0.4 * orig))[..., None]
    hm = cv2.GaussianBlur(hair.astype(np.float32), (0, 0), 1.0)
    rgb[:] = vtex.blend(rgb, hcol, hm)
    mr[..., 1] = np.where(hair, 0.55 + 0.2 * (1 - strand), mr[..., 1])  # a little sheen along strands
    rep["hair_texels"] = int(hair.sum())

    # --- leg wraps: leather look -> undyed wool, rough, fibrous; then dust on wraps and shoes
    wraps = ok & (z > 0.055) & (z < 0.47) & ~skin & (v < 0.45)
    wl = lum / max(float(lum[wraps].mean()), 1e-3)
    fib = 0.9 + 0.2 * vnoise(pos, 0.004, SEED + 5)
    wcol = np.array(TUNE["wool"], np.float32) * (np.clip(wl, 0.55, 1.5) * fib)[..., None]
    wm = cv2.GaussianBlur(wraps.astype(np.float32), (0, 0), 1.0)
    rgb[:] = vtex.blend(rgb, wcol, wm)
    mr[..., 1] = np.where(wraps, TUNE["wool_rough"], mr[..., 1])
    mr[..., 2] = np.where(wraps, 0.0, mr[..., 2])
    dust = np.array((0.47, 0.42, 0.35), np.float32)
    dmask = np.where(ok, smoothstep(0.16, 0.0, z) * (0.12 + 0.18 * vnoise(pos, 0.02, SEED + 6)), 0)
    rgb[:] = vtex.blend(rgb, dust, dmask.astype(np.float32))
    rep["wrap_texels"] = int(wraps.sum())

    # --- tunic hem grime
    hem = ok & (z > 0.56) & (z < 0.74) & ~skin & (v < 0.5) & (v > 0.15)
    gr = np.where(hem, smoothstep(0.74, 0.59, z) * (0.10 + 0.16 * vnoise(pos, 0.025, SEED + 7)), 0)
    rgb[:] = rgb * (1 - gr[..., None]) + np.array((0.30, 0.26, 0.21), np.float32) * gr[..., None]

    # --- bare blade -> leather sheath, bronze throat band and chape
    blade = ok & (x > 0.085) & (x < 0.18) & (y < -0.03) & (z > 0.75) & (z < 0.968) & (s < 0.16) & (v > 0.12)
    rep["blade_texels"] = int(blade.sum())
    if blade.any():
        bz = z[blade]
        zlo, zhi = float(bz.min()), float(bz.max())
        rep["blade_z"] = [round(zlo, 4), round(zhi, 4)]
        bronze_band = blade & ((z < zlo + 0.013) | (z > zhi - 0.008))
        grain = 0.85 + 0.3 * vnoise(pos, 0.006, SEED + 8)
        sh = np.array(TUNE["sheath"], np.float32) * grain[..., None] * np.clip(lum / 0.35, 0.7, 1.3)[..., None]
        bm = cv2.GaussianBlur(blade.astype(np.float32), (0, 0), 1.0)
        rgb[:] = vtex.blend(rgb, sh, bm)
        mr[..., 2] = np.where(blade, 0.0, mr[..., 2])
        mr[..., 1] = np.where(blade, 0.72, mr[..., 1])
        bb = np.array(TUNE["bronze"], np.float32) * (0.8 + 0.4 * vnoise(pos, 0.004, SEED + 9))[..., None]
        rgb[:] = np.where(bronze_band[..., None], bb, rgb)
        mr[..., 2] = np.where(bronze_band, 0.85, mr[..., 2])
        mr[..., 1] = np.where(bronze_band, 0.45, mr[..., 1])

    # --- swatches for the new parts, in free atlas space
    side_px = 192
    r0, c0 = free_square(fid, side_px * 2 + 32)
    n = fid.shape[0]
    rects = {}
    rng = np.random.default_rng(SEED)
    for k, (key, col, rough, metal) in enumerate((("bronze", TUNE["bronze"], 0.55, 0.75),
                                                  ("leather", TUNE["leather"], 0.72, 0.0))):
        rr, cc = r0, c0 + k * (side_px + 32)
        noise = cv2.GaussianBlur(rng.random((side_px, side_px)).astype(np.float32), (0, 0), 3)
        noise = (noise - noise.mean()) / (noise.std() + 1e-6)
        sw = np.array(col, np.float32) * (1 + 0.08 * noise)[..., None]
        if key == "bronze":  # dull patina, a little verdigris in the low spots
            ver = np.clip(-noise - 0.8, 0, 1)[..., None] * 0.45
            sw = sw * (1 - ver) + np.array((0.24, 0.33, 0.27), np.float32) * ver
        base[rr:rr + side_px, cc:cc + side_px, :3] = sw
        mr[rr:rr + side_px, cc:cc + side_px, 1] = rough
        mr[rr:rr + side_px, cc:cc + side_px, 2] = metal
        nrm[rr:rr + side_px, cc:cc + side_px, :3] = (0.5, 0.5, 1.0)
        m = 12  # UVs stay inside the swatch, away from its border
        rects[key] = ((cc + m) / n, 1 - (rr + side_px - m) / n, (cc + side_px - m) / n, 1 - (rr + m) / n)
    rep["swatch_block_rc"] = [int(r0), int(c0)]

    # tunic weave for the flattened strap end: a clean 128 px crop of one tunic island, mirror-tiled
    (sx0, sz0), (sx1, sz1) = strap_box
    cs = 128
    front = (ok & (np.abs(x) > 0.07) & (np.abs(x) < 0.15) & (z > 0.68) & (z < 0.95) & (y < -0.05)).astype(np.uint8)
    ii = cv2.integral(front)
    best = None
    for rr0 in range(0, n - cs, 8):
        row = ii[rr0 + cs, cs:] - ii[rr0, cs:] - ii[rr0 + cs, :-cs] + ii[rr0, :-cs]
        hit = np.flatnonzero(row == cs * cs)
        if len(hit):
            best = (rr0 + cs // 2, int(hit[0]) + cs // 2)
            break
    assert best, "no clean tunic block for the weave"
    pr, pc = best
    rep["weave_crop_centre_rc"] = [int(pr), int(pc)]
    crop = [arr[pr - cs // 2:pr + cs // 2, pc - cs // 2:pc + cs // 2].copy() for arr in (base, mr, nrm)]
    assert (fid[pr - cs // 2:pr + cs // 2, pc - cs // 2:pc + cs // 2] >= 0).all(), "weave crop leaves its island"
    dens = 1950  # texels per metre, the tunic's own (2 cm = 39 px)
    wpx, hpx = int((sx1 - sx0 + 0.03) * dens), int((sz1 - sz0 + 0.06) * dens)
    wr0, wc0 = free_rect(fid, rects, hpx + 32, wpx + 32, n)
    for arr, cr in zip((base, mr, nrm), crop):
        tile = np.concatenate([np.concatenate([cr, cr[:, ::-1]], 1), np.concatenate([cr[::-1], cr[::-1, ::-1]], 1)], 0)
        reps = (hpx // tile.shape[0] + 1, wpx // tile.shape[1] + 1, 1)
        arr[wr0 + 16:wr0 + 16 + hpx, wc0 + 16:wc0 + 16 + wpx] = np.tile(tile, reps)[:hpx, :wpx]
    rects["weave"] = ((wc0 + 16) / n, 1 - (wr0 + 16 + hpx) / n, (wc0 + 16 + wpx) / n, 1 - (wr0 + 16) / n)
    rep["weave_swatch_px"] = [hpx, wpx]
    rep["weave_rc"] = [int(wr0 + 16), int(wc0 + 16)]
    base[..., :3] = rgb
    used = fid >= 0
    for u0, v0, u1, v1 in rects.values():
        used[int((1 - v1) * n) - 12:int((1 - v0) * n) + 12, int(u0 * n) - 12:int(u1 * n) + 12] = True
    rep["gutter_texels_padded"] = pad_gutters(used, (base, mr, nrm))
    for name, arr in (("base", base), ("mr", mr), ("normal", nrm)):
        assert np.isfinite(arr).all(), f"non-finite texels in {name}"
    return rects


def pad_gutters(used, arrays, width=24):
    """Edge padding: texels outside every UV island and swatch take the colour of the nearest used texel, up to
    `width` px, so bilinear filtering and mipmaps never pull stale colours into the seams."""
    _dist, lab = cv2.distanceTransformWithLabels((~used).astype(np.uint8), cv2.DIST_L2, 3,
                                                 labelType=cv2.DIST_LABEL_PIXEL)
    ur, uc = np.nonzero(used)
    lut_r = np.zeros(lab.max() + 1, np.int64)
    lut_c = np.zeros(lab.max() + 1, np.int64)
    lut_r[lab[ur, uc]] = ur
    lut_c[lab[ur, uc]] = uc
    g = ~used & (_dist <= width)
    src_r, src_c = lut_r[lab[g]], lut_c[lab[g]]
    for arr in arrays:
        arr[g] = arr[src_r, src_c]
    return int(g.sum())


def uv_into(bm_, faces, rect, axes):
    """Planar UVs for `faces`, projected on world `axes` (two indices) and fitted into rect (u0, v0, u1, v1)."""
    uvl = bm_.loops.layers.uv.verify()
    pts = np.array([[l.vert.co[axes[0]], l.vert.co[axes[1]]] for f in faces for l in f.loops])
    lo, hi = pts.min(0), pts.max(0)
    span = np.maximum(hi - lo, 1e-6)
    u0, v0, u1, v1 = rect
    for f in faces:
        for l in f.loops:
            a = (np.array([l.vert.co[axes[0]], l.vert.co[axes[1]]]) - lo) / span
            l[uvl].uv = (u0 + a[0] * (u1 - u0), v0 + a[1] * (v1 - v0))


def add_part(ob, verts, faces, rect, axes, group_weights, name):
    """Append a part (world-space verts) to ob's mesh with planar UVs in rect and uniform skin weights."""
    me = ob.data
    inv = ob.matrix_world.inverted()
    bm_ = bmesh.new()
    bm_.from_mesh(me)
    start = len(bm_.verts)
    nv = [bm_.verts.new(inv @ Vector(p)) for p in verts]
    bm_.verts.ensure_lookup_table()
    nf = []
    for f in faces:
        try:
            nf.append(bm_.faces.new([nv[i] for i in f]))
        except ValueError:
            pass
    for f in nf:
        f.smooth = True
        f.material_index = 0
    uv_into(bm_, nf, rect, axes)
    bm_.to_mesh(me)
    bm_.free()
    ids = list(range(start, start + len(verts)))
    for gname in [vg.name for vg in ob.vertex_groups]:
        ob.vertex_groups[gname].remove(ids)
    for gname, w in group_weights.items():
        ob.vertex_groups[gname].add(ids, w, "REPLACE")
    return {"part": name, "verts": len(verts), "faces": len(nf)}


def band_ring(center_fn, n_around, x0, width, radius_fn):
    """A flat strap ring round the X axis: quads, inner/outer and both edges closed (verts, faces)."""
    verts, faces = [], []
    for i in range(n_around):
        a = 2 * math.pi * i / n_around
        cy, cz = center_fn(a)
        rin = radius_fn(a)
        for dx in (-width / 2, width / 2):
            for rr in (rin, rin + 0.003):
                verts.append((x0 + dx, cy + rr * math.cos(a), cz + rr * math.sin(a)))
    for i in range(n_around):
        j = (i + 1) % n_around
        a0, a1 = 4 * i, 4 * j
        faces += [(a0 + 1, a1 + 1, a1 + 3, a0 + 3), (a0, a0 + 2, a1 + 2, a1), (a0, a1, a1 + 1, a0 + 1),
                  (a0 + 2, a0 + 3, a1 + 3, a1 + 2)]
    return verts, faces


def nearest_weights(ob, p):
    """Skin weights of the original vertex nearest to world point p."""
    best, bd = None, 1e9
    for v in ob.data.vertices:
        d = (ob.matrix_world @ v.co - Vector(p)).length
        if d < bd:
            best, bd = v, d
    return {ob.vertex_groups[g.group].name: g.weight for g in best.groups if g.weight > 0.01}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, out = argv[0], argv[1]
    report_path = argv[argv.index("--report") + 1] if "--report" in argv else None
    rep = {"tune": TUNE}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
    bpy.context.scene.render.fps, bpy.context.scene.render.fps_base = 30, 1.0  # clips are 30 fps: no resampling
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    arm = ob.parent
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    co, tri, tuv, cen = vtex.mesh_arrays(ob)
    imgs = load_images(ob.data.materials[0])
    (bimg, base), (mimg, mr), (nimg, nrm) = imgs["base"], imgs["mr"], imgs["normal"]
    size = base.shape[0]
    pos, fid = vtex.position_map(co, tri, tuv, size)

    # buckle centre: bronze texels on the front of the belt
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    hh, ss, vv = vtex.hsv(base[..., :3])
    bronze = (fid >= 0) & (np.abs(x) < 0.09) & (z > 0.95) & (z < 1.08) & (y < -0.05) & (hh > 0.07) & (hh < 0.17) \
        & (ss > 0.35) & (vv > 0.28)
    buckle = pos[bronze].mean(0) if bronze.any() else np.array((-0.02, -0.12, 1.02))
    rep["buckle_centre"] = [round(float(c), 4) for c in buckle]

    (sx0, sz0), (sx1, sz1) = STRAP_BOX
    strap_faces = np.flatnonzero((cen[:, 0] > sx0) & (cen[:, 0] < sx1) & (cen[:, 1] < -0.098) & (cen[:, 2] > sz0)
                                 & (cen[:, 2] < sz1))
    rects = texture_pass(pos, fid, base, mr, nrm, rep, STRAP_BOX)
    store(bimg, base)
    store(mimg, mr)
    store(nimg, nrm)

    # --- strap end under the buckle pressed flat onto the tunic and given the tunic weave swatch (it was the only
    # surface there, so deleting it leaves a hole); the cord hanging from the right wrist is deleted
    mw = ob.matrix_world
    inv = mw.inverted()
    sv = sorted({int(i) for f in strap_faces for i in tri[f]})
    svs = set(sv)
    keep_ids = np.array([i for i in range(len(co)) if i not in svs])
    tun = keep_ids[(co[keep_ids, 1] < -0.05) & (co[keep_ids, 1] > -0.13) & (np.abs(co[keep_ids, 0]) < 0.17)
                   & (co[keep_ids, 2] > 0.66) & (co[keep_ids, 2] < 1.0)
                   & ~((co[keep_ids, 0] > sx0) & (co[keep_ids, 0] < sx1) & (co[keep_ids, 2] > sz0)
                       & (co[keep_ids, 2] < sz1))]
    ttree = cKDTree(co[tun][:, [0, 2]])
    for i in sv:
        _d, nb = ttree.query((co[i, 0], co[i, 2]), k=10)
        w_ = mw @ ob.data.vertices[i].co
        ob.data.vertices[i].co = inv @ Vector((w_.x, float(np.median(co[tun][nb, 1])), w_.z))
    u0, v0, u1, v1 = rects["weave"]
    ex0, ex1, ez0, ez1 = sx0 - 0.015, sx1 + 0.015, sz0 - 0.04, sz1 + 0.02  # the swatch's 3D extent
    uvl = ob.data.uv_layers.active.data
    for f in strap_faces:
        poly = ob.data.polygons[int(f)]
        for li in poly.loop_indices:
            p = co[ob.data.loops[li].vertex_index]
            uvl[li].uv = (u0 + (p[0] - ex0) / (ex1 - ex0) * (u1 - u0), v0 + (p[2] - ez0) / (ez1 - ez0) * (v1 - v0))
    rep["strap_vertices_flattened"] = len(sv)
    pverts, pfaces = [], []
    gxs, gzs = np.linspace(ex0, ex1, 12), np.linspace(ez0, ez1, 24)
    for zz in gzs:
        for xx in gxs:
            _d, nb = ttree.query((xx, zz), k=10)
            pverts.append((xx, float(np.median(co[tun][nb, 1])) + 0.0025, zz))
    for j in range(len(gzs) - 1):
        for i in range(len(gxs) - 1):
            pfaces.append((j * 12 + i, j * 12 + i + 1, (j + 1) * 12 + i + 1, (j + 1) * 12 + i))
    bm_ = bmesh.new()
    bm_.from_mesh(ob.data)
    bm_.faces.ensure_lookup_table()
    kill = []
    for f in bm_.faces:
        c = mw @ f.calc_center_median()
        if (-0.70 < c.x < -0.62) and (c.y > 0.045) and (c.z < 1.37):
            kill.append(f)
    rep["deleted_faces"] = len(kill)
    bmesh.ops.delete(bm_, geom=kill, context="FACES")
    bm_.to_mesh(ob.data)
    bm_.free()
    ob.data.update()
    rep["backing_patch"] = add_part(ob, pverts, pfaces, rects["weave"], (0, 2), nearest_weights(ob, (0.0, -0.11, 0.86)),
                                    "tunic_patch")

    bvh = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())

    # --- Iberian bronze hook belt plate over the buckle: slightly curved slab, raised rim, hook on the left end
    cx, cz = float(buckle[0]), float(buckle[2])
    hit, nor, _i, _d = bvh.ray_cast(Vector((cx, -0.6, cz)), Vector((0, 1, 0)))
    front = hit.y if hit else float(buckle[1])
    w, hgt = TUNE["plate_wh_m"]
    nx, nz, verts, faces = 9, 6, [], []
    for layer, dy in enumerate((-0.0075, -0.0035)):  # front skin, back skin (sits on the belt)
        for j in range(nz + 1):
            for i in range(nx + 1):
                u, v = i / nx - 0.5, j / nz - 0.5
                bulge = 0.0025 * (1 - (2 * u) ** 2) * (1 - (2 * v) ** 2) if layer == 0 else 0
                rim = 0.0012 if layer == 0 and (i in (0, nx) or j in (0, nz)) else 0
                curve = 0.010 * (2 * u) ** 2  # follows the waist
                verts.append((cx + u * w, front + dy - bulge - rim + curve, cz + v * hgt))
    row = nx + 1
    for layer in (0, 1):
        o = layer * row * (nz + 1)
        for j in range(nz):
            for i in range(nx):
                q = (o + j * row + i, o + j * row + i + 1, o + (j + 1) * row + i + 1, o + (j + 1) * row + i)
                faces.append(q if layer == 0 else q[::-1])
    o2 = row * (nz + 1)
    ring = [(0, i) for i in range(nx)] + [(j, nx) for j in range(nz)] + [(nz, i) for i in range(nx, 0, -1)] + \
        [(j, 0) for j in range(nz, 0, -1)]
    for k in range(len(ring)):
        (j0, i0), (j1, i1) = ring[k], ring[(k + 1) % len(ring)]
        a, b = j0 * row + i0, j1 * row + i1
        faces.append((a, b, o2 + b, o2 + a)[::-1])
    hk = len(verts)  # hook: a short tongue bent forward at the wearer's left end of the plate
    for (dx, dyy, dz) in ((0, 0, -0.006), (0, 0, 0.006), (0.016, -0.004, 0.006), (0.016, -0.004, -0.006),
                          (0.022, -0.011, 0.004), (0.022, -0.011, -0.004)):
        verts.append((cx + w / 2 - 0.004 + dx, front - 0.0075 + dyy, cz + dz))
    faces += [(hk, hk + 3, hk + 2, hk + 1), (hk + 3, hk + 5, hk + 4, hk + 2)]
    wts = nearest_weights(ob, (cx, front, cz))
    rep["plate"] = add_part(ob, verts, faces, rects["bronze"], (0, 2), {"mixamorig:Hips": 1.0}, "hook_plate")
    rep["plate"]["weights_near"] = wts

    # --- leather thong round the hair at the nape: a strap laid on the hair surface across its width
    tz, th = TUNE["tie_z_m"], TUNE["tie_h_m"]
    xs = np.linspace(-0.05, 0.05, 15)
    pts = []
    for xx in xs:
        hit, nor, _i, _d = bvh.ray_cast(Vector((xx, 0.6, tz)), Vector((0, -1, 0)))
        pts.append((xx, hit.y if hit else 0.1))
    ys = np.array([p[1] for p in pts])
    keep = ys > (ys.max() - 0.03)  # only where the hair mass is
    pts = [p for p, k in zip(pts, keep) if k]
    verts, faces = [], []
    for xx, yy in pts:
        for dz in (-th / 2, th / 2):
            for off in (0.002, 0.0065):
                verts.append((xx, yy + off, tz + dz))
    for k in range(len(pts) - 1):
        a, b = 4 * k, 4 * (k + 1)
        faces += [(a + 1, b + 1, b + 3, a + 3), (a, a + 2, b + 2, b), (a, b, b + 1, a + 1), (a + 2, a + 3, b + 3, b + 2)]
    last = 4 * (len(pts) - 1)
    faces += [(0, 1, 3, 2), (last, last + 2, last + 3, last + 1)]
    tw = nearest_weights(ob, (0.0, float(np.max(ys)), tz))
    rep["tie"] = add_part(ob, verts, faces, rects["leather"], (0, 2), tw, "hair_tie")
    rep["tie"]["weights"] = tw

    # --- sling wound round the left wrist: three strap turns on the forearm, behind the wrist joint
    fa = arm.data.bones["mixamorig:LeftForeArm"]
    fa_h, fa_t = arm.matrix_world @ fa.head_local, arm.matrix_world @ fa.tail_local
    hand_x = (arm.matrix_world @ arm.data.bones["mixamorig:LeftHand"].head_local).x
    allv, allf = [], []
    for k, off in enumerate(TUNE["sling_bands_x_from_hand_m"]):
        bx = hand_x - off
        bc = fa_h.lerp(fa_t, (bx - fa_h.x) / (fa_t.x - fa_h.x))  # forearm bone axis at this x
        cy, cz = bc.y, bc.z
        prof = []
        for i in range(24):  # skin radius by raycast from outside towards the bone axis
            a_ = 2 * math.pi * i / 24
            d_ = Vector((0, math.cos(a_), math.sin(a_)))
            hit, _n, _i, _d = bvh.ray_cast(bc + d_ * 0.12, -d_, 0.12)
            prof.append((hit - bc).length if hit else None)
        good = [p_ for p_ in prof if p_ is not None]
        prof = [p_ if p_ is not None else float(np.median(good)) for p_ in prof]
        ry = rz = float(np.median(prof))

        def radius(a, prof=prof):
            i = int(round(((a % (2 * math.pi)) / (2 * math.pi)) * 24)) % 24
            return prof[i] + 0.0022

        tilt = (-1) ** k * 0.0035
        v_, f_ = band_ring(lambda a, cy=cy, cz=cz: (cy, cz), 24, bx, TUNE["sling_band_w_m"], radius)
        v_ = [(px + tilt * (pz - cz) / max(rz, 1e-3), py, pz) for px, py, pz in v_]
        rep.setdefault("sling_slices", []).append([round(float(v), 4) for v in (bx, cy, cz, ry, rz)])
        base_i = len(allv)
        allv += v_
        allf += [tuple(i + base_i for i in f) for f in f_]
    rep["sling"] = add_part(ob, allv, allf, rects["leather"], (0, 1), {"mixamorig:LeftForeArm": 1.0}, "sling")
    rep["left_hand_x"] = round(hand_x, 4)

    ob.data.update()
    me = ob.data
    me.calc_loop_triangles()
    rep["triangles"] = len(me.loop_triangles)
    # keep every clip: one NLA track per action so the exporter writes them all
    if arm.animation_data is None:
        arm.animation_data_create()
    have = {s.action.name for t in arm.animation_data.nla_tracks for s in t.strips if s.action}
    for act in bpy.data.actions:
        if act.name not in have:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, int(act.frame_range[0]), act)
    arm.animation_data.action = None
    arm.data.pose_position = "POSE"
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, arm))
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", use_selection=True,
                              export_animation_mode="NLA_TRACKS", export_apply=False, export_force_sampling=True,
                              export_frame_step=1, export_image_format="AUTO")
    rep["clips"] = sorted(a.name for a in bpy.data.actions)
    print("REPORT", json.dumps({k: v for k, v in rep.items() if k != "tune"}))
    if report_path:
        with open(report_path, "w") as f:
            json.dump(rep, f, indent=2)


main()
