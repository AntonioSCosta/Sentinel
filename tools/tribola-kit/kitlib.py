"""Shared procedural geometry, PBR texture and GLB export helpers for the Tribola kit.

The kit is authored in metres, Y up, +Z forward.  Every mesh is built from
primitives or swept profiles so the source is reproducible without Blender.
Textures are generated deterministically from a seed and embedded in the GLB.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable

import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import Polygon
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals

TAU = math.tau
ROOT = Path(__file__).resolve().parents[2]
TEXTURE_DIR = ROOT / "assets" / "tribola-military-kit" / "textures"
MODEL_DIR = ROOT / "assets" / "tribola-military-kit" / "models"


# ---------------------------------------------------------------------------
# deterministic texture noise
# ---------------------------------------------------------------------------

def _rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def _value_noise(size: int, cells: int, seed: int) -> np.ndarray:
    """Smooth tileable value noise in 0..1."""
    rng = _rng(seed)
    small = rng.random((cells, cells), dtype=np.float32)
    # wrap the small grid so the result is tileable
    small = np.pad(small, ((0, 1), (0, 1)), mode="wrap")
    im = Image.fromarray((small * 255).astype(np.uint8), mode="L")
    im = im.resize((size, size), Image.Resampling.BICUBIC)
    a = np.asarray(im, dtype=np.float32) / 255.0
    return a


def _fbm(size: int, seed: int, octaves: int = 5, base: int = 4) -> np.ndarray:
    out = np.zeros((size, size), dtype=np.float32)
    weight = 0.0
    for i in range(octaves):
        cells = base * (2 ** i)
        w = 1.0 / (1.6 ** i)
        out += w * _value_noise(size, cells, seed + i * 17)
        weight += w
    return np.clip(out / weight, 0.0, 1.0)


def _normal_from_height(height: np.ndarray, strength: float = 2.0) -> Image.Image:
    """Convert a scalar height field to a tangent-space normal map."""
    h = height.astype(np.float32)
    dx = np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
    dy = np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([(nx / ln * 0.5 + 0.5), (ny / ln * 0.5 + 0.5), (nz / ln * 0.5 + 0.5)], axis=-1)
    return Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), mode="RGB")


def _tint(base: tuple[int, int, int], variation: np.ndarray, amount: float = 1.0) -> np.ndarray:
    b = np.array(base, dtype=np.float32)
    v = (variation[..., None] - 0.5) * 2.0 * amount
    return np.clip(b[None, None, :] * (1.0 + v), 0, 255)


def _scratch_mask(size: int, seed: int, count: int = 60) -> np.ndarray:
    rng = _rng(seed)
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x = rng.uniform(0, size)
        y = rng.uniform(0, size)
        length = rng.uniform(size * 0.02, size * 0.16)
        angle = rng.normal(0.0, 0.22) + (math.pi / 2 if rng.random() < 0.45 else 0.0)
        x2 = x + math.cos(angle) * length
        y2 = y + math.sin(angle) * length
        d.line((x, y, x2, y2), fill=int(rng.uniform(35, 125)), width=int(rng.choice([1, 1, 1, 2])))
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    return np.asarray(im, dtype=np.float32) / 255.0


def _save_texture(name: str, color: Image.Image, normal: Image.Image | None = None) -> dict:
    TEXTURE_DIR.mkdir(parents=True, exist_ok=True)
    cp = TEXTURE_DIR / f"{name}_color.png"
    color.save(cp, optimize=True)
    out = {"color": cp}
    if normal is not None:
        npth = TEXTURE_DIR / f"{name}_normal.png"
        normal.save(npth, optimize=True)
        out["normal"] = npth
    return out


def make_metal_texture(name: str, base: tuple[int, int, int], seed: int,
                       size: int = 512, patina: tuple[int, int, int] | None = None) -> dict:
    n = _fbm(size, seed, octaves=6, base=5)
    scratches = _scratch_mask(size, seed + 1, count=90)
    height = np.clip(n * 0.65 + scratches * 0.55, 0, 1)
    col = _tint(base, n, 0.24)
    if patina is not None:
        p = _fbm(size, seed + 7, octaves=4, base=7)
        mask = np.clip((p - 0.55) * 2.4, 0, 1)[..., None]
        col = col * (1 - mask * 0.55) + np.array(patina, dtype=np.float32)[None, None, :] * (mask * 0.55)
    # bright worn scratches and dark pits
    col = col * (1.0 + scratches[..., None] * 0.18)
    pits = np.clip((_fbm(size, seed + 11, octaves=4, base=11) - 0.72) * 4.0, 0, 1)[..., None]
    col = col * (1.0 - pits * 0.35)
    color = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), mode="RGB")
    normal = _normal_from_height(height, strength=1.4)
    return _save_texture(name, color, normal)


def make_wood_texture(name: str, base: tuple[int, int, int], seed: int, size: int = 512) -> dict:
    x = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[None, :]
    y = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[:, None]
    n = _fbm(size, seed, octaves=5, base=5)
    grain = 0.5 + 0.5 * np.sin((x * 38 + y * 1.5 + n * 4.2) * TAU)
    grain = grain ** 1.8
    fine = _fbm(size, seed + 3, octaves=3, base=30)
    height = np.clip(grain * 0.55 + fine * 0.45, 0, 1)
    col = _tint(base, grain * 0.55 + fine * 0.45, 0.28)
    # darker rays and a few knots
    col *= (1.0 - np.clip((grain - 0.72) * 1.6, 0, 0.25))[..., None]
    color = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), mode="RGB")
    normal = _normal_from_height(height, strength=1.1)
    return _save_texture(name, color, normal)


def make_leather_texture(name: str, base: tuple[int, int, int], seed: int, size: int = 512) -> dict:
    n = _fbm(size, seed, octaves=6, base=9)
    pebble = _fbm(size, seed + 2, octaves=3, base=26)
    height = np.clip(n * 0.6 + pebble * 0.4, 0, 1)
    col = _tint(base, n, 0.20)
    # pores and scuffs
    pores = np.clip((pebble - 0.66) * 3.2, 0, 1)[..., None]
    col *= (1.0 - pores * 0.28)
    color = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), mode="RGB")
    normal = _normal_from_height(height, strength=2.2)
    return _save_texture(name, color, normal)


def make_plume_texture(name: str, base: tuple[int, int, int], seed: int, size: int = 512) -> dict:
    x = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[None, :]
    y = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[:, None]
    n = _fbm(size, seed, octaves=4, base=6)
    strands = 0.5 + 0.5 * np.sin((x * 180 + n * 8) * TAU)
    height = np.clip(strands * 0.7 + n * 0.3, 0, 1)
    col = _tint(base, strands * 0.6 + n * 0.4, 0.30)
    color = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), mode="RGB")
    normal = _normal_from_height(height, strength=2.8)
    return _save_texture(name, color, normal)


def make_roman_shield_texture(size: int = 1024) -> dict:
    rng = _rng(220)
    im = Image.new("RGB", (size, size), (122, 32, 24))
    d = ImageDraw.Draw(im)
    # field with a slightly uneven painted surface
    n = _fbm(size, 221, octaves=5, base=6)
    arr = np.asarray(im, dtype=np.float32)
    arr *= (0.86 + n[..., None] * 0.28)
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(im)
    cx, cy = size // 2, size // 2
    # gold outer band and thin dark rules
    for rr, w, col in [(462, 30, (188, 146, 72)), (432, 8, (67, 45, 25)), (352, 5, (214, 177, 104))]:
        d.ellipse((cx-rr, cy-rr, cx+rr, cy+rr), outline=col, width=w)
    # central thunderbolt / wing motif, deliberately geometric and readable at 20 m
    gold = (214, 178, 104)
    pale = (223, 207, 169)
    dark = (58, 29, 22)
    # wings
    for side in (-1, 1):
        for k in range(4):
            x0 = cx + side * (34 + k * 34)
            y0 = cy - 10 - k * 8
            d.polygon([(x0, y0), (x0 + side * 120, y0 - 36), (x0 + side * 112, y0 + 8), (x0, y0 + 20)], fill=gold)
            d.line([(x0, y0 + 2), (x0 + side * 104, y0 - 26)], fill=dark, width=3)
    # thunderbolt
    bolt = [(cx+12, cy-180), (cx-36, cy-18), (cx+2, cy-18), (cx-22, cy+174),
            (cx+44, cy+18), (cx+6, cy+18), (cx+48, cy-180)]
    d.polygon(bolt, fill=pale, outline=dark)
    d.line(bolt + [bolt[0]], fill=dark, width=5)
    # laurel-ish side branches
    for side in (-1, 1):
        for k in range(7):
            y = cy - 160 + k * 48
            x = cx + side * (188 + (k % 2) * 12)
            d.ellipse((x-14, y-6, x+14, y+6), fill=(178, 142, 70))
    # chips and wear: transparent-free painted damage
    for _ in range(90):
        x = rng.integers(40, size - 40)
        y = rng.integers(40, size - 40)
        r = rng.integers(1, 8)
        d.ellipse((x-r, y-r, x+r, y+r), fill=(78, 50, 33))
    # rivets around the border
    for k in range(24):
        a = TAU * k / 24
        x = cx + math.cos(a) * 480
        y = cy + math.sin(a) * 480
        d.ellipse((x-7, y-7, x+7, y+7), fill=(92, 67, 41), outline=(205, 169, 101), width=2)
    im = im.filter(ImageFilter.GaussianBlur(0.4))
    return _save_texture("shield_roman", im)


def make_lusitanian_shield_texture(size: int = 1024) -> dict:
    rng = _rng(320)
    n = _fbm(size, 321, octaves=5, base=7)
    base = np.zeros((size, size, 3), dtype=np.float32)
    base[..., 0] = 139
    base[..., 1] = 96
    base[..., 2] = 53
    base *= (0.82 + n[..., None] * 0.34)
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), mode="RGB")
    d = ImageDraw.Draw(im)
    cx, cy = size // 2, size // 2
    # dark leather border and bronze studs
    d.ellipse((cx-474, cy-474, cx+474, cy+474), outline=(61, 40, 24), width=34)
    d.ellipse((cx-440, cy-440, cx+440, cy+440), outline=(174, 125, 58), width=7)
    for k in range(16):
        a = TAU * k / 16
        x = cx + math.cos(a) * 455
        y = cy + math.sin(a) * 455
        d.ellipse((x-8, y-8, x+8, y+8), fill=(190, 139, 66), outline=(51, 33, 20), width=2)
    # Celtic triskelion: three spiral arms, painted dark with a bronze highlight
    for arm in range(3):
        a0 = -math.pi / 2 + arm * TAU / 3
        pts = []
        for t in np.linspace(0, 1, 36):
            r = 18 + t * 235
            a = a0 + t * 2.4
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        d.line(pts, fill=(53, 33, 21), width=25, joint="curve")
        d.line(pts, fill=(186, 137, 65), width=8, joint="curve")
    d.ellipse((cx-54, cy-54, cx+54, cy+54), fill=(171, 125, 58), outline=(49, 31, 19), width=6)
    d.ellipse((cx-20, cy-20, cx+20, cy+20), fill=(92, 57, 31))
    for _ in range(70):
        x = rng.integers(20, size - 20)
        y = rng.integers(20, size - 20)
        r = rng.integers(1, 6)
        d.ellipse((x-r, y-r, x+r, y+r), fill=(70, 48, 30))
    return _save_texture("shield_lusitanian", im)


# ---------------------------------------------------------------------------
# material cache
# ---------------------------------------------------------------------------

@dataclass
class MatDef:
    name: str
    color: Path | None
    normal: Path | None
    metallic: float
    roughness: float
    double_sided: bool = False


_MATS: dict[str, PBRMaterial] = {}
_MAT_DEFS: dict[str, MatDef] = {}


def register_material(name: str, paths: dict, metallic: float, roughness: float,
                      double_sided: bool = False) -> None:
    color = Image.open(paths["color"]).convert("RGB")
    normal = Image.open(paths["normal"]).convert("RGB") if paths.get("normal") else None
    _MAT_DEFS[name] = MatDef(name, paths.get("color"), paths.get("normal"), metallic, roughness, double_sided)
    m = PBRMaterial(name=name, baseColorTexture=color, metallicFactor=metallic,
                    roughnessFactor=roughness, doubleSided=double_sided)
    if normal is not None:
        m.normalTexture = normal
    _MATS[name] = m


def build_materials() -> None:
    register_material("iron", make_metal_texture("iron", (112, 116, 119), 10, patina=(86, 74, 54)), 0.92, 0.36)
    register_material("steel_edge", make_metal_texture("steel_edge", (188, 192, 194), 11), 0.90, 0.26)
    register_material("bronze", make_metal_texture("bronze", (178, 115, 45), 12, patina=(65, 111, 91)), 0.88, 0.34)
    register_material("bronze_dark", make_metal_texture("bronze_dark", (119, 77, 35), 13, patina=(55, 83, 68)), 0.86, 0.42)
    register_material("ash_wood", make_wood_texture("ash_wood", (129, 92, 52), 20), 0.0, 0.72)
    register_material("dark_wood", make_wood_texture("dark_wood", (82, 52, 31), 21), 0.0, 0.68)
    register_material("leather", make_leather_texture("leather", (83, 55, 35), 30), 0.0, 0.78)
    register_material("leather_light", make_leather_texture("leather_light", (122, 84, 49), 31), 0.0, 0.74)
    register_material("plume", make_plume_texture("plume", (44, 35, 28), 40), 0.0, 0.92, True)
    register_material("shield_roman", make_roman_shield_texture(), 0.0, 0.62, True)
    register_material("shield_lusitanian", make_lusitanian_shield_texture(), 0.0, 0.64, True)


def material(name: str) -> PBRMaterial:
    if not _MATS:
        build_materials()
    return _MATS[name]


# ---------------------------------------------------------------------------
# mesh helpers
# ---------------------------------------------------------------------------

def _uv_for_positions(v: np.ndarray, scale: float = 1.0, offset: tuple[float, float] = (0, 0)) -> np.ndarray:
    """Cheap triplanar-ish UVs for tileable materials."""
    x, y, z = v[:, 0], v[:, 1], v[:, 2]
    nx = np.abs(x) * scale
    ny = np.abs(y) * scale
    nz = np.abs(z) * scale
    u = np.where(nx > np.maximum(ny, nz), z * scale, x * scale)
    w = np.where(ny > nz, y * scale, z * scale)
    return np.stack([(u + offset[0]) % 1.0, (w + offset[1]) % 1.0], axis=1)


def part(name: str, mesh: trimesh.Trimesh, mat: str, uv: np.ndarray | None = None,
         scale_uv: float = 1.0, smooth: bool = True) -> trimesh.Trimesh:
    mesh = mesh.copy()
    if uv is None:
        uv = _uv_for_positions(np.asarray(mesh.vertices), scale=scale_uv)
    if not smooth:
        mesh = mesh.unmerge_vertices()
        # rebuild uv for the unmerged vertices by nearest original is not needed:
        # the caller should pass UVs for flat parts when it matters.
        if uv.shape[0] != len(mesh.vertices):
            uv = _uv_for_positions(np.asarray(mesh.vertices), scale=scale_uv)
    mesh.visual = TextureVisuals(uv=np.asarray(uv, dtype=np.float64), material=material(mat))
    mesh.metadata["name"] = name
    mesh.metadata["material"] = mat
    return mesh


def cylinder_between(a: np.ndarray, b: np.ndarray, radius: float, sections: int = 12,
                     radius_b: float | None = None, end_caps: bool = True) -> trimesh.Trimesh:
    a = np.asarray(a, dtype=float)
    b = np.asarray(b, dtype=float)
    d = b - a
    length = float(np.linalg.norm(d))
    if length < 1e-9:
        raise ValueError("zero-length cylinder")
    rb = radius if radius_b is None else radius_b
    m = trimesh.creation.cylinder(radius=radius, height=length, sections=sections, cap=end_caps)
    # trimesh cylinder is along +Z, centred at the origin
    m.apply_translation((0, 0, length / 2))
    if rb != radius:
        # taper: scale the top ring
        v = np.asarray(m.vertices).copy()
        v[:, 2] = np.clip(v[:, 2], 0, length)
        t = v[:, 2] / length
        v[:, :2] *= (1 - t)[:, None] + (rb / radius) * t[:, None]
        m.vertices = v
    z = np.array([0.0, 0.0, 1.0])
    n = d / length
    axis = np.cross(z, n)
    s = np.linalg.norm(axis)
    if s < 1e-9:
        rot = np.eye(3) if n[2] > 0 else np.diag([1.0, -1.0, -1.0])
    else:
        axis = axis / s
        c = float(np.dot(z, n))
        K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
        rot = np.eye(3) + s * K + (1 - c) * (K @ K)
    m.apply_transform(np.block([[rot, a[:, None]], [np.zeros((1, 3)), np.ones((1, 1))]]))
    return m


def cone_between(a: np.ndarray, b: np.ndarray, radius: float, sections: int = 12) -> trimesh.Trimesh:
    a = np.asarray(a, dtype=float)
    b = np.asarray(b, dtype=float)
    d = b - a
    length = float(np.linalg.norm(d))
    m = trimesh.creation.cone(radius=radius, height=length, sections=sections)
    m.apply_translation((0, 0, length / 2))
    z = np.array([0.0, 0.0, 1.0])
    n = d / length
    axis = np.cross(z, n)
    s = np.linalg.norm(axis)
    if s < 1e-9:
        rot = np.eye(3) if n[2] > 0 else np.diag([1.0, -1.0, -1.0])
    else:
        axis = axis / s
        c = float(np.dot(z, n))
        K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
        rot = np.eye(3) + s * K + (1 - c) * (K @ K)
    m.apply_transform(np.block([[rot, a[:, None]], [np.zeros((1, 3)), np.ones((1, 1))]]))
    return m


def lathe(profile: list[tuple[float, float]], sections: int = 24, cap_bottom: bool = False,
          cap_top: bool = False, y_offset: float = 0.0) -> trimesh.Trimesh:
    """Revolve a (radius, y) profile around Y."""
    verts = []
    for r, y in profile:
        for i in range(sections):
            a = TAU * i / sections
            verts.append((r * math.cos(a), y + y_offset, r * math.sin(a)))
    faces = []
    n = len(profile)
    for j in range(n - 1):
        for i in range(sections):
            i2 = (i + 1) % sections
            a = j * sections + i
            b = j * sections + i2
            c = (j + 1) * sections + i2
            d = (j + 1) * sections + i
            faces.append((a, b, c))
            faces.append((a, c, d))
    if cap_bottom:
        c0 = len(verts)
        verts.append((0, profile[0][1] + y_offset, 0))
        for i in range(sections):
            faces.append((c0, (i + 1) % sections, i))
    if cap_top:
        c0 = len(verts)
        verts.append((0, profile[-1][1] + y_offset, 0))
        base = (n - 1) * sections
        for i in range(sections):
            faces.append((c0, base + i, base + (i + 1) % sections))
    return trimesh.Trimesh(vertices=verts, faces=faces, process=True)


def tube_along(points: np.ndarray, radius: float, sections: int = 8) -> trimesh.Trimesh:
    """A closed/open tube through a polyline (used for shield rims)."""
    points = np.asarray(points, dtype=float)
    n = len(points)
    verts = []
    faces = []
    for i, p in enumerate(points):
        if i == 0:
            t = points[1] - points[0]
        elif i == n - 1:
            t = points[-1] - points[-2]
        else:
            t = points[i + 1] - points[i - 1]
        t /= max(np.linalg.norm(t), 1e-9)
        up = np.array([0.0, 1.0, 0.0]) if abs(t[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        x = np.cross(t, up)
        x /= max(np.linalg.norm(x), 1e-9)
        y = np.cross(t, x)
        for j in range(sections):
            a = TAU * j / sections
            verts.append(p + radius * (math.cos(a) * x + math.sin(a) * y))
    for i in range(n - 1):
        for j in range(sections):
            j2 = (j + 1) % sections
            a = i * sections + j
            b = i * sections + j2
            c = (i + 1) * sections + j2
            d = (i + 1) * sections + j
            faces.append((a, b, c))
            faces.append((a, c, d))
    return trimesh.Trimesh(vertices=verts, faces=faces, process=True)


def elliptical_rim(a: float, b: float, z0: float, radius: float, segments: int = 32,
                   sections: int = 6) -> trimesh.Trimesh:
    """A smooth torus around an ellipse, with a stable radial/vertical frame."""
    verts = []
    faces = []
    for i in range(segments):
        t = TAU * i / segments
        cx, cy = a * math.cos(t), b * math.sin(t)
        radial = np.array([math.cos(t) / max(a, 1e-9), math.sin(t) / max(b, 1e-9), 0.0])
        radial /= max(np.linalg.norm(radial), 1e-9)
        up = np.array([0.0, 0.0, 1.0])
        for j in range(sections):
            p = TAU * j / sections
            verts.append((cx, cy, z0) + radius * (math.cos(p) * radial + math.sin(p) * up))
    for i in range(segments):
        i2 = (i + 1) % segments
        for j in range(sections):
            j2 = (j + 1) % sections
            a0 = i * sections + j
            b0 = i * sections + j2
            c0 = i2 * sections + j2
            d0 = i2 * sections + j
            faces.append((a0, b0, c0))
            faces.append((a0, c0, d0))
    return trimesh.Trimesh(vertices=verts, faces=faces, process=True)


def dome_z(radius: float, height: float, base_z: float = 0.0, segments: int = 24,
           rings: int = 5) -> trimesh.Trimesh:
    """A smooth circular dome facing +Z, used for shield bosses and umbones."""
    verts = [(0.0, 0.0, base_z + height)]
    for r in range(1, rings + 1):
        rr = r / rings
        for i in range(segments):
            t = TAU * i / segments
            verts.append((radius * rr * math.cos(t), radius * rr * math.sin(t),
                          base_z + height * (1.0 - rr * rr)))
    faces = []
    for i in range(segments):
        faces.append((0, 1 + i, 1 + (i + 1) % segments))
    for r in range(1, rings):
        p0 = 1 + (r - 1) * segments
        p1 = 1 + r * segments
        for i in range(segments):
            i2 = (i + 1) % segments
            faces.append((p0 + i, p1 + i, p1 + i2))
            faces.append((p0 + i, p1 + i2, p0 + i2))
    return trimesh.Trimesh(vertices=verts, faces=faces, process=True)


def elliptical_ring(a: float, b: float, n: int = 32, z: float = 0.0,
                    bend: float = 0.0) -> np.ndarray:
    pts = []
    for i in range(n):
        t = TAU * i / n
        x = a * math.cos(t)
        y = b * math.sin(t)
        zz = z - bend * (x / max(a, 1e-9)) ** 2
        pts.append((x, y, zz))
    return np.asarray(pts)


def curved_board(a: float, b: float, bend: float, rings: int = 8, segments: int = 32,
                 thickness: float = 0.012, front_z: float = 0.0) -> tuple[trimesh.Trimesh, np.ndarray]:
    """Elliptical shield board with a cylindrical front and a parallel back."""
    verts = []
    uv = []
    faces = []
    # centre + rings
    for r in range(rings + 1):
        rr = r / rings
        zz = front_z - bend * (rr ** 2) * 0.5
        if r == 0:
            verts.append((0.0, 0.0, zz))
            uv.append((0.5, 0.5))
        else:
            for i in range(segments):
                t = TAU * i / segments
                x = a * rr * math.cos(t)
                y = b * rr * math.sin(t)
                verts.append((x, y, zz))
                uv.append((0.5 + 0.5 * rr * math.cos(t), 0.5 + 0.5 * rr * math.sin(t)))
    # front faces
    for i in range(segments):
        faces.append((0, 1 + i, 1 + (i + 1) % segments))
    for r in range(1, rings):
        base0 = 1 + (r - 1) * segments
        base1 = 1 + r * segments
        for i in range(segments):
            i2 = (i + 1) % segments
            faces.append((base0 + i, base1 + i, base1 + i2))
            faces.append((base0 + i, base1 + i2, base0 + i2))
    front = trimesh.Trimesh(vertices=verts, faces=faces, process=True)
    # back: duplicate with negative thickness and reversed winding
    back = front.copy()
    v = np.asarray(back.vertices).copy()
    v[:, 2] -= thickness
    back.vertices = v
    back.invert()
    return trimesh.util.concatenate([front, back]), np.tile(np.asarray(uv), (2, 1))


def ellipse_plate(a: float, b: float, segments: int = 32, rings: int = 6,
                  dome: float = 0.04, thickness: float = 0.012) -> tuple[trimesh.Trimesh, np.ndarray]:
    """Round/oval plate with a domed front and a flat back (caetra)."""
    verts = []
    uvs = []
    faces = []
    for r in range(rings + 1):
        rr = r / rings
        zz = dome * (1.0 - rr * rr)
        if r == 0:
            verts.append((0.0, 0.0, zz))
            uvs.append((0.5, 0.5))
        else:
            for i in range(segments):
                t = TAU * i / segments
                x = a * rr * math.cos(t)
                y = b * rr * math.sin(t)
                verts.append((x, y, zz))
                uvs.append((0.5 + 0.5 * rr * math.cos(t), 0.5 + 0.5 * rr * math.sin(t)))
    for i in range(segments):
        faces.append((0, 1 + i, 1 + (i + 1) % segments))
    for r in range(1, rings):
        base0 = 1 + (r - 1) * segments
        base1 = 1 + r * segments
        for i in range(segments):
            i2 = (i + 1) % segments
            faces.append((base0 + i, base1 + i, base1 + i2))
            faces.append((base0 + i, base1 + i2, base0 + i2))
    front = trimesh.Trimesh(vertices=verts, faces=faces, process=True)
    back = front.copy()
    v = np.asarray(back.vertices).copy()
    v[:, 2] = -thickness
    back.vertices = v
    back.invert()
    return trimesh.util.concatenate([front, back]), np.tile(np.asarray(uvs), (2, 1))


def _extrude_profile_x(poly: Polygon, thickness: float, bevel: float) -> trimesh.Trimesh:
    """Extrude a (z, y) outline along X, keeping +Z as the point direction."""
    if not poly.is_valid:
        poly = poly.buffer(0)
    inner = poly.buffer(-bevel, join_style=2)
    if inner.is_empty:
        inner = poly

    def mapped(m: trimesh.Trimesh, xoff: float) -> trimesh.Trimesh:
        v = np.asarray(m.vertices).copy()
        out = np.stack([v[:, 2] + xoff, v[:, 1], v[:, 0]], axis=1)
        m = trimesh.Trimesh(vertices=out, faces=np.asarray(m.faces).copy(), process=False)
        m.invert()
        return m

    mid = mapped(trimesh.creation.extrude_polygon(inner, max(thickness - 2 * bevel, 1e-4)), 0.0)
    if bevel <= 0:
        return mid
    rim = mapped(trimesh.creation.extrude_polygon(poly, bevel), -(thickness - bevel) / 2)
    rim2 = mapped(trimesh.creation.extrude_polygon(poly, bevel), (thickness - bevel) / 2)
    return trimesh.util.concatenate([mid, rim, rim2])


def blade_outline(points: list[tuple[float, float]], thickness: float = 0.008,
                  bevel: float = 0.0) -> trimesh.Trimesh:
    poly = Polygon(points)
    if not poly.is_valid:
        poly = poly.buffer(0)
    return _extrude_profile_x(poly, thickness, bevel)


def uv_xy(v: np.ndarray) -> np.ndarray:
    return np.stack([v[:, 0], v[:, 1]], axis=1)


def uv_cyl(v: np.ndarray, zscale: float = 1.0) -> np.ndarray:
    ang = np.arctan2(v[:, 0], v[:, 2]) / TAU + 0.5
    return np.stack([ang, (v[:, 1] * zscale) % 1.0], axis=1)


def uv_sphere(v: np.ndarray) -> np.ndarray:
    x, y, z = v[:, 0], v[:, 1], v[:, 2]
    r = np.sqrt(x * x + z * z)
    u = np.arctan2(z, x) / TAU + 0.5
    vv = np.arctan2(y, r) / math.pi + 0.5
    return np.stack([u, vv], axis=1)


# ---------------------------------------------------------------------------
# export
# ---------------------------------------------------------------------------

def export_piece(name: str, parts: dict[str, trimesh.Trimesh], metadata: dict | None = None) -> dict:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    scene = trimesh.Scene()
    for key, mesh in parts.items():
        scene.add_geometry(mesh, node_name=key, geom_name=key)
    if metadata:
        scene.metadata.update(metadata)
    path = MODEL_DIR / f"{name}.glb"
    scene.export(path)
    tris = sum(len(m.faces) for m in parts.values())
    verts = sum(len(m.vertices) for m in parts.values())
    return {"file": str(path.relative_to(ROOT)), "triangles": int(tris), "vertices": int(verts)}


def piece_stats(parts: dict[str, trimesh.Trimesh]) -> dict:
    bounds = None
    for m in parts.values():
        b = np.asarray(m.bounds, dtype=float)
        bounds = b if bounds is None else np.vstack([np.minimum(bounds[0], b[0]), np.maximum(bounds[1], b[1])])
    return {
        "triangles": int(sum(len(m.faces) for m in parts.values())),
        "vertices": int(sum(len(m.vertices) for m in parts.values())),
        "bounds_min": [round(float(x), 4) for x in bounds[0]],
        "bounds_max": [round(float(x), 4) for x in bounds[1]],
        "size_m": [round(float(x), 4) for x in (bounds[1] - bounds[0])],
    }
