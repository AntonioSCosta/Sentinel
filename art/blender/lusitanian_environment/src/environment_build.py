"""Builds the six Lusitanian environment prototypes and their PBR textures in Blender 5.3.

  blender -b --factory-startup -P environment_build.py -- <out.blend> <texture dir>

Everything is original: bark, leaf, shrub and granite colour/normal maps are synthesised in numpy, and the meshes are
generated here from botanical proportions. The six pieces are a cork oak (Quercus suber), an Iberian oak (Quercus
faginea), a heather clump (Erica/Calluna), a bracken fern (Pteridium aquilinum), a granite boulder and a granite
outcrop. All six carry both LODs as nodes env_<id>_LOD0 / env_<id>_LOD1, one material family per surface type.

Textures are shared by family: the two oaks share M_env_leaves, the two shrubs share M_env_understory, the two rocks
share M_env_granite. Bark is its own material on each oak, so bark stays opaque and only the foliage is alpha-tested.
"""
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector, noise as mnoise

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT_BLEND = ARGS[0]
TEX_DIR = ARGS[1]
os.makedirs(TEX_DIR, exist_ok=True)

RNG_SEED = 20261130
rs = np.random.RandomState(RNG_SEED)
rng = np.random.default_rng(RNG_SEED)


# --------------------------------------------------------------------------------------------------------------
# Texture synthesis
# --------------------------------------------------------------------------------------------------------------
def norm01(a):
    lo, hi = float(a.min()), float(a.max())
    return (a - lo) / max(1e-9, hi - lo)


def fbm(w, h, beta=2.0, seed=0):
    """Tileable fractal noise via a 1/f filter in the frequency domain."""
    r = np.random.default_rng(seed)
    white = r.standard_normal((h, w))
    F = np.fft.fft2(white)
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    F = F / (f ** beta)
    F[0, 0] = 0
    return norm01(np.real(np.fft.ifft2(F)))


def smoothstep(e0, e1, x):
    den = e1 - e0
    if np.isscalar(den):
        if abs(den) < 1e-9:
            den = 1e-9
    else:
        den = np.where(np.abs(den) < 1e-9, 1e-9, den)
    t = np.clip((x - e0) / den, 0, 1)
    return t * t * (3 - 2 * t)


def voronoi(w, h, nx, ny, seed, jitter=0.85, squash=1.0, worst=2):
    """Periodic Voronoi distances (nearest and second nearest) on a w×h grid."""
    r = np.random.default_rng(seed)
    gx = (np.arange(nx)[None, :] + 0.5 + (r.random((ny, nx)) - 0.5) * jitter) / nx
    gy = (np.arange(ny)[:, None] + 0.5 + (r.random((ny, nx)) - 0.5) * jitter) / ny
    px = gx.reshape(-1)
    py = gy.reshape(-1)
    ys, xs = np.mgrid[0:h, 0:w]
    u = xs / w
    v = ys / h * squash
    f1 = np.full((h, w), 1e9)
    f2 = np.full((h, w), 1e9)
    for cx, cy in zip(px, py):
        dx = np.abs(u - cx)
        dx = np.minimum(dx, 1 - dx)
        dy = np.abs(v - cy * squash)
        dy = np.minimum(dy, squash - dy)
        dd = dx * dx + dy * dy
        closer = dd < f1
        f2 = np.where(closer, f1, np.minimum(f2, dd))
        f1 = np.where(closer, dd, f1)
    return np.sqrt(f1), np.sqrt(f2)


def sobel_normal(height, strength=2.2):
    """Tangent-space normal map from a height field (OpenGL convention: green up)."""
    gy, gx = np.gradient(height)
    nx = -gx * strength * height.shape[1] / 512.0
    ny = -gy * strength * height.shape[0] / 512.0
    nz = np.ones_like(height)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / l, ny / l, nz / l], axis=-1)
    return (n * 0.5 + 0.5).clip(0, 1)


def image(name, rgb, alpha=None, colorspace='sRGB'):
    h, w = rgb.shape[:2]
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = rgb
    if alpha is not None:
        rgba[..., 3] = alpha
    img = bpy.data.images.new(name, width=w, height=h, alpha=alpha is not None)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = os.path.join(TEX_DIR, name + '.png')
    img.file_format = 'PNG'
    img.save()
    return img


def bark(kind, size=512):
    """Cork oak bark: pale, thick, fissured cork plates. Iberian oak: darker, scaly, lichen-flecked plates."""
    S = size
    n1 = fbm(S, S, 2.6, seed=11 if kind == 'cork' else 21)
    n2 = fbm(S, S, 1.35, seed=12 if kind == 'cork' else 22)
    n3 = fbm(S, S, 0.8, seed=13 if kind == 'cork' else 23)
    if kind == 'cork':
        d1, d2 = voronoi(S, S, 9, 3, seed=14, jitter=0.75, squash=1.0)
        edge = smoothstep(0.0, 0.05, d2 - d1)
        cells = norm01(n1 * 0.55 + n3 * 0.45)
        base = np.array([0.56, 0.50, 0.43])
        deep = np.array([0.22, 0.18, 0.14])
        colour = deep + (base - deep) * (0.30 + 0.70 * edge[..., None]) * (0.78 + 0.35 * cells[..., None])
        # vertical cork fibres and deep vertical fissures between cork strips
        fib = fbm(S, S, 3.4, seed=15)
        strand = (np.sin(np.linspace(0, math.pi * 2 * 34, S))[None, :] * 0.5 + 0.5) ** 2
        colour *= (0.88 + 0.2 * fib[..., None]) * (0.95 + 0.05 * strand[..., None])
        groove_n = fbm(S, 4, 1.6, seed=17)[0]
        groove = smoothstep(0.56, 0.66, groove_n)[None, :]
        colour = colour * (1 - 0.55 * groove[..., None]) + np.array([0.10, 0.08, 0.06]) * 0.55 * groove[..., None]
        # dry lichen, sparse, mostly in the fissures
        lich = smoothstep(0.72, 0.9, fbm(S, S, 2.2, seed=16)) * (0.4 + 0.6 * (1 - edge))
        colour = colour * (1 - 0.28 * lich[..., None]) + np.array([0.44, 0.47, 0.33]) * 0.22 * lich[..., None]
        height = 0.25 + 0.75 * edge + 0.14 * cells + 0.08 * n2
    else:
        d1, d2 = voronoi(S, S, 10, 13, seed=24, jitter=0.9)
        edge = smoothstep(0.0, 0.06, d2 - d1)
        cells = norm01(n2 * 0.5 + n1 * 0.5)
        base = np.array([0.34, 0.29, 0.23])
        deep = np.array([0.13, 0.11, 0.085])
        colour = deep + (base - deep) * (0.35 + 0.65 * edge[..., None]) * (0.7 + 0.45 * cells[..., None])
        grain = fbm(S, S, 3.0, seed=25)
        colour *= 0.9 + 0.2 * grain[..., None]
        lich = smoothstep(0.66, 0.86, fbm(S, S, 2.0, seed=26))
        colour = colour * (1 - 0.45 * lich[..., None]) + np.array([0.36, 0.40, 0.24]) * 0.45 * lich[..., None]
        height = 0.5 + 0.5 * edge + 0.12 * cells + 0.05 * n3
    rgb = colour.clip(0, 1)
    nrm = sobel_normal(norm01(height), 2.6)
    return image('env_bark_' + kind + '_color', rgb), image('env_bark_' + kind + '_normal', nrm, colorspace='Non-Color')


