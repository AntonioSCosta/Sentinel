"""Procedural chainmail tiles: a colour map and a matching normal map.

The rings are drawn once into a tiling 512 px texture, so the shirt needs only
UVs and a normal map instead of thousands of ring meshes.
"""

import os

import bpy
import numpy as np

SIZE = 512
PERIOD = 64.0
RING_R = 21.0
WIRE = 7.0


def _ring_height():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    h = np.zeros((SIZE, SIZE), np.float32)
    half = SIZE * 0.5
    for row in range(int(SIZE / PERIOD) + 1):
        for col in range(int(SIZE / PERIOD) + 1):
            cx = col * PERIOD + (PERIOD * 0.5 if row % 2 else 0.0)
            cy = row * PERIOD
            dx = ((xx - cx + half) % SIZE) - half
            dy = ((yy - cy + half) % SIZE) - half
            d = np.sqrt(dx * dx + dy * dy)
            # torus profile: rounded wire circling a hole
            ring = np.clip(1.0 - np.abs(d - RING_R) / (WIRE * 0.5), 0.0, 1.0)
            h = np.maximum(h, ring ** 0.6)
    return h


def _normal_from_height(h, strength=2.2):
    dx = np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
    dy = np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / ln, ny / ln, nz / ln], axis=-1) * 0.5 + 0.5


def _save(rgb, path, srgb):
    img = bpy.data.images.new(os.path.basename(path), SIZE, SIZE, alpha=False)
    img.colorspace_settings.name = 'sRGB' if srgb else 'Non-Color'
    flat = np.empty((SIZE, SIZE, 4), np.float32)
    flat[..., :3] = rgb
    flat[..., 3] = 1.0
    img.pixels.foreach_set(flat.ravel())
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)


def ensure(textures_dir):
    """Write the tiles once and return (colour_path, normal_path)."""
    os.makedirs(textures_dir, exist_ok=True)
    colour = os.path.join(textures_dir, "chainmail_colour.png")
    normal = os.path.join(textures_dir, "chainmail_normal.png")
    if os.path.exists(colour) and os.path.exists(normal):
        return colour, normal
    h = _ring_height()
    # dark iron with a cool grey highlight on the wire crown
    base = np.array([0.052, 0.050, 0.048], np.float32)
    crown = np.array([0.30, 0.30, 0.31], np.float32)
    rgb = base + (crown - base) * (h[..., None] ** 1.5)
    _save(rgb, colour, srgb=True)
    _save(_normal_from_height(h), normal, srgb=False)
    print("CHAINMAIL", colour, normal)
    return colour, normal
