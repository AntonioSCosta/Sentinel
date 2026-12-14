"""Generate seamless PBR samples for the draperies, iron links and hammered bronze."""

import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image
from pathlib import Path

out = Path(__file__).parent / "tiles"
out.mkdir(exist_ok=True)
rng = np.random.default_rng(147)


def noise(s):
    a = gaussian_filter(rng.normal(size=x.shape), s, mode="wrap")
    return a / a.std()


def tile(name, alb, h, depth):
    def write(s, a):
        Image.fromarray(np.uint8(np.clip(a * 255, 0, 255))).save(out / (name + s + ".png"))

    write("_c", alb)
    dx, dy = [(np.roll(h, 1, i) - np.roll(h, -1, i)) * depth for i in [1, 0]]
    n = np.stack((dx, -dy, np.ones_like(h)), axis=2)
    write("_n", 0.5 + 0.5 * n / np.linalg.norm(n, axis=2)[:, :, None])


def grid(n):
    global x, y
    y, x = np.mgrid[:n, :n] / n


grid(512)
u = x * 16
v = y * 24
a = noise(0.62)
h = np.zeros_like(u)
lum = np.zeros_like(u)
for j in range(-1, 2):
    row = np.floor(v) + j
    t = v - row - 0.5
    s = (u - 0.5 * row) % 1 - 0.5
    r = np.sqrt(((s + 0.115 * t * (-1.0) ** row) / 0.45) ** 2 + (t / 0.88) ** 2)
    wire = np.sqrt(np.clip(1 - ((r - 1) / 0.224) ** 2, 0, 1))
    mask = wire > 0
    h = np.where(mask, 0.25 + wire * 0.68 + 0.10 * t, h)
    lum = np.where(mask, 0.36 + wire * 0.43 - 0.15 * t + 0.05 * np.sin(row * 1.57), lum)
tile("links", np.clip(0.12 + lum + 0.028 * a + 0.024 * noise(4), 0.06, 1), h + 0.013 * a, 2.1)
grid(256)
a = noise(0.35)
b = noise(2)
c = noise(9)
twist = np.sin(2 * np.pi * (x * 47 + y * 3)) * np.sin(2 * np.pi * (y * 51 - x * 2))
tile(
    "wool",
    0.84 + 0.073 * a + 0.046 * b + 0.039 * c + 0.036 * twist,
    0.31 * a + 0.2 * b + 0.36 * twist,
    0.32,
)
tile(
    "patina",
    0.85 + 0.028 * a + 0.046 * b + 0.043 * c - 0.23 * np.maximum(0, noise(1) - 1.8),
    0.07 * a + 0.1 * b + 0.3 * c,
    0.35,
)