def leaf_tile(kind, S=512):
    """A spray of leaves on transparency: an irregular canopy of broad cork-oak leaves or spiny holm-oak leaves."""
    r = np.random.default_rng(31 if kind == 'cork' else 41)
    rgb = np.zeros((S, S, 3))
    alpha = np.zeros((S, S))
    height = np.zeros((S, S))
    ys, xs = np.mgrid[0:S, 0:S]
    px = xs + 0.5
    py = ys + 0.5

    # canopy silhouette: an irregular ellipse, so a card never shows the square edge of the texture
    u0 = (px - S / 2) / (S * 0.5)
    v0 = (py - S / 2) / (S * 0.5)
    theta = np.arctan2(v0, u0)
    wobble = 0.93 + 0.055 * np.sin(theta * 5 + 0.7) + 0.025 * np.sin(theta * 11 + 2.1)
    canopy = np.sqrt(u0 * u0 + v0 * v0) < wobble

    # twigs fan out from the lower centre; they stay inside the canopy
    twigs = [((0.50, 0.10), (0.50, 0.93), 3.2), ((0.50, 0.30), (0.18, 0.86), 2.4),
             ((0.50, 0.34), (0.82, 0.88), 2.4), ((0.50, 0.55), (0.12, 0.55), 2.0),
             ((0.50, 0.58), (0.88, 0.52), 2.0)]
    for (x0, y0), (x1, y1), rad in twigs:
        ax, ay, bx, by = x0 * S, y0 * S, x1 * S, y1 * S
        vx, vy = bx - ax, by - ay
        l2 = max(1e-6, vx * vx + vy * vy)
        t = np.clip(((px - ax) * vx + (py - ay) * vy) / l2, 0, 1)
        d = np.hypot(px - (ax + t * vx), py - (ay + t * vy))
        m = smoothstep(rad + 0.7, rad - 0.7, d) * canopy
        alpha = np.maximum(alpha, m * 0.95)
        rgb = rgb * (1 - m[..., None]) + np.array([0.16, 0.12, 0.07]) * m[..., None]
        height = np.maximum(height, m * 0.5)

    anchors = []
    for (x0, y0), (x1, y1), _ in twigs:
        for t in np.linspace(0.15, 0.98, 9):
            anchors.append((x0 + (x1 - x0) * t + r.normal() * 0.012, y0 + (y1 - y0) * t + r.normal() * 0.012))
    anchors += [(r.uniform(0.12, 0.88), r.uniform(0.12, 0.9)) for _ in range(60 if kind == 'cork' else 74)]

    def paint_leaf(cx, cy, ang, L, W, tone, serration, alpha_boost=1.0):
        nonlocal rgb, alpha, height
        ca, sa = math.cos(ang), math.sin(ang)
        dx, dy = px - cx, py - cy
        u = (dx * ca + dy * sa) / (L * 0.5)
        v = (-dx * sa + dy * ca) / (W * 0.5)
        th = np.arctan2(v, u)
        serr = 1 - serration * np.abs(((th * (7 if kind == 'cork' else 11) / (2 * math.pi)) % 1) - 0.5) * 2
        rad = np.sqrt(u * u + (v / np.maximum(0.28, serr)) ** 2)
        m = (1 - smoothstep(0.92, 1.0, rad)) * canopy * alpha_boost
        if m.max() <= 0:
            return
        shade = 0.72 + 0.28 * (1 - np.clip(np.abs(v), 0, 1)) + 0.08 * np.clip(u, -1, 1)
        col = np.array(tone)[None, None, :] * shade[..., None]
        vein = (1 - smoothstep(0.0, 0.05, np.abs(v))) * canopy
        col = col * (1 - 0.28 * vein[..., None]) + np.array([0.10, 0.13, 0.05]) * 0.28 * vein[..., None]
        alpha = np.maximum(alpha, m)
        rgb[:] = rgb * (1 - m[..., None]) + col * m[..., None]
        height[:] = np.maximum(height, m * (0.6 + 0.2 * (1 - np.abs(u))))

    for i, (ax, ay) in enumerate(anchors):
        d_center = math.hypot(ax - 0.5, ay - 0.5)
        ang = r.uniform(0, math.pi * 2)
        # leaves point outward from the canopy centre, with some scatter
        if r.random() < 0.75:
            ang = math.atan2(ay - 0.5, ax - 0.5) + r.normal() * 0.55
        L = (56 + r.random() * 26) if kind == 'cork' else (44 + r.random() * 18)
        W = (32 + r.random() * 10) if kind == 'cork' else (21 + r.random() * 7)
        light = 0.9 + 0.5 * (1 - d_center)
        base = (0.205, 0.290, 0.120) if kind == 'cork' else (0.175, 0.265, 0.100)
        tone = (base[0] * light * (0.85 + r.random() * 0.3), base[1] * light * (0.85 + r.random() * 0.3),
                base[2] * light * (0.85 + r.random() * 0.3))
        paint_leaf(ax * S, ay * S, ang, L, W, tone, 0.12 if kind == 'cork' else 0.30)
    # a few dry, olive leaves and a couple of pale new shoots for tonal life
    for i in range(7):
        ax, ay = r.uniform(0.2, 0.8), r.uniform(0.2, 0.85)
        tone = (0.33, 0.30, 0.110) if i % 2 else (0.24, 0.31, 0.105)
        paint_leaf(ax * S, ay * S, r.uniform(0, math.pi * 2), 38, 20, tone, 0.16, 0.95)
    rgb[:] = np.clip(rgb, 0, 1)
    return rgb, alpha, height


