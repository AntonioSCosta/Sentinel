"""Bake original granite boulders rolling in eight directions.

Run with Python, NumPy, SciPy and Pillow. No external model or image assets
are used. Each cell is an orthographic render of a solid irregular mesh;
light stays fixed in world space while the boulder tumbles.
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageFilter
from scipy.spatial import ConvexHull

CELL, FRAMES, DIRECTIONS, VARIANTS = 48, 24, 8, 3
PROJECTION_Y, PROJECTION_Z = .78, math.sqrt(1 - .78 ** 2)
LIGHT = np.array([-.61, -.49, .85])
LIGHT /= np.linalg.norm(LIGHT)
CAMERA = np.array([0., PROJECTION_Z, PROJECTION_Y])
PIXELS = np.stack(np.meshgrid(np.arange(CELL) + .5, np.arange(CELL) + .5), axis=-1)


def mesh(variant):
    rng = np.random.default_rng(433 + variant * 47)
    points = []
    for i in range(52):
        z = 1 - 2 * (i + .5) / 52
        a = i * 2.39996323
        r = math.sqrt(1 - z * z)
        p = np.array([r * math.cos(a), r * math.sin(a), z])
        p *= rng.uniform(.86, 1.12)
        p *= np.array([[1.03, .86, .98], [.87, 1.07, .94], [1.12, .91, .86]][variant])
        points.append(p)
    points = np.array(points)
    faces = ConvexHull(points).simplices
    tones = rng.uniform(-9, 9, len(faces))
    return points, faces, tones


def rotate(points, axis, theta):
    c, s = math.cos(theta), math.sin(theta)
    return points * c + np.cross(axis, points) * s + np.outer(points @ axis, axis) * (1 - c)


def render(points, faces, tones, direction, phase, variant):
    theta = direction * math.tau / DIRECTIONS
    travel = np.array([math.cos(theta), math.sin(theta) / PROJECTION_Y, 0.])
    travel /= np.linalg.norm(travel)
    axis = np.cross(np.array([0., 0., 1.]), travel)
    rotated = rotate(points, axis, phase * math.tau / FRAMES + variant * .63)
    # Projection preserves the terrain's three-quarter view.
    projected = np.column_stack((rotated[:, 0], rotated[:, 1] * PROJECTION_Y - rotated[:, 2] * PROJECTION_Z)) * 18 + CELL / 2
    depth = rotated @ CAMERA
    zbuf = np.full((CELL, CELL), -np.inf)
    out = np.zeros((CELL, CELL, 4), dtype=np.uint8)
    for index, ids in enumerate(faces):
        v = rotated[ids]
        normal = np.cross(v[1] - v[0], v[2] - v[0])
        if np.dot(normal, v.mean(axis=0)) < 0:
            normal = -normal
        normal /= np.linalg.norm(normal)
        if np.dot(normal, CAMERA) <= 0:
            continue
        a, b, c = projected[ids]
        ab, ac = b - a, c - a
        det = ab[0] * ac[1] - ab[1] * ac[0]
        if abs(det) < 1e-8:
            continue
        p = PIXELS - a
        u = (p[:, :, 0] * ac[1] - p[:, :, 1] * ac[0]) / det
        w = (ab[0] * p[:, :, 1] - ab[1] * p[:, :, 0]) / det
        z = depth[ids[0]] + u * (depth[ids[1]] - depth[ids[0]]) + w * (depth[ids[2]] - depth[ids[0]])
        mask = (u >= -.001) & (w >= -.001) & (u + w <= 1.001) & (z > zbuf)
        if not mask.any():
            continue
        zbuf[mask] = z[mask]
        # Material-space grain and veins turn WITH the rock, not the lighting.
        local = points[ids[0]] + u[:, :, None] * (points[ids[1]] - points[ids[0]]) + w[:, :, None] * (points[ids[2]] - points[ids[0]])
        grain = (np.sin(local @ np.array([74.7, 31.9, 51.2])) * np.sin(local @ np.array([53.2, 87.6, 28.5]))) * 11
        veins = np.maximum(0, np.cos(local @ np.array([18.2, 5.2, 21.3])) - .86) * 55
        diffuse = max(0, np.dot(normal, LIGHT))
        shade = 0.52 + diffuse * .66
        base = np.array([[151, 145, 130], [149, 151, 143], [167, 155, 137]][variant])
        rgb = base * shade + tones[index] + grain[:, :, None] + veins[:, :, None]
        out[mask, :3] = np.clip(rgb[mask], 0, 255).astype(np.uint8)
        out[mask, 3] = 255
    # A thin, restrained outline, similar to the terrain's pixel-art edges.
    img = Image.fromarray(out)
    alpha = img.getchannel("A")
    outline = Image.new("RGBA", (CELL, CELL), (55, 53, 47, 255))
    outline.putalpha(alpha.filter(ImageFilter.MaxFilter(3)))
    outline.alpha_composite(img)
    return outline


def main():
    atlas = Image.new("RGBA", (CELL * FRAMES, CELL * VARIANTS * DIRECTIONS))
    for variant in range(VARIANTS):
        points, faces, tones = mesh(variant)
        for direction in range(DIRECTIONS):
            for frame in range(FRAMES):
                atlas.paste(render(points, faces, tones, direction, frame, variant),
                            (frame * CELL, (variant * DIRECTIONS + direction) * CELL))
    path = Path(__file__).resolve().parents[1] / "assets/vau/rockfall_roll.png"
    atlas.quantize(colors=160, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).save(path, optimize=True)
    print(path, atlas.size)


if __name__ == "__main__":
    main()
