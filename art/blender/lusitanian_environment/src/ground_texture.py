"""Generates the presentation scene's ground detail texture (colour + normal), tileable.

  blender -b --factory-startup -P ground_texture.py -- <output dir>

This is scene dressing, not one of the six prototype assets: dried grass, bare soil, small stones and leaf litter at
1 m detail. Original, generated here in numpy, no scans.
"""
import math
import os
import sys

import bpy
import numpy as np

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT = ARGS[0]
os.makedirs(OUT, exist_ok=True)
S = 1024


def norm01(a):
    return (a - a.min()) / max(1e-9, a.max() - a.min())


def smoothstep(e0, e1, x):
    den = e1 - e0
    if abs(den) < 1e-9:
        den = 1e-9
    t = np.clip((x - e0) / den, 0, 1)
    return t * t * (3 - 2 * t)


def fbm(w, h, beta, seed):
    r = np.random.default_rng(seed)
    F = np.fft.fft2(r.standard_normal((h, w)))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1
    F = F / (f ** beta)
    F[0, 0] = 0
    return norm01(np.real(np.fft.ifft2(F)))


def save(name, rgb, colorspace='sRGB', alpha=None, normal=False):
    h, w = rgb.shape[:2]
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = rgb
    if alpha is not None:
        rgba[..., 3] = alpha
    img = bpy.data.images.new(name, width=w, height=h, alpha=alpha is not None)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = os.path.join(OUT, name + '.png')
    img.file_format = 'PNG'
    img.save()


ys, xs = np.mgrid[0:S, 0:S]
px, py = xs + 0.5, ys + 0.5

base = fbm(S, S, 2.1, 91)
patch = fbm(S, S, 1.25, 92)
fine = fbm(S, S, 0.9, 93)

# dry grass ↔ bare soil patches
soil = np.array([0.46, 0.38, 0.25])
grass = np.array([0.42, 0.47, 0.21])
mix = smoothstep(0.24, 0.62, patch)
rgb = soil + (grass - soil) * mix[..., None]
rgb *= (0.88 + 0.2 * base[..., None]) * (0.94 + 0.12 * fine[..., None])
# scattered pale dry blades and darker litter
litter = smoothstep(0.66, 0.86, fbm(S, S, 0.75, 94))
rgb = rgb * (1 - 0.35 * litter[..., None]) + np.array([0.20, 0.15, 0.09]) * 0.35 * litter[..., None]

rng = np.random.default_rng(95)
height = 0.3 * base + 0.2 * fine

def draw_stroke(x, y, ex, ey, rad, colour, h):
    """Draw one short grass blade or pebble inside its own bounding box (the tile is 1024², so no full-frame loops)."""
    x0 = int(max(0, min(x, ex) - rad - 2))
    x1 = int(min(S, max(x, ex) + rad + 3))
    y0 = int(max(0, min(y, ey) - rad - 2))
    y1 = int(min(S, max(y, ey) + rad + 3))
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    lx = xx + 0.5
    ly = yy + 0.5
    vx, vy = ex - x, ey - y
    l2 = max(1e-6, vx * vx + vy * vy)
    t = np.clip(((lx - x) * vx + (ly - y) * vy) / l2, 0, 1)
    d = np.hypot(lx - (x + t * vx), ly - (y + t * vy))
    m = smoothstep(rad + 0.6, rad - 0.6, d) * 0.85
    if m.max() <= 0:
        return
    sub = rgb[y0:y1, x0:x1]
    rgb[y0:y1, x0:x1] = sub * (1 - m[..., None]) + np.array(colour)[None, None, :] * m[..., None]
    height[y0:y1, x0:x1] = np.maximum(height[y0:y1, x0:x1], m * h)

# grass strokes: short blades at random angles
for i in range(2400):
    x, y = rng.uniform(0, S), rng.uniform(0, S)
    a = rng.uniform(0, math.pi)
    ln = rng.uniform(4, 15) * (0.7 + 0.6 * rng.random())
    draw_stroke(x, y, x + math.cos(a) * ln, y + math.sin(a) * ln, rng.uniform(0.6, 1.5),
                np.array([0.50, 0.54, 0.25]) * rng.uniform(0.8, 1.15), 0.8)
# pebbles and grit
for i in range(1500):
    x, y = rng.uniform(0, S), rng.uniform(0, S)
    r = rng.uniform(0.7, 2.6)
    draw_stroke(x, y, x + 0.01, y + 0.01, r, np.array([0.56, 0.54, 0.48]) * rng.uniform(0.75, 1.1), 0.9)

rgb = np.clip(rgb, 0, 1)
save('ground_color', rgb)
gy, gx = np.gradient(height)
nx = -gx * 2.0
ny = -gy * 2.0
nz = np.ones_like(height)
l = np.sqrt(nx * nx + ny * ny + nz * nz)
normal = np.stack([nx / l, ny / l, nz / l], axis=-1) * 0.5 + 0.5
save('ground_normal', normal, colorspace='Non-Color')
print('wrote', OUT)