def understory_tile(kind, S=512):
    """Heather (fine needles, woody stems, pink spikes) or bracken (a pinnate frond), on transparency."""
    r = np.random.default_rng(51 if kind == 'heather' else 61)
    rgb = np.zeros((S, S, 3))
    alpha = np.zeros((S, S))
    height = np.zeros((S, S))
    ys, xs = np.mgrid[0:S, 0:S]
    px = xs + 0.5
    py = ys + 0.5

    def capsule(x0, y0, x1, y1, rad, colour, a=1.0, h=0.5):
        nonlocal rgb, alpha, height
        ax, ay, bx, by = x0 * S, y0 * S, x1 * S, y1 * S
        vx, vy = bx - ax, by - ay
        l2 = max(1e-6, vx * vx + vy * vy)
        t = np.clip(((px - ax) * vx + (py - ay) * vy) / l2, 0, 1)
        d = np.hypot(px - (ax + t * vx), py - (ay + t * vy))
        m = smoothstep(rad + 0.65, rad - 0.65, d) * a
        rgb[:] = rgb * (1 - m[..., None]) + np.array(colour)[None, None, :] * m[..., None]
        alpha[:] = np.maximum(alpha, m)
        height[:] = np.maximum(height, m * h)

    if kind == 'heather':
        # woody stems rising from the base
        for i in range(8):
            x0, y0 = 0.5 + r.normal() * 0.07, 0.06
            x1, y1 = 0.5 + r.normal() * 0.24, r.uniform(0.58, 0.92)
            capsule(x0, y0, x1, y1, 2.2, (0.22, 0.15, 0.09), 0.95, 0.5)
            # a dense mass of needles on the upper two thirds, with a few longer shoots breaking the outline
            for k in range(16):
                t = 0.35 + 0.65 * k / 16
                bx = x0 + (x1 - x0) * t
                by = y0 + (y1 - y0) * t
                ang = r.uniform(-1.35, 1.35) + (0 if k % 2 else math.pi)
                ln = r.uniform(0.045, 0.085) * (0.7 + t * 0.6)
                ex, ey = bx + math.cos(ang) * ln, by + math.sin(ang) * ln * 0.7
                capsule(bx, by, ex, ey, r.uniform(2.2, 3.4), (0.20 + r.random() * 0.08, 0.29 + r.random() * 0.10, 0.10), 0.9, 0.45)
            # purple flower spikes on the upper stems
            if i in (1, 4, 6):
                for k in range(12):
                    t = 0.62 + 0.38 * k / 12
                    bx = x0 + (x1 - x0) * t + r.normal() * 0.02
                    by = y0 + (y1 - y0) * t
                    capsule(bx, by, bx + r.normal() * 0.014, by + 0.03, 2.6,
                            (0.46 + r.random() * 0.16, 0.17 + r.random() * 0.11, 0.33 + r.random() * 0.13), 0.95, 0.8)
    else:
        # bracken frond: a curving rachis with pinnae either side, tapering to the tip
        base = (0.5, 0.02)
        tip = (0.5 + r.normal() * 0.06, 0.98)
        steps = 22
        pts = []
        for i in range(steps + 1):
            t = i / steps
            x = base[0] + (tip[0] - base[0]) * t + math.sin(t * math.pi) * 0.05
            y = base[1] + (tip[1] - base[1]) * t
            pts.append((x, y))
        for i in range(steps):
            capsule(*pts[i], *pts[i + 1], 1.9, (0.30, 0.34, 0.13), 0.9, 0.5)
        for i in range(2, steps):
            t = i / steps
            x, y = pts[i]
            length = 0.30 * (1 - t) ** 0.75 + 0.03
            for side in (-1, 1):
                ex = x + side * length * 0.92
                ey = y + length * 0.14
                # a solid, tapered pinna rather than a wire: bracken leaflets are broad at the base
                vx, vy = ex - x, ey - y
                l2 = max(1e-6, vx * vx + vy * vy)
                tt = np.clip(((px - x * S) * (vx * S) + (py - y * S) * (vy * S)) / (l2 * S * S), 0, 1)
                d = np.hypot(px - (x * S + tt * vx * S), py - (y * S + tt * vy * S))
                w = (0.034 * (1 - 0.72 * tt)) * S
                m = smoothstep(w + 0.7, w - 0.7, d) * 0.95
                col = np.array([0.30 + 0.12 * t, 0.39 + 0.14 * t, 0.12])
                rgb[:] = rgb * (1 - m[..., None]) + col[None, None, :] * m[..., None]
                alpha[:] = np.maximum(alpha, m)
                height[:] = np.maximum(height, m * 0.45)
    rgb[:] = np.clip(rgb, 0, 1)
    return rgb, alpha, height


