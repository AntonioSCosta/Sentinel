"""assets/vau/v_panel.png: the dialogue panel's ground, smoke-darkened hide with a thin bronze line, as a 9-patch (margins 12).
The middle tiles. python tools/village_art/panel.py"""
from pathlib import Path

import numpy as np
from PIL import Image

W, H, M = 152, 152, 12
rng = np.random.default_rng(147)


def cloud(n, w, h):
    """Smooth noise that tiles."""
    a = Image.fromarray((np.tile(rng.random((n, n)), (3, 3)) * 255).astype("uint8")).resize((w * 3, h * 3), Image.BICUBIC)
    return np.asarray(a).astype(float)[h:2 * h, w:2 * w] / 255


iw, ih = W - 2 * M, H - 2 * M
v = (cloud(4, iw, ih) - .5) * 5 + (cloud(13, iw, ih) - .5) * 4 + (rng.random((ih, iw)) - .5) * 3
for _ in range(26):                                     # pores and creases of the hide
    x, y, n = rng.integers(iw), rng.integers(ih), rng.integers(3, 9)
    for i in range(n):
        v[(y + i // 3) % ih, (x + i) % iw] -= 3
v = np.pad(v, M, mode="wrap")
img = np.zeros((H, W, 4))
for c, base in enumerate((27, 23, 19)):
    img[..., c] = base + v * (1.0, .92, .8)[c]
img[..., 3] = 240
edge = np.minimum.reduce([*np.meshgrid(np.minimum(np.arange(W), np.arange(W)[::-1]), np.minimum(np.arange(H), np.arange(H)[::-1]))])
img[edge == 0] = (10, 8, 7, 240)
img[edge == 4, :3] = np.array((112, 88, 54)) + v[edge == 4][:, None] * 3
img[edge == 5, :3] *= .72
for cy in (4, H - 5):                                   # the line is pinned at the corners
    for cx in (4, W - 5):
        img[cy - 1:cy + 2, cx - 1:cx + 2, :3] = (150, 120, 74)
        img[cy, cx, :3] = (60, 46, 30)
Image.fromarray(np.clip(img, 0, 255).astype("uint8")).save(Path(__file__).resolve().parents[2] / "assets/vau/v_panel.png")