def granite(size=1024):
    """Iberian granite: mid-grey feldspar/quartz with black mica, fine grain, fracture lines and sparse lichen."""
    S = size
    r = np.random.default_rng(79)
    low = fbm(S, S, 1.9, seed=71)
    grain = fbm(S, S, 1.2, seed=72)
    crystal = fbm(S, S, 0.9, seed=73)
    grey = 0.29 + 0.17 * low + 0.07 * grain
    rgb = np.stack([grey, grey * 0.99, grey * 0.965], axis=-1)
    # per-pixel mineral speckle: the granite grain that survives at gameplay distance
    # clustered mineral grain: 3-pixel clusters survive mip-mapping at tactical distance, single pixels turn to mud
    n3 = (S + 2) // 3
    coarse = r.random((n3, n3))
    coarse = np.repeat(np.repeat(coarse, 3, axis=0), 3, axis=1)[:S, :S]
    salt = r.random((S, S))
    quartz = coarse > 0.90
    mica = coarse < 0.035
    warm = (coarse > 0.80) & (coarse <= 0.90)
    rgb[quartz] = rgb[quartz] * 0.35 + np.array([0.78, 0.79, 0.77]) * 0.65
    rgb[mica] = rgb[mica] * 0.12
    rgb[warm] = rgb[warm] * 0.55 + np.array([0.60, 0.54, 0.45]) * 0.45
    rgb[salt > 0.994] *= 0.55
    # larger feldspar crystals, still fine-grained at 1 m
    feld = smoothstep(0.60, 0.78, fbm(S, S, 0.55, seed=75))
    rgb = rgb * (1 - 0.4 * feld[..., None]) + np.array([0.60, 0.57, 0.52]) * 0.4 * feld[..., None]
    grain2 = smoothstep(0.55, 0.85, fbm(S, S, 0.35, seed=76))
    rgb = rgb * (1 - 0.25 * grain2[..., None]) + np.array([0.52, 0.53, 0.50]) * 0.25 * grain2[..., None]
    # thin fracture lines, a few of them, where a warped field crosses the mid value
    vein = fbm(S, S, 1.7, seed=78)
    crack = 1 - smoothstep(0.003, 0.012, np.abs(vein - 0.5))
    rgb = rgb * (1 - 0.5 * crack[..., None])
    # lichen: small, sparse, more olive than green
    lich = smoothstep(0.78, 0.9, fbm(S, S, 1.4, seed=77)) * smoothstep(0.25, 0.65, low)
    rgb = rgb * (1 - 0.45 * lich[..., None]) + np.array([0.35, 0.37, 0.25]) * 0.45 * lich[..., None]
    height = 0.25 * grain + 0.2 * crystal + 0.35 * feld + 0.2 * quartz.astype(float) - 0.4 * crack
    return image('env_granite_color', np.clip(rgb, 0, 1)), image(
        'env_granite_normal', sobel_normal(norm01(height), 1.2), colorspace='Non-Color')


# --------------------------------------------------------------------------------------------------------------
# Materials
# --------------------------------------------------------------------------------------------------------------
def make_material(name, color_img, normal_img, rough, alpha_clip=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = 0.0
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = color_img
    tex.interpolation = 'Linear'
    uv = nt.nodes.new('ShaderNodeUVMap')
    uv.uv_map = 'UVMap'
    nt.links.new(uv.outputs['UV'], tex.inputs['Vector'])
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    ntex = nt.nodes.new('ShaderNodeTexImage')
    ntex.image = normal_img
    ntex.interpolation = 'Linear'
    nmap = nt.nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 1.0
    nt.links.new(uv.outputs['UV'], ntex.inputs['Vector'])
    nt.links.new(ntex.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    if alpha_clip:
        nt.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
        mat.use_backface_culling = False
        if hasattr(mat, 'surface_render_method'):
            mat.surface_render_method = 'DITHERED'
        if hasattr(mat, 'alpha_threshold'):
            mat.alpha_threshold = 0.42
    else:
        mat.use_backface_culling = True
    # glTF exporter reads the alpha mode from the material blend settings where they still exist
    if hasattr(mat, 'blend_method'):
        mat.blend_method = 'CLIP' if alpha_clip else 'OPAQUE'
    if hasattr(mat, 'shadow_method'):
        mat.shadow_method = 'CLIP' if alpha_clip else 'OPAQUE'
    return mat


# --------------------------------------------------------------------------------------------------------------
# Mesh building
# --------------------------------------------------------------------------------------------------------------
class Mesh:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.uvs = []
        self.smooth = []
        self.mats = []

    def add_face(self, pts, uvs, mat, smooth):
        base = len(self.verts)
        self.verts.extend([tuple(p) for p in pts])
        self.faces.append(tuple(range(base, base + len(pts))))
        self.uvs.append([(float(u), float(v)) for u, v in uvs])
        self.smooth.append(smooth)
        self.mats.append(mat)

    def add_quad(self, a, b, c, d, uvs, mat=0, smooth=False):
        # flip if the quad faces the wrong way (normal agreement with the first three points)
        n = (Vector(b) - Vector(a)).cross(Vector(c) - Vector(a))
        if n.length < 1e-9:
            n = (Vector(c) - Vector(a)).cross(Vector(d) - Vector(a))
        self.add_face([a, b, c, d], uvs, mat, smooth)

    def tube(self, pts, radii, sides, mat=0, uv_rep=1.0, cap_base=False, cap_tip=False, v_scale=1.0):
        pts = [Vector(p) for p in pts]
        frames = []
        normal = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            if t.length < 1e-6:
                t = Vector((0, 0, 1))
            t.normalize()
            if normal is None:
                ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
                normal = ref.cross(t).normalized()
            else:
                normal = (normal - t * normal.dot(t))
                if normal.length < 1e-6:
                    normal = Vector((1, 0, 0)).cross(t)
                normal.normalize()
            binormal = t.cross(normal).normalized()
            frames.append((normal, binormal, t))
        rings = []
        dist = 0.0
        for i, (p, rad) in enumerate(zip(pts, radii)):
            if i:
                dist += (p - pts[i - 1]).length
            nrm, bino, _ = frames[i]
            ring = []
            for k in range(sides):
                a = 2 * math.pi * k / sides
                off = nrm * math.cos(a) + bino * math.sin(a)
                ring.append(p + off * rad)
            rings.append((ring, dist))
        for i in range(len(rings) - 1):
            ra, da = rings[i]
            rb, db = rings[i + 1]
            for k in range(sides):
                k2 = (k + 1) % sides
                u0 = uv_rep * k / sides
                u1 = uv_rep * (k + 1) / sides
                v0 = da / 0.75 * v_scale
                v1 = db / 0.75 * v_scale
                self.add_quad(ra[k], ra[k2], rb[k2], rb[k], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], mat, True)
        if cap_base:
            c = pts[0]
            ring = rings[0][0]
            for k in range(sides):
                self.add_face([c, ring[(k + 1) % sides], ring[k]], [(0.5, 0.5), (1, 1), (0, 1)], mat, True)
        if cap_tip:
            c = pts[-1]
            ring = rings[-1][0]
            for k in range(sides):
                self.add_face([c, ring[k], ring[(k + 1) % sides]], [(0.5, 0.5), (0, 1), (1, 1)], mat, True)

    def card(self, centre, width, height, right, up, rect, mat=1, mirror=False):
        c = Vector(centre)
        r = Vector(right).normalized() * (width / 2)
        u = Vector(up).normalized() * (height / 2)
        xs = [-1, 1, 1, -1]
        ys = [-1, -1, 1, 1]
        corners = [c + r * xs[i] + u * ys[i] for i in range(4)]
        u0, v0, u1, v1 = rect
        if mirror:
            uvs = [(u1, v0), (u0, v0), (u0, v1), (u1, v1)]
        else:
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        self.add_quad(corners[0], corners[1], corners[2], corners[3], uvs, mat, False)
        # the back of the card is real geometry, so every renderer lights both faces the same way and no engine
        # has to flip normals for a double-sided material
        self.add_quad(corners[3], corners[2], corners[1], corners[0], uvs[::-1], mat, False)

    def to_object(self, name, materials):
        me = bpy.data.meshes.new(name + '_mesh')
        me.from_pydata(self.verts, [], self.faces)
        me.validate()
        uv = me.uv_layers.new(name='UVMap')
        li = 0
        for poly, uvs in zip(me.polygons, self.uvs):
            for k in range(poly.loop_total):
                uv.data[li].uv = uvs[k]
                li += 1
        for poly, smooth, mat in zip(me.polygons, self.smooth, self.mats):
            poly.use_smooth = smooth
            poly.material_index = mat
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for m in materials:
            ob.data.materials.append(m)
        return ob


def leaf_cluster(mesh, centre, radius, r, rects, count, size, mat=1, flat=0.55):
    """Crossed alpha cards forming one foliage clump: three planes at 60° with a slight tilt."""
    cx, cy, cz = centre
    for k in range(count):
        yaw = k * math.pi / count * 2 + r.uniform(-0.35, 0.35)
        tilt = r.uniform(-0.42, 0.42) * flat
        right = Vector((math.cos(yaw), math.sin(yaw), 0))
        up = Vector((-math.sin(yaw) * math.sin(tilt), math.cos(yaw) * math.sin(tilt), math.cos(tilt)))
        off = Vector((r.normal() * radius * 0.35, r.normal() * radius * 0.35, r.normal() * radius * 0.3))
        w = size * (0.8 + r.random() * 0.5)
        h = size * (0.62 + r.random() * 0.45)
        mesh.card(Vector((cx, cy, cz)) + off, w, h, right, up, rects[r.integers(0, len(rects))], mat,
                  mirror=r.random() < 0.5)


def limb(mesh, start, end, r0, r1, sides, bend=(0, 0, 0), segments=3, mat=0):
    pts = []
    for i in range(segments + 1):
        t = i / segments
        p = Vector(start).lerp(Vector(end), t) + Vector(bend) * math.sin(t * math.pi)
        pts.append(p)
    radii = [r0 + (r1 - r0) * (i / segments) for i in range(segments + 1)]
    mesh.tube(pts, radii, sides, mat, uv_rep=max(1, round(r0 * 6)), cap_tip=True)
    return pts


# --------------------------------------------------------------------------------------------------------------
# The six pieces
# --------------------------------------------------------------------------------------------------------------
def cork_oak(lod):
    r = np.random.default_rng(101)
    m = Mesh()
    fine = lod == 0
    sides = 10 if fine else 6
    # gnarled, leaning trunk with a root flare
    trunk = [(0, 0, 0.02), (0.14, 0.05, 0.62), (0.26, 0.10, 1.30), (0.32, 0.06, 1.90), (0.30, 0.02, 2.35)]
    radii = [0.50, 0.36, 0.31, 0.28, 0.25]
    m.tube(trunk, radii, sides, 0, uv_rep=4, cap_base=True, v_scale=1.0)
    fork = Vector((0.30, 0.02, 2.3))
    tips = []
    for i in range(5):
        a = i / 5 * math.pi * 2 + 0.55
        length = 3.0 + r.random() * 0.8
        end = fork + Vector((math.cos(a) * length * 0.66, math.sin(a) * length * 0.66, length * 0.92))
        bend = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.30))
        limb(m, fork, end, 0.24, 0.08, sides, bend, 4 if fine else 2, 0)
        tips.append((end, a))
        if fine:
            for k in range(3):
                t = 0.45 + 0.22 * k
                base = fork.lerp(end, t)
                a2 = a + (0.9 if k % 2 == 0 else -0.9)
                sub = base + Vector((math.cos(a2) * 1.35, math.sin(a2) * 1.35, 0.85 + r.random() * 0.6))
                limb(m, base, sub, 0.09, 0.03, 5, (0.1, 0.1, 0.25), 2, 0)
                tips.append((sub, a2))
    # crown: a broad, flattened dome of clumps, the shape that reads as a cork oak at distance
    crown = Vector((0.3, 0.0, 6.1))
    radial = 3.9 if fine else 3.7
    vertical = 2.55 if fine else 2.45
    spots = []
    n = 44 if fine else 23
    for i in range(n):
        if i < len(tips) * 2:
            end = tips[i % len(tips)][0]
            spots.append((end.x, end.y, end.z + 0.45))
        else:
            a = r.uniform(0, math.pi * 2)
            rr = radial * math.sqrt(r.uniform(0.05, 1.0))
            spots.append((crown.x + math.cos(a) * rr, crown.y + math.sin(a) * rr * 0.9,
                          crown.z + r.uniform(-0.8, 1.0) * vertical * 0.55))
    # a few clumps pushed high to break the dome
    for i in range(5 if fine else 2):
        a = r.uniform(0, math.pi * 2)
        spots.append((crown.x + math.cos(a) * r.uniform(0.4, 1.6), crown.y + math.sin(a) * r.uniform(0.4, 1.6), crown.z + 2.3 + r.random() * 0.5))
    leaf_rects = [(0.004, 0.004, 0.496, 0.996)] * 5 + [(0.504, 0.004, 0.996, 0.996)]
    for s in spots:
        leaf_cluster(m, s, 1.0, r, leaf_rects, 3 if fine else 2, 2.05 if fine else 2.55)
    return m


def iberian_oak(lod):
    r = np.random.default_rng(102)
    m = Mesh()
    fine = lod == 0
    sides = 9 if fine else 6
    trunk = [(0, 0, 0.02), (0.04, 0.03, 0.55), (-0.05, 0.06, 1.15), (-0.09, 0.04, 1.55)]
    m.tube(trunk, [0.34, 0.27, 0.23, 0.20], sides, 0, uv_rep=3, cap_base=True)
    fork = Vector((-0.09, 0.04, 1.5))
    tips = []
    for i in range(5):
        a = i / 5 * math.pi * 2 + 1.2
        length = 2.0 + r.random() * 0.6
        end = fork + Vector((math.cos(a) * length * 0.60, math.sin(a) * length * 0.60, length * 0.82))
        limb(m, fork, end, 0.15, 0.055, sides, (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.3), 4 if fine else 2, 0)
        tips.append(end)
    crown = Vector((-0.1, 0.0, 4.05))
    radial = 2.55 if fine else 2.4
    spots = []
    n = 30 if fine else 18
    for i in range(n):
        if i < len(tips):
            p = tips[i]
            spots.append((p.x, p.y, p.z + 0.4))
        else:
            a = r.uniform(0, math.pi * 2)
            rr = radial * math.sqrt(r.uniform(0.05, 1.0))
            spots.append((crown.x + math.cos(a) * rr, crown.y + math.sin(a) * rr, crown.z + r.uniform(-0.55, 0.75)))
    leaf_rects = [(0.504, 0.004, 0.996, 0.996)] * 5 + [(0.004, 0.004, 0.496, 0.996)]
    for s in spots:
        leaf_cluster(m, s, 0.85, r, leaf_rects, 3 if fine else 2, 1.35 if fine else 1.9)
    return m


def heather(lod):
    r = np.random.default_rng(103)
    m = Mesh()
    fine = lod == 0
    stems = 9 if fine else 5
    for i in range(stems):
        a = i / stems * math.pi * 2 + r.uniform(-0.3, 0.3)
        lean = r.uniform(0.25, 0.55)
        top = Vector((math.cos(a) * lean, math.sin(a) * lean, r.uniform(0.30, 0.52)))
        pts = [Vector((0, 0, 0)), Vector((top.x * 0.35, top.y * 0.35, top.z * 0.45)), top]
        m.tube(pts, [0.014, 0.009, 0.004], 4, 0, uv_rep=1, cap_tip=True)
        # foliage tufts down the upper stem, so the clump reads as a mound instead of bare sticks
        for k in range(4 if fine else 2):
            t = 0.55 + 0.16 * k
            p = Vector((top.x * t, top.y * t, top.z * (0.55 + 0.16 * k)))
            off = Vector((r.normal() * 0.14, r.normal() * 0.14, r.normal() * 0.06))
            leaf_cluster(m, p + off, 0.2, r, [(0.004, 0.004, 0.496, 0.996)], 2 if fine else 1,
                         0.58 if fine else 0.66, mat=0, flat=0.9)
    for k in range(9 if fine else 5):
        a = r.uniform(0, math.pi * 2)
        d = r.uniform(0.08, 0.5)
        leaf_cluster(m, (math.cos(a) * d, math.sin(a) * d, 0.14 + r.random() * 0.2), 0.2, r,
                     [(0.004, 0.004, 0.496, 0.996)], 2 if fine else 1, 0.5, mat=0, flat=1.0)
    return m


def fern(lod):
    r = np.random.default_rng(104)
    m = Mesh()
    fine = lod == 0
    n = 12 if fine else 8
    for i in range(n):
        a = i / n * math.pi * 2 + r.uniform(-0.12, 0.12)
        length = r.uniform(0.85, 1.15)
        lean = r.uniform(0.4, 0.72)
        segs = 5 if fine else 3
        pts = []
        for k in range(segs + 1):
            t = k / segs
            pts.append(Vector((math.cos(a) * length * lean * t,
                               math.sin(a) * length * lean * t,
                               0.03 + length * t * (0.95 - 0.55 * t * lean))))
        # ribbon: width across the frond, tapering; the fern texture already holds the pinnae
        for k in range(segs):
            p0, p1 = pts[k], pts[k + 1]
            t0, t1 = k / segs, (k + 1) / segs
            w0 = 0.24 * (1 - t0) ** 0.7 + 0.03
            w1 = 0.24 * (1 - t1) ** 0.7 + 0.03
            side = Vector((-math.sin(a), math.cos(a), 0))
            v0, v1 = t0 * 0.96, t1 * 0.96
            a0, a1 = p0 - side * w0 / 2, p0 + side * w0 / 2
            b0, b1 = p1 + side * w1 / 2, p1 - side * w1 / 2
            m.add_quad(a0, a1, b0, b1, [(0.504, v0), (0.996, v0), (0.996, v1), (0.504, v1)], 0, False)
            m.add_quad(b1, b0, a1, a0, [(0.996, v1), (0.504, v1), (0.996, v0), (0.504, v0)], 0, False)
        # back face for the underside of the frond
    return m


def rock_object(lod, kind, seed):
    """Granite boulder or outcrop: deformed icospheres cut by fracture planes and box-project UVs."""
    r = np.random.default_rng(seed)

    def boulder(subdiv, scale, lean=(0, 0, 0), planes=2):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        bm.verts.ensure_lookup_table()
        for v in bm.verts:
            n = v.co.normalized()
            big = mnoise.noise(n * 1.5 + Vector((7.1, 2.3, 5.7)))
            small = mnoise.noise(n * 4.2 + Vector((1.7, 8.2, 0.9)))
            grain = mnoise.noise(n * 9.0 + Vector((3.3, 0.6, 4.4)))
            k = 1.0 + 0.30 * big + 0.14 * small + 0.05 * grain
            v.co = n * k
        bm.normal_update()
        # fracture planes: flatten random facets as granite does when it splits
        for p in range(planes):
            a = r.uniform(0, math.pi * 2)
            nrm = Vector((math.cos(a) * 0.85, math.sin(a) * 0.85, r.uniform(-0.35, 0.45))).normalized()
            d = 0.42 + r.random() * 0.18
            for v in bm.verts:
                s = v.co.dot(nrm)
                if s > d:
                    v.co -= nrm * (s - d)
        for v in bm.verts:
            v.co.x *= scale[0]
            v.co.y *= scale[1]
            v.co.z *= scale[2]
            v.co += Vector(lean)
        # rest on the ground, centred on x/y
        zs = [v.co.z for v in bm.verts]
        xs = [v.co.x for v in bm.verts]
        ys = [v.co.y for v in bm.verts]
        dz = min(zs)
        cx = (min(xs) + max(xs)) / 2
        cy = (min(ys) + max(ys)) / 2
        for v in bm.verts:
            v.co -= Vector((cx, cy, dz))
        me = bpy.data.meshes.new('tmp')
        bm.to_mesh(me)
        bm.free()
        verts = [v.co.copy() for v in me.vertices]
        polys = [list(p.vertices) for p in me.polygons]
        poly_normals = [p.normal.copy() for p in me.polygons]
        bpy.data.meshes.remove(me)
        return verts, polys, poly_normals

    m = Mesh()
    if kind == 'boulder':
        parts = [(200, (0.95, 0.82, 0.78), (0, 0, 0), 3)]
        hs = 1.0
        vs = 1.0
    else:
        parts = [
            (180, (0.88, 0.62, 0.60), (-1.20, 0.30, 0), 2),
            (180, (0.66, 0.54, 0.58), (0.25, -0.55, 0), 2),
            (150, (0.42, 0.46, 0.44), (1.35, 0.50, 0), 3),
            (120, (0.34, 0.32, 0.26), (-0.35, 1.05, 0), 2),
            (90, (0.48, 0.38, 0.22), (0.25, -1.15, 0), 2),
            # a leaning split slab, the block that gives an Iberian tor its stepped silhouette
            (130, (0.55, 0.34, 0.92), (-0.65, -0.55, 0), 3),
            (100, (0.26, 0.34, 0.55), (1.05, -0.85, 0), 2),
        ]
        hs = 2.40
        vs = 1.30
    for seed_i, scale, lean, planes in parts:
        subdiv = (4 if lod == 0 else 3) if kind == 'boulder' else (3 if lod == 0 else 2)
        scale = (scale[0] * hs, scale[1] * hs, scale[2] * vs)
        lean = (lean[0] * hs, lean[1] * hs, lean[2] * vs)
        verts, polys, normals = boulder(subdiv, scale, lean, planes)
        base = len(m.verts)
        m.verts.extend([tuple(v) for v in verts])
        for poly, nrm in zip(polys, normals):
            ax = max(range(3), key=lambda k: abs(nrm[k]))
            uvlist = []
            for vi in poly:
                v = verts[vi]
                if ax == 2:
                    uv = (v.x / 1.7, v.y / 1.7)
                elif ax == 0:
                    uv = (v.y / 1.7, v.z / 1.7)
                else:
                    uv = (v.x / 1.7, v.z / 1.7)
                uvlist.append(uv)
            m.faces.append(tuple(base + i for i in poly))
            m.uvs.append(uvlist)
            m.smooth.append(True)
            m.mats.append(0)
    return m


# --------------------------------------------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------------------------------------------
def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def main():
    global rng
    clear()
    print('textures ->', TEX_DIR)

    bark_cork_c, bark_cork_n = bark('cork')
    bark_oak_c, bark_oak_n = bark('oak', 512)
    leaf_c, leaf_a, leaf_h = leaf_tile('cork')
    holm_c, holm_a, holm_h = leaf_tile('holm')
    leaf_atlas = np.zeros((512, 1024, 3))
    leaf_alpha = np.zeros((512, 1024))
    leaf_height = np.zeros((512, 1024))
    leaf_atlas[:, :512] = leaf_c
    leaf_atlas[:, 512:] = holm_c
    leaf_alpha[:, :512] = leaf_a
    leaf_alpha[:, 512:] = holm_a
    leaf_height[:, :512] = leaf_h
    leaf_height[:, 512:] = holm_h
    print('DEBUG leaf alpha', leaf_alpha.min(), leaf_alpha.mean(), leaf_alpha.max(),
          'frac>0.5', float((leaf_alpha > 0.5).mean()))
    print('DEBUG leaf rgb mean', leaf_atlas.reshape(-1, 3).mean(axis=0))
    leaf_c_img = image('env_leaves_color', leaf_atlas, leaf_alpha)
    leaf_n_img = image('env_leaves_normal', sobel_normal(norm01(leaf_height), 1.2), colorspace='Non-Color')

    hea_c, hea_a, hea_h = understory_tile('heather')
    fer_c, fer_a, fer_h = understory_tile('fern')
    under_atlas = np.zeros((512, 1024, 3))
    under_alpha = np.zeros((512, 1024))
    under_height = np.zeros((512, 1024))
    under_atlas[:, :512] = hea_c
    under_atlas[:, 512:] = fer_c
    under_alpha[:, :512] = hea_a
    under_alpha[:, 512:] = fer_a
    under_height[:, :512] = hea_h
    under_height[:, 512:] = fer_h
    under_c_img = image('env_understory_color', under_atlas, under_alpha)
    under_n_img = image('env_understory_normal', sobel_normal(norm01(under_height), 1.0), colorspace='Non-Color')

    gran_c, gran_n = granite(1024)

    mats = {
        'bark_cork': make_material('M_env_bark_cork', bark_cork_c, bark_cork_n, 0.92),
        'bark_oak': make_material('M_env_bark_oak', bark_oak_c, bark_oak_n, 0.95),
        'leaves': make_material('M_env_leaves', leaf_c_img, leaf_n_img, 0.68, alpha_clip=True),
        'understory': make_material('M_env_understory', under_c_img, under_n_img, 0.9, alpha_clip=True),
        'granite': make_material('M_env_granite', gran_c, gran_n, 0.95),
    }

    ASSETS = {
        'cork_oak': ('Cork oak (Quercus suber)', cork_oak, [mats['bark_cork'], mats['leaves']]),
        'iberian_oak': ('Iberian oak (Quercus faginea)', iberian_oak, [mats['bark_oak'], mats['leaves']]),
        'heather': ('Heather clump (Erica / Calluna)', heather, [mats['understory']]),
        'fern': ('Bracken fern (Pteridium aquilinum)', fern, [mats['understory']]),
        'granite_boulder': ('Granite boulder', lambda lod: rock_object(lod, 'boulder', 201), [mats['granite']]),
        'granite_outcrop': ('Granite outcrop', lambda lod: rock_object(lod, 'outcrop', 202), [mats['granite']]),
    }
    info = {}
    for aid, (label, fn, material_list) in ASSETS.items():
        for lod in (0, 1):
            mesh = fn(lod)
            # every piece sits on its pivot: base at z = 0, centred on x/y where the footprint is
            zmin = min(v[2] for v in mesh.verts)
            for i, v in enumerate(mesh.verts):
                mesh.verts[i] = (v[0], v[1], v[2] - zmin)
            ob = mesh.to_object(f'env_{aid}_LOD{lod}', material_list)
            bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
            lo = [min(v[i] for v in bb) for i in range(3)]
            hi = [max(v[i] for v in bb) for i in range(3)]
            tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            info[f'{aid}_LOD{lod}'] = {'label': label, 'tris': tris,
                                       'size': [round(hi[i] - lo[i], 3) for i in range(3)],
                                       'min': [round(v, 3) for v in lo], 'max': [round(v, 3) for v in hi]}
            print(f'{aid} LOD{lod}: {tris} tri  {hi[0]-lo[0]:.2f} x {hi[1]-lo[1]:.2f} x {hi[2]-lo[2]:.2f} m')

    # presentation bench: cameras, light and a floor for the review renders
    bench = bpy.data.collections.new('bench')
    bpy.context.scene.collection.children.link(bench)
    floor_me = bpy.data.meshes.new('bench_floor')
    floor_me.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    floor = bpy.data.objects.new('bench_floor', floor_me)
    fmat = bpy.data.materials.new('M_bench_floor')
    fmat.use_nodes = True
    bsdf = fmat.node_tree.nodes.get('Principled BSDF')
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.20, 0.19, 0.17, 1)
        bsdf.inputs['Roughness'].default_value = 0.95
    floor.data.materials.append(fmat)
    bench.objects.link(floor)
    cam_data = bpy.data.cameras.new('cam_asset')
    cam = bpy.data.objects.new('cam_asset', cam_data)
    bench.objects.link(cam)
    cam.data.lens = 62
    bpy.context.scene.camera = cam
    for name, loc, energy, colour in (('key', (-4.5, -6.0, 7.0), 1400, (1.0, 0.94, 0.82)),
                                      ('fill', (5.5, -3.0, 3.2), 300, (0.66, 0.76, 0.92)),
                                      ('rim', (1.5, 6.0, 5.5), 500, (1.0, 0.97, 0.9))):
        ld = bpy.data.lights.new(name, 'AREA')
        ld.energy = energy
        ld.size = 4.0
        ld.color = colour
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = (math.atan2(math.hypot(loc[0], loc[1]), loc[2]), 0, math.atan2(loc[1], loc[0]) + math.pi / 2)
        bench.objects.link(lo)
    bpy.context.scene.world = bpy.data.worlds.new('World')
    bpy.context.scene.world.use_nodes = True
    bg = bpy.context.scene.world.node_tree.nodes.get('Background')
    if bg:
        bg.inputs[0].default_value = (0.30, 0.33, 0.34, 1)
        bg.inputs[1].default_value = 0.75
    bpy.context.scene.render.engine = 'CYCLES'
    bpy.context.scene.cycles.device = 'CPU'
    bpy.context.scene.cycles.samples = 32
    bpy.context.scene.render.resolution_x = 960
    bpy.context.scene.render.resolution_y = 720

    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT_BLEND))
    print('saved', OUT_BLEND)
    for k, v in info.items():
        print('MEASURE', k, v)


main()
