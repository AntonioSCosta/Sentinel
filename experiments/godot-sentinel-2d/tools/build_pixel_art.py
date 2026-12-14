"""
SENTINEL: EAGLES' ROAD — Deterministic Pixel Art Asset Pipeline (Python + Pillow + NumPy)
Generates controlled-palette, dark Iberian retro pixel-art tilesets, props, 6 animated unit
spritesheets, ox-drawn Roman supply carts, and a 4x QA contact sheet.
"""
import math
import os
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent / "assets" / "sprites"
UNITS_DIR = ROOT / "units"
PROPS_DIR = ROOT / "props"
QA_DIR = Path(__file__).resolve().parent / "qa_sheets"

for d in (ROOT, UNITS_DIR, PROPS_DIR, QA_DIR):
    d.mkdir(parents=True, exist_ok=True)

# ─── Curated Dark Iberian Pixel Palette (Zelda ALttP / Minish Cap / Bad North / Battle Brothers) ───
PAL = {
    "T": (0, 0, 0, 0),            # transparent
    "K": (18, 16, 20, 255),       # deep charcoal outline (never pure harsh black)
    "S": (14, 16, 22, 130),       # soft grounded drop shadow
    # Grass & Foliage
    "G0": (25, 36, 28, 255),      # deepest pine/canopy shadow
    "G1": (36, 53, 35, 255),      # dark valley moss
    "G2": (52, 74, 43, 255),      # mid meadow green
    "G3": (74, 98, 53, 255),      # sunlit moss highlight
    "G4": (102, 122, 66, 255),    # warm dry grass tip
    # Dry Iberian Highland / Heath / Earth
    "D0": (54, 44, 34, 255),      # deep earth shadow
    "D1": (78, 62, 46, 255),      # dark packed soil
    "D2": (106, 85, 61, 255),     # mid Roman road ochre
    "D3": (136, 111, 80, 255),    # sunlit flagstone dirt
    "D4": (164, 138, 102, 255),   # road edge highlight
    "H0": (74, 48, 60, 255),      # dark heather plum
    "H1": (112, 72, 92, 255),     # Iberian heather bloom
    # Granite & Cliffs
    "R0": (34, 36, 42, 255),      # deep rock fissure
    "R1": (54, 58, 66, 255),      # dark granite shadow
    "R2": (80, 86, 95, 255),      # mid granite face
    "R3": (112, 118, 126, 255),   # lit granite rock
    "R4": (148, 154, 160, 255),   # cliff rim highlight
    # Mountain Stream & Ford
    "W0": (26, 44, 58, 255),      # deep cold water
    "W1": (39, 68, 86, 255),      # mid stream slate-blue
    "W2": (63, 102, 120, 255),    # shallow blue-teal
    "W3": (112, 152, 166, 255),   # shimmer ripple
    "W4": (176, 206, 214, 255),   # white-silver foam glint
    # Timber & Thatch (Roundhouses, Bridges, Carts)
    "B0": (44, 31, 22, 255),      # dark oak bark / shadow
    "B1": (74, 52, 34, 255),      # aged timber
    "B2": (108, 78, 48, 255),     # mid wood / dark thatch
    "B3": (146, 112, 68, 255),    # golden thatch
    "B4": (184, 149, 96, 255),    # bright straw highlight
    # Skin & Hair
    "SK0": (142, 96, 72, 255),    # shaded skin
    "SK1": (188, 136, 104, 255),  # lit Mediterranean skin
    "HR0": (46, 33, 25, 255),     # dark hair / beard
    "HR1": (78, 56, 40, 255),     # brown hair
    # Lusitanian Tunics, Cloaks & Bronze/Gold
    "L0": (38, 52, 38, 255),      # forest cloak shadow
    "L1": (62, 82, 54, 255),      # forest cloak mid
    "L2": (96, 116, 74, 255),     # forest cloak highlight
    "U0": (72, 54, 38, 255),      # wool brown tunic dark
    "U1": (112, 88, 62, 255),     # wool ochre tunic
    "U2": (152, 126, 92, 255),    # pale linen/wool highlight
    "AU0": (132, 94, 34, 255),    # dark bronze/gold
    "AU1": (196, 152, 58, 255),   # bright bronze/gold
    "AU2": (236, 206, 112, 255),  # gold specular glint
    # Roman Crimson, Iron & Wolf Pelt
    "C0": (78, 22, 22, 255),      # deep Roman crimson shadow
    "C1": (132, 36, 32, 255),     # Roman crimson mid
    "C2": (178, 54, 44, 255),     # bright Roman crimson
    "I0": (74, 80, 90, 255),      # dark iron
    "I1": (134, 142, 154, 255),   # steel mid
    "I2": (204, 212, 222, 255),   # bright blade/helm glint
    "P0": (96, 90, 82, 255),      # wolf pelt shadow
    "P1": (146, 138, 124, 255),   # wolf pelt mid
    "P2": (192, 184, 168, 255),   # wolf pelt light
    # Warm Fire / Hearth Glow
    "F0": (184, 72, 28, 255),
    "F1": (236, 146, 48, 255),
    "F2": (252, 224, 128, 255),
}


def px_hash(x: int, y: int, seed: int = 0) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF) / float(0x1000000)


def put(img: Image.Image, x: int, y: int, col_key):
    w, h = img.size
    if 0 <= x < w and 0 <= y < h:
        c = PAL[col_key] if isinstance(col_key, str) else col_key
        if c[3] == 255:
            img.putpixel((x, y), c)
        elif c[3] > 0:
            bg = img.getpixel((x, y))
            a = c[3] / 255.0
            out = (
                int(bg[0] * (1 - a) + c[0] * a),
                int(bg[1] * (1 - a) + c[1] * a),
                int(bg[2] * (1 - a) + c[2] * a),
                min(255, int(bg[3] + c[3] * (1 - bg[3] / 255.0))),
            )
            img.putpixel((x, y), out)


def add_outline(img: Image.Image, outline_col="K", skip_shadow=True) -> Image.Image:
    """Adds crisp 1px dark outline around opaque pixels (Bad North / Zelda readability)."""
    arr = np.array(img)
    h, w, _ = arr.shape
    out = arr.copy()
    oc = np.array(PAL[outline_col], dtype=np.uint8)
    opaque = arr[:, :, 3] >= 220
    for y in range(h):
        for x in range(w):
            if arr[y, x, 3] >= 220:
                continue
            if skip_shadow and arr[y, x, 3] > 0:
                continue
            hit = False
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and opaque[ny, nx]:
                    hit = True
                    break
            if hit:
                out[y, x] = oc
    return Image.fromarray(out, "RGBA")


def draw_shadow_oval(img: Image.Image, cx: float, cy: float, rx: float, ry: float, alpha: int = 92):
    w, h = img.size
    for y in range(max(0, int(cy - ry - 1)), min(h, int(cy + ry + 2))):
        for x in range(max(0, int(cx - rx - 1)), min(w, int(cx + rx + 2))):
            dx = (x - cx) / max(rx, 0.1)
            dy = (y - cy) / max(ry, 0.1)
            if dx * dx + dy * dy <= 1.0:
                put(img, x, y, (10, 12, 16, alpha))


# ─────────────────────────── 1. TERRAIN TILESET (16x16, 8x5 grid) ───────────────────────────

def make_grass_tile(seed: int, base="G2", dark="G1", lit="G3", tip="G4", heather=False, litter=False) -> Image.Image:
    im = Image.new("RGBA", (16, 16), PAL[base])
    for y in range(16):
        for x in range(16):
            r = px_hash(x, y, seed)
            # Soft clustered patches
            cl = px_hash(x // 2, y // 2, seed + 19)
            if cl < 0.28:
                put(im, x, y, dark)
            elif cl > 0.78:
                put(im, x, y, lit)
            if litter and r < 0.14:
                put(im, x, y, "B1" if r < 0.08 else "D1")
            elif not litter and r > 0.88:
                put(im, x, y, tip)
    # Crisp 2px grass blade tufts (Zelda ALttP micro-rhythm)
    for k in range(4 if not litter else 2):
        bx = int(px_hash(k, 1, seed + 77) * 13) + 1
        by = int(px_hash(k, 2, seed + 77) * 12) + 2
        put(im, bx, by, dark)
        put(im, bx, by - 1, lit)
        if k % 2 == 0:
            put(im, bx + 1, by - 1, tip)
    if heather:
        for k in range(6):
            hx = int(px_hash(k, 3, seed + 201) * 12) + 2
            hy = int(px_hash(k, 4, seed + 201) * 12) + 2
            put(im, hx, hy + 1, "G0")
            put(im, hx, hy, "H0")
            put(im, hx, hy - 1, "H1")
            if k % 2 == 0:
                put(im, hx + 1, hy, "H1")
    return im


def make_road_tile(seed: int, cobbles=False, goat_trail=False) -> Image.Image:
    if goat_trail:
        im = make_grass_tile(seed + 5, "G1", "G0", "G2", "G3")
        for y in range(16):
            cx = 7.5 + math.sin(y * 0.45 + seed) * 1.4
            for x in range(16):
                d = abs(x - cx)
                if d < 2.3:
                    put(im, x, y, "D2" if px_hash(x, y, seed) > 0.35 else "D1")
                elif d < 3.4 and px_hash(x, y, seed + 3) > 0.45:
                    put(im, x, y, "D0")
        return im

    im = Image.new("RGBA", (16, 16), PAL["D2"])
    for y in range(16):
        for x in range(16):
            r = px_hash(x, y, seed)
            if r < 0.25:
                put(im, x, y, "D1")
            elif r > 0.78:
                put(im, x, y, "D3")
            # Subtle wheel ruts
            if y in (4, 11) and r < 0.65:
                put(im, x, y, "D1")
            elif y in (3, 10) and r > 0.65:
                put(im, x, y, "D3")
    # Embedded worn Roman flagstones
    stones = [(2, 2, 4, 3), (9, 1, 5, 3), (5, 6, 5, 3), (12, 7, 3, 3), (1, 11, 5, 3), (8, 12, 5, 3)]
    if not cobbles:
        stones = stones[::2]
    for sx, sy, sw, sh in stones:
        for dy in range(sh):
            for dx in range(sw):
                if (dx == 0 or dx == sw - 1) and (dy == 0 or dy == sh - 1):
                    continue
                col = "D4" if (dy == 0 or dx == 0) else ("D0" if dy == sh - 1 else "D3")
                if cobbles and dy > 0 and dx > 0 and dy < sh - 1:
                    col = "R2" if px_hash(sx + dx, sy + dy, seed) > 0.4 else "D3"
                put(im, (sx + dx) % 16, (sy + dy) % 16, col)
    return im


def make_water_tile(phase: int, ford=False) -> Image.Image:
    im = Image.new("RGBA", (16, 16), PAL["W2" if ford else "W1"])
    for y in range(16):
        for x in range(16):
            wave = math.sin((x + phase * 3) * 0.55 + y * 0.35)
            r = px_hash(x, y, 31)
            if not ford:
                if wave < -0.45:
                    put(im, x, y, "W0")
                elif wave > 0.62:
                    put(im, x, y, "W2")
            else:
                if r < 0.25:
                    put(im, x, y, "W1")
    # Shimmering horizontal ripple streaks
    for ry in (3, 8, 13):
        rx0 = (ry * 5 + phase * 4) % 16
        for dx in range(4):
            put(im, (rx0 + dx) % 16, ry, "W4" if dx in (1, 2) else "W3")
    if ford:
        # Submerged warm river cobblestones & stepping stones
        for sx, sy in ((2, 3), (8, 2), (12, 6), (4, 9), (10, 12), (2, 13)):
            for dy in range(2):
                for dx in range(3):
                    put(im, (sx + dx) % 16, (sy + dy) % 16, "D3" if dy == 0 else "D1")
            put(im, (sx + 1) % 16, (sy + 2) % 16, "W3")
    return im


def make_cliff_tile(kind: str) -> Image.Image:
    im = Image.new("RGBA", (16, 16), PAL["R1"])
    if kind == "top":
        im = make_grass_tile(90, "G3", "G2", "G4", "G4")
        for y in range(10, 16):
            for x in range(16):
                if y == 10 and px_hash(x, y, 5) > 0.25:
                    put(im, x, y, "G0")
                elif y == 11:
                    put(im, x, y, "R4" if px_hash(x, y, 7) > 0.2 else "R3")
                elif y in (12, 13):
                    put(im, x, y, "R3" if px_hash(x, y, 9) > 0.35 else "R2")
                else:
                    put(im, x, y, "R2" if px_hash(x, y, 11) > 0.4 else "R1")
        return im

    if kind in ("face_a", "face_b", "crag"):
        base = "R1" if kind == "crag" else "R2"
        im = Image.new("RGBA", (16, 16), PAL[base])
        sd = 40 if kind == "face_a" else (55 if kind == "face_b" else 69)
        # Organic jagged Iberian granite strata (Zelda-inspired craggy rock face)
        for y in range(16):
            for x in range(16):
                r = px_hash(x, y, sd)
                ridge = math.sin(x * 0.65 + (0.0 if kind == "face_a" else 1.7)) * 1.4
                if y <= 1 + int(ridge > 0.6):
                    put(im, x, y, "R4" if r > 0.25 else "R3")
                elif y < 5 + int(ridge):
                    put(im, x, y, "R3" if r > 0.35 else "R2")
                elif y > 12:
                    put(im, x, y, "R0" if r < 0.45 else "R1")
                else:
                    put(im, x, y, "R2" if r > 0.45 else "R1")
        # Irregular natural granite fissures & rock shelves
        fissures = ((4, 0, 14), (11, 2, 15)) if kind == "face_a" else ((6, 1, 13), (13, 0, 15))
        for fx, y0, y1 in fissures:
            cx = fx
            for y in range(y0, y1):
                if y in (5, 10):
                    cx = (cx + (1 if kind == "face_a" else -1)) % 16
                put(im, cx, y, "R0")
                put(im, (cx + 1) % 16, y, "R3" if y < 10 else "R2")
        for x in range(16):
            sy = 7 + int(math.sin(x * 0.5 + sd) * 1.2)
            if px_hash(x, sy, sd + 2) > 0.2:
                put(im, x, sy, "R0")
                put(im, x, min(15, sy + 1), "R3")
        if kind == "face_b":
            for mx, my in ((2, 1), (3, 1), (3, 2), (2, 2), (10, 2), (11, 2), (11, 3), (12, 2)):
                put(im, mx, my, "G2" if my < 2 else "G1")
        return im

    if kind == "base":
        im = make_grass_tile(102, "G1", "G0", "G2", "G3")
        for y in range(5):
            for x in range(16):
                if y < 3 or px_hash(x, y, 13) > 0.4:
                    put(im, x, y, (14, 16, 22, 135 - y * 22))
        for px, py in ((3, 4), (10, 5), (13, 3)):
            put(im, px, py, "R2")
            put(im, px + 1, py, "R1")
            put(im, px, py - 1, "R3")
        return im

    if kind == "stairs":
        im = Image.new("RGBA", (16, 16), PAL["R1"])
        for step in range(4):
            sy = step * 4
            for x in range(1, 15):
                put(im, x, sy, "R4" if px_hash(x, sy, 8) > 0.25 else "D3")
                put(im, x, sy + 1, "D3" if px_hash(x, sy + 1, 9) > 0.35 else "R3")
                put(im, x, sy + 2, "D2")
                put(im, x, sy + 3, "R0")
            put(im, 0, sy, "R0"); put(im, 15, sy, "R0")
            put(im, 0, sy + 1, "R2"); put(im, 15, sy + 1, "R1")
            put(im, 0, sy + 2, "R1"); put(im, 15, sy + 2, "R0")
        return im

    # Bridge planks
    im = Image.new("RGBA", (16, 16), PAL["B1"])
    for y in range(16):
        for x in range(16):
            if y in (0, 1, 14, 15):
                put(im, x, y, "B0" if y in (0, 15) else "B3")
            else:
                plank = x % 4
                if plank == 0:
                    put(im, x, y, "B0")
                elif plank == 1:
                    put(im, x, y, "B3" if px_hash(x, y, 22) > 0.3 else "B2")
                else:
                    put(im, x, y, "B2" if px_hash(x, y, 23) > 0.35 else "B1")
    return im


def build_terrain_tileset():
    sheet = Image.new("RGBA", (16 * 8, 16 * 4), PAL["T"])
    tiles = [
        # Row 0: Ground & Foliage floors
        (0, 0, make_grass_tile(1, "G2", "G1", "G3", "G4")),
        (1, 0, make_grass_tile(2, "G2", "G1", "G3", "G4")),
        (2, 0, make_grass_tile(3, "G3", "G2", "G4", "D3")),
        (3, 0, make_grass_tile(4, "D2", "D1", "G4", "D3")),
        (4, 0, make_grass_tile(5, "G1", "G0", "G2", "G3", heather=True)),
        (5, 0, make_grass_tile(6, "G0", "G0", "G1", "G2", litter=True)),
        (6, 0, make_grass_tile(7, "R1", "R0", "R2", "D2")),
        (7, 0, make_grass_tile(8, "G3", "G2", "G4", "D4")),
        # Row 1: Roads, Paths, Ford, Stairs, Bridge
        (0, 1, make_road_tile(11, cobbles=False)),
        (1, 1, make_road_tile(12, cobbles=False)),
        (2, 1, make_road_tile(13, cobbles=True)),
        (3, 1, make_road_tile(14, goat_trail=True)),
        (4, 1, make_water_tile(0, ford=True)),
        (5, 1, make_grass_tile(15, "D1", "D0", "D2", "R2")),
        (6, 1, make_cliff_tile("stairs")),
        (7, 1, make_cliff_tile("bridge")),
        # Row 2: Animated Water
        (0, 2, make_water_tile(0, ford=False)),
        (1, 2, make_water_tile(1, ford=False)),
        (2, 2, make_water_tile(2, ford=False)),
        (3, 2, make_water_tile(1, ford=True)),
        # Row 3: Layered Cliffs
        (0, 3, make_cliff_tile("top")),
        (1, 3, make_cliff_tile("face_a")),
        (2, 3, make_cliff_tile("face_b")),
        (3, 3, make_cliff_tile("base")),
        (4, 3, make_cliff_tile("crag")),
    ]
    for col, row, t in tiles:
        sheet.paste(t, (col * 16, row * 16))
    sheet.save(ROOT / "terrain_tiles.png")
    return sheet


# ─────────────────────────── 2. ENVIRONMENT & PREPARATION PROPS ───────────────────────────

def make_cork_oak() -> Image.Image:
    im = Image.new("RGBA", (36, 42), PAL["T"])
    draw_shadow_oval(im, 18, 36, 13, 5, 115)
    # Gnarled Iberian cork oak trunk
    for y in range(22, 37):
        w = 3 if y > 32 else 2
        cx = 18 + int(math.sin(y * 0.35) * 1.0)
        for dx in range(-w, w + 1):
            col = "B0" if dx == w else ("B2" if dx <= -1 else "B1")
            put(im, cx + dx, y, col)
    # Roots
    for rx, ry in ((14, 36), (15, 35), (21, 35), (22, 36)):
        put(im, rx, ry, "B0")
    # Layered organic canopy clusters (top-left warm light -> bottom-right deep shadow)
    clusters = [
        (18, 17, 12, 9, "G0"),
        (12, 18, 8, 7, "G1"),
        (24, 19, 8, 7, "G0"),
        (17, 14, 11, 8, "G1"),
        (13, 13, 8, 6, "G2"),
        (21, 14, 7, 6, "G2"),
        (16, 10, 8, 5, "G2"),
        (13, 9, 6, 4, "G3"),
        (18, 8, 5, 3, "G3"),
    ]
    for cx, cy, rx, ry, col in clusters:
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
                n = (px_hash(x, y, 71) - 0.5) * 0.35
                if d + n <= 1.0:
                    put(im, x, y, col)
    # Leafy sub-clusters & dark shadow pockets (SNES Zelda foliage texture)
    leaf_tufts = [
        (11, 11, "G3"), (15, 9, "G4"), (20, 11, "G3"), (10, 16, "G2"),
        (16, 15, "G2"), (22, 16, "G1"), (13, 20, "G1"), (20, 21, "G0"),
    ]
    for lx, ly, lcol in leaf_tufts:
        for dy in (-1, 0, 1):
            for dx in (-2, -1, 0, 1, 2):
                if abs(dx) + abs(dy) <= 2:
                    if dy == 1 and lcol in ("G2", "G3"):
                        put(im, lx + dx, ly + dy, "G0" if lcol == "G2" else "G1")
                    else:
                        put(im, lx + dx, ly + dy, lcol)
    for y in range(6, 16):
        for x in range(8, 22):
            if im.getpixel((x, y)) == PAL["G3"] and px_hash(x, y, 88) > 0.68:
                put(im, x, y, "G4")
    return add_outline(im)


def make_pine_tree() -> Image.Image:
    im = Image.new("RGBA", (30, 44), PAL["T"])
    draw_shadow_oval(im, 15, 39, 10, 4, 115)
    for y in range(28, 40):
        put(im, 14, y, "B2"); put(im, 15, y, "B1"); put(im, 16, y, "B0")
    tiers = [(31, 11, 7), (24, 10, 7), (17, 8, 7), (10, 5, 6), (5, 3, 4)]
    for base_y, half_w, h in tiers:
        for dy in range(h):
            y = base_y - dy
            span = max(1, int(half_w * (1.0 - dy / float(h + 1))))
            for dx in range(-span, span + 1):
                if dy == 0 and abs(dx) % 2 == 1 and abs(dx) > 2:
                    continue
                if dx < -span * 0.25 and dy > h * 0.3:
                    col = "G3" if px_hash(15 + dx, y, 12) > 0.5 else "G2"
                elif dx > span * 0.3 or dy == 0:
                    col = "G0"
                else:
                    col = "G1" if px_hash(15 + dx, y, 14) > 0.4 else "G2"
                put(im, 15 + dx, y, col)
    return add_outline(im)


def make_roundhouse() -> Image.Image:
    """Iconic Lusitanian Castrejo stone roundhouse (casa redonda) with conical thatched roof."""
    im = Image.new("RGBA", (44, 44), PAL["T"])
    draw_shadow_oval(im, 22, 36, 17, 7, 130)
    # Circular dry-stone granite wall (lower cylinder)
    for y in range(22, 37):
        for x in range(8, 36):
            dx = (x - 22) / 13.5
            dy = (y - 31) / 6.5
            if dx * dx + (max(0.0, dy) ** 2) <= 1.0:
                if abs(x - 22) <= 13:
                    row_b = (y // 2) % 2
                    mortar = (y % 2 == 0 and (x + row_b * 2) % 4 == 0)
                    if mortar:
                        col = "R0"
                    elif x < 18:
                        col = "R3" if px_hash(x, y, 5) > 0.35 else "R2"
                    elif x > 27:
                        col = "R1"
                    else:
                        col = "R2" if px_hash(x, y, 6) > 0.4 else "R1"
                    put(im, x, y, col)
    # Dark recessed timber doorway + lintel
    for y in range(28, 37):
        for x in range(19, 25):
            if y == 28:
                put(im, x, y, "B2")
            elif x in (19, 24):
                put(im, x, y, "B1")
            else:
                put(im, x, y, "K")
    # Subtle warm hearth glow inside doorway
    put(im, 21, 34, "F0"); put(im, 22, 34, "F1"); put(im, 22, 35, "F0")
    # Conical thatched roof overhanging the stone walls
    for y in range(6, 27):
        t = (y - 6) / 20.0
        half_w = int(2 + t * 15.5)
        for dx in range(-half_w, half_w + 1):
            x = 22 + dx
            # Curved eave silhouette
            if y > 23 and abs(dx) > half_w - (y - 23) * 2:
                continue
            rib = (abs(dx) * 3 + y) % 5 == 0
            if y >= 24:
                col = "B0" if dx % 2 == 0 else "B1"
            elif dx < -half_w * 0.15:
                col = "B4" if (not rib and px_hash(x, y, 9) > 0.45) else "B3"
            elif dx > half_w * 0.35:
                col = "B0" if rib else "B1"
            else:
                col = "B2" if rib else "B3"
            put(im, x, y, col)
    # Woven smoke cap at apex
    for y in range(5, 8):
        for x in range(20, 25):
            put(im, x, y, "B1" if y == 7 else "B2")
    put(im, 22, 5, "R3")
    return add_outline(im)


def make_boulder() -> Image.Image:
    im = Image.new("RGBA", (24, 20), PAL["T"])
    draw_shadow_oval(im, 12, 15, 10, 4, 125)
    for y in range(4, 16):
        for x in range(3, 21):
            dx = (x - 12) / 8.5
            dy = (y - 10.5) / 5.5
            n = (px_hash(x, y, 33) - 0.5) * 0.25
            if dx * dx + dy * dy + n <= 1.0:
                if y < 8 and x < 14:
                    col = "R4" if y < 6 else "R3"
                elif y > 12 or x > 16:
                    col = "R1"
                else:
                    col = "R2"
                put(im, x, y, col)
    # Moss patch on top-left
    for mx, my in ((7, 6), (8, 6), (8, 7), (9, 7)):
        put(im, mx, my, "G2")
    return add_outline(im)


def make_bush_heather() -> Image.Image:
    im = Image.new("RGBA", (18, 14), PAL["T"])
    draw_shadow_oval(im, 9, 11, 7, 2.5, 105)
    for cx, cy, rx, ry, col in ((9, 8, 6.5, 4.0, "G0"), (7, 7, 5.0, 3.5, "G1"), (11, 8, 4.5, 3.0, "G1"), (8, 6, 4.0, 2.5, "G2")):
        for y in range(14):
            for x in range(18):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + (px_hash(x, y, 44) - 0.5) * 0.3 <= 1.0:
                    put(im, x, y, col)
    for bx, by in ((6, 5), (10, 5), (12, 7), (8, 8), (5, 7)):
        put(im, bx, by, "H1"); put(im, bx + 1, by, "H0")
    return add_outline(im)


def make_prep_props():
    # 1. Road Blockade (felled logs + stakes + boulders)
    im = Image.new("RGBA", (32, 22), PAL["T"])
    draw_shadow_oval(im, 16, 17, 13, 4, 120)
    # Main felled trunk
    for x in range(4, 28):
        y = 12 + int((x - 16) * 0.12)
        put(im, x, y - 1, "B3"); put(im, x, y, "B2"); put(im, x, y + 1, "B1"); put(im, x, y + 2, "B0")
    # Sharpened diagonal stakes
    for sx in (8, 14, 20, 25):
        for k in range(6):
            put(im, sx - k // 2, 13 - k, "B3" if k >= 4 else "B1")
            put(im, sx - k // 2 + 1, 13 - k, "B2" if k >= 4 else "B0")
    # Flanking granite stones
    for cx, cy in ((7, 15), (24, 15), (16, 16)):
        for dy in (-2, -1, 0, 1):
            for dx in (-2, -1, 0, 1, 2):
                if dx * dx + dy * dy <= 4:
                    put(im, cx + dx, cy + dy, "R3" if dy < 0 else "R1")
    add_outline(im).save(PROPS_DIR / "prep_blockade.png")

    # 2. Forest Concealment Screen (woven fern & brush ambush blind)
    im = Image.new("RGBA", (28, 20), PAL["T"])
    draw_shadow_oval(im, 14, 15, 11, 3.5, 110)
    for x in range(4, 24):
        arch = int(math.sin((x - 4) / 20.0 * math.pi) * 4)
        for y in range(13 - arch, 16):
            put(im, x, y, "B1" if y == 15 else ("G2" if (x + y) % 2 == 0 else "G1"))
        if x % 3 == 0:
            put(im, x, 12 - arch, "G3"); put(im, x + 1, 11 - arch, "G4")
    add_outline(im).save(PROPS_DIR / "prep_screen.png")

    # 3. False Trail (broken wheel, decoy cairn & amber tracks)
    im = Image.new("RGBA", (24, 20), PAL["T"])
    draw_shadow_oval(im, 12, 15, 9, 3.5, 100)
    # Stone cairn
    for dy, w, col in ((0, 4, "R1"), (-1, 3, "R2"), (-2, 2, "R3"), (-3, 1, "R4")):
        for dx in range(-w, w + 1):
            put(im, 10 + dx, 14 + dy, col)
    # Decoy amber banner stick
    for y in range(5, 15):
        put(im, 16, y, "B2")
    for y in range(6, 10):
        for x in range(17, 21):
            put(im, x, y, "AU1" if y < 8 else "AU0")
    put(im, 18, 6, "AU2")
    add_outline(im).save(PROPS_DIR / "prep_false_trail.png")

    # 4. Slinger Perch (dry-stone breastwork + pile of sling stones)
    im = Image.new("RGBA", (28, 22), PAL["T"])
    draw_shadow_oval(im, 14, 16, 11, 4, 115)
    for x in range(4, 24):
        curve = int(abs(x - 14) * 0.25)
        for dy in range(5):
            y = 11 + curve + dy
            col = "R4" if dy == 0 else ("R3" if dy == 1 else ("R2" if dy < 4 else "R0"))
            if (x + dy * 2) % 4 == 0 and dy > 0:
                col = "R0"
            put(im, x, y, col)
    # Pile of round sling stones behind wall
    for sx, sy in ((11, 11), (13, 10), (15, 11), (13, 12)):
        put(im, sx, sy, "R4"); put(im, sx + 1, sy, "R2")
    add_outline(im).save(PROPS_DIR / "prep_sling_perch.png")

    # 5. Withdrawal Waymarker (carved standing stone + Lusitanian pennant)
    im = Image.new("RGBA", (22, 26), PAL["T"])
    draw_shadow_oval(im, 11, 22, 7, 3, 115)
    for y in range(10, 22):
        w = 3 if y > 16 else 2
        for dx in range(-w, w + 1):
            put(im, 9 + dx, y, "R3" if dx < 0 else ("R1" if dx > 1 else "R2"))
    # Pennant pole & gold-green cloth
    for y in range(4, 21):
        put(im, 14, y, "B2")
    for y in range(5, 10):
        span = 6 - (y - 5) // 2
        for dx in range(1, span + 1):
            put(im, 14 + dx, y, "AU1" if y in (6, 7) else "L2")
    add_outline(im).save(PROPS_DIR / "prep_withdrawal.png")

    # 6. Supply Bundle (captured Roman provisions: sack + amphora)
    im = Image.new("RGBA", (14, 12), PAL["T"])
    draw_shadow_oval(im, 7, 9, 5, 2, 110)
    for y in range(4, 10):
        for x in range(3, 9):
            put(im, x, y, "U2" if y < 6 else ("U1" if y < 8 else "U0"))
    put(im, 5, 3, "B3"); put(im, 6, 3, "B2")
    # Small banded crate / amphora beside sack
    for y in range(5, 10):
        for x in range(8, 12):
            put(im, x, y, "AU1" if y == 6 else ("B3" if x == 8 else "B2"))
    add_outline(im).save(PROPS_DIR / "supply_bundle.png")


# ─────────────────────────── 3. ANIMATED SOLDIER SPRITESHEETS (20x24 x 5 frames) ───────────────────────────

def draw_soldier_frame(role: str, frame: int) -> Image.Image:
    """
    20x24 pixel-art soldier with clear Bad North / Battle Brothers silhouette.
    frame: 0=Idle, 1=WalkA, 2=WalkB, 3=Attack/Throw, 4=Fallen.
    """
    im = Image.new("RGBA", (20, 24), PAL["T"])

    if frame == 4:
        # Fallen warrior on the ground (compact, unmistakable aftermath)
        draw_shadow_oval(im, 10, 18, 7, 3, 100)
        tunic = {"viriato": "C1", "espadeiro": "U1", "lanceiro": "L1", "fundeiro": "U2", "legionario": "C1", "velite": "P1"}[role]
        dark = {"viriato": "C0", "espadeiro": "U0", "lanceiro": "L0", "fundeiro": "U0", "legionario": "C0", "velite": "P0"}[role]
        for y in range(15, 19):
            for x in range(5, 15):
                put(im, x, y, tunic if y < 17 else dark)
        for y in range(15, 18):
            for x in range(4, 7):
                put(im, x, y, "AU1" if role in ("legionario", "viriato") else "HR0")
        # Dropped shield beside body
        if role == "legionario":
            for y in range(13, 18):
                for x in range(9, 14):
                    put(im, x, y, "AU1" if (x == 11 and y == 15) else "C2")
        elif role != "fundeiro":
            for y in range(14, 18):
                for x in range(10, 14):
                    put(im, x, y, "AU1" if x in (11, 12) and y in (15, 16) else "B2")
        return add_outline(im)

    bob = -1 if frame in (1, 2) else 0
    atk = 1 if frame == 3 else 0
    l_leg = 1 if frame == 1 else (-1 if frame == 2 else 0)
    r_leg = -l_leg

    draw_shadow_oval(im, 10, 21, 5.5, 2.2, 120)

    # Legs / Boots
    lx = 8 + l_leg
    rx = 11 + r_leg
    for y in range(17 + bob, 22):
        put(im, lx, y, "SK0" if y < 20 else "B0")
        put(im, lx + 1, y, "SK1" if y < 20 else "B1")
        put(im, rx, y, "SK0" if y < 20 else "B0")
        put(im, rx + 1, y, "SK0" if y < 20 else "B0")

    # Role colors (strict faction coding: Lusitanians = forest/ochre/gold, Romans = crimson/iron)
    is_rom = role in ("legionario", "velite")
    if role == "viriato":
        t_lit, t_mid, t_drk = "AU2", "AU1", "L0"    # heroic bronze-gold & deep forest Lusitanian warlord!
    elif role == "espadeiro":
        t_lit, t_mid, t_drk = "U2", "U1", "U0"     # dark wool & leather
    elif role == "lanceiro":
        t_lit, t_mid, t_drk = "L2", "L1", "L0"     # Iberian forest-green cloak
    elif role == "fundeiro":
        t_lit, t_mid, t_drk = "U2", "D3", "D1"     # light skirmisher ochre
    elif role == "legionario":
        t_lit, t_mid, t_drk = "I2", "I1", "C1"     # iron mail + crimson tunic
    else:  # velite
        t_lit, t_mid, t_drk = "C2", "C1", "P0"     # crimson tunic + wolf-pelt

    # Flowing cloak behind Lusitanian warriors & Viriato
    if role in ("viriato", "espadeiro", "lanceiro"):
        c_col = "L2" if role == "viriato" else ("L0" if role == "lanceiro" else "U0")
        for y in range(11 + bob, 19 + bob):
            sway = (1 if frame == 1 else (-1 if frame == 2 else 0)) if y > 14 else 0
            put(im, 6 + sway, y, c_col)
            if role == "viriato":
                put(im, 5 + sway, y, "L1" if y < 16 else "L0")

    # Torso & tunic
    for y in range(10 + bob, 18 + bob):
        for x in range(7, 13):
            if y == 10 + bob and x in (7, 12):
                continue   # sculpted shoulders
            if y == 17 + bob and is_rom:
                col = "C1" if x < 11 else "C0"
            elif y == 15 + bob:
                col = "AU1" if role in ("viriato", "legionario") else "B0"   # belt
            elif x <= 8:
                col = t_lit
            elif x >= 11:
                col = t_drk
            else:
                col = t_mid
            put(im, x, y, col)

    # Head / Helmet (distinct silhouettes + crisp pixel eyes!)
    hy = 5 + bob
    for y in range(hy, hy + 5):
        for x in range(8, 13):
            put(im, x, y, "SK1" if x < 11 else "SK0")
    put(im, 9, hy + 2, "K"); put(im, 11, hy + 2, "K")   # crisp eyes!
    if role == "viriato":
        # Dark flowing hair + horned/crested golden-bronze Lusitanian helm
        for x in range(7, 13):
            put(im, x, hy, "AU1" if x < 11 else "AU0")
            put(im, x, hy - 1, "AU2" if x in (9, 10) else "AU1")
        for x in range(8, 12):
            put(im, x, hy - 2, "AU2" if x in (9, 10) else "L2")   # gold-emerald warlord crest!
        put(im, 7, hy + 1, "HR0"); put(im, 7, hy + 2, "HR0")
        put(im, 9, hy + 3, "HR0"); put(im, 10, hy + 3, "HR0"); put(im, 11, hy + 3, "HR0")  # warrior beard
    elif role == "legionario":
        # Bronze Montefortino helm with knob & cheekguards
        for x in range(7, 14):
            put(im, x, hy + 1, "AU1" if x < 11 else "AU0")
        for x in range(8, 13):
            put(im, x, hy, "AU2" if x < 10 else "AU1")
        put(im, 10, hy - 1, "AU2")
        put(im, 8, hy + 2, "AU0"); put(im, 12, hy + 2, "AU0")
    elif role == "velite":
        # Iconic wolf-pelt hood draped over head & shoulders
        for x in range(7, 14):
            put(im, x, hy, "P2" if x < 10 else "P1")
            put(im, x, hy - 1, "P1" if x in (8, 9, 10, 11) else "T")
        put(im, 7, hy + 1, "P1"); put(im, 7, hy + 2, "P0"); put(im, 7, hy + 3, "P0")
        put(im, 13, hy + 1, "P0")
    elif role == "fundeiro":
        # Hooded skirmisher headwrap
        for x in range(7, 13):
            put(im, x, hy, "D3" if x < 10 else "D2")
            put(im, x, hy - 1, "D2" if x in (8, 9, 10, 11) else "T")
        put(im, 7, hy + 1, "D1")
    else:
        # Lusitanian wild dark hair + leather/bronze brow band
        for x in range(7, 13):
            put(im, x, hy, "HR1" if x < 10 else "HR0")
            put(im, x, hy - 1, "HR0" if x in (8, 9, 10, 11) else "T")
        put(im, 7, hy + 1, "HR0"); put(im, 7, hy + 2, "HR0")
        if role == "lanceiro":
            for x in range(8, 12):
                put(im, x, hy + 1, "AU0")

    # Weapons (Right hand -> clear readable silhouettes!)
    if role in ("viriato", "espadeiro"):
        # Curved Iberian Falcata!
        if atk:
            # Forward sweeping curved slash
            for k in range(6):
                put(im, 13 + k // 2, 9 + bob + k, "I2" if k < 4 else "I1")
                put(im, 14 + k // 2, 8 + bob + k, "AU2" if role == "viriato" and k == 2 else "I2")
        else:
            for k in range(6):
                curve = 1 if k >= 4 else 0
                put(im, 14 + curve, 12 + bob - k, "I2" if k > 2 else "I1")
            put(im, 13, 13 + bob, "AU1")
    elif role == "lanceiro":
        # Tall Lusitanian Spear extending well above head (instantly readable!)
        if atk:
            for k in range(11):
                put(im, 9 + k, 12 + bob, "I2" if k >= 8 else "B2")
                if k >= 9:
                    put(im, 9 + k, 11 + bob, "I1")
        else:
            for y in range(1 + bob, 19 + bob):
                put(im, 15, y, "I2" if y < 4 + bob else ("I1" if y == 4 + bob else "B2"))
            put(im, 14, 2 + bob, "I1"); put(im, 16, 2 + bob, "I2")
    elif role == "fundeiro":
        # Whirling leather sling & stone
        if atk:
            for a_i in range(6):
                ang = a_i * 0.55
                sx = int(12 + math.cos(ang) * 5)
                sy = int(7 + bob + math.sin(ang) * 3)
                put(im, sx, sy, "B3" if a_i < 4 else "R4")
        else:
            for k in range(4):
                put(im, 14 + k // 2, 11 + bob + k, "B3")
            put(im, 16, 15 + bob, "R4")
    elif role == "legionario":
        # Gladius short sword
        if atk:
            for k in range(6):
                put(im, 13 + k, 12 + bob, "I2" if k > 1 else "AU1")
        else:
            for k in range(4):
                put(im, 14, 13 + bob - k, "I2" if k > 1 else "I1")
            put(im, 14, 14 + bob, "AU1")
    elif role == "velite":
        # Throwing javelin (hasta) held high
        if atk:
            for k in range(8):
                put(im, 10 + k, 6 + bob + k // 3, "I2" if k >= 6 else "B2")
        else:
            for k in range(11):
                put(im, 14 + (1 if k < 4 else 0), 4 + bob + k, "I2" if k < 2 else "B2")

    # Shields (Left hand — iconic front-left layer!)
    if role == "legionario":
        # Large rectangular crimson & gold Scutum tower shield
        sx = 4 + (1 if atk else 0)
        for y in range(10 + bob, 19 + bob):
            for x in range(sx, sx + 5):
                if x == sx or x == sx + 4 or y == 10 + bob or y == 18 + bob:
                    col = "AU1" if (x + y) % 2 == 0 else "AU0"
                elif x == sx + 2 and y == 14 + bob:
                    col = "AU2"
                else:
                    col = "C2" if x < sx + 3 else "C1"
                put(im, x, y, col)
    elif role in ("viriato", "espadeiro", "lanceiro"):
        # Round Iberian Caetra buckler
        cx, cy = 6 + (1 if atk else 0), 14 + bob
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dx * dx + dy * dy <= 5:
                    if dx == 0 and dy == 0:
                        col = "AU2" if role == "viriato" else "AU1"
                    elif dx * dx + dy * dy >= 4:
                        col = "AU1" if role == "viriato" else "B0"
                    else:
                        col = "L1" if role == "viriato" else "B2"
                    put(im, cx + dx, cy + dy, col)
    elif role == "velite":
        # Small round Parma shield
        cx, cy = 6, 14 + bob
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dx * dx + dy * dy <= 4:
                    put(im, cx + dx, cy + dy, "AU1" if (dx == 0 and dy == 0) else "P1")

    return add_outline(im)


def build_unit_sheets():
    roles = ["viriato", "espadeiro", "lanceiro", "fundeiro", "legionario", "velite"]
    sheets = {}
    for role in roles:
        sheet = Image.new("RGBA", (20 * 5, 24), PAL["T"])
        for f in range(5):
            sheet.paste(draw_soldier_frame(role, f), (f * 20, 0))
        sheet.save(UNITS_DIR / f"{role}.png")
        sheets[role] = sheet
    return sheets


# ─────────────────────────── 4. ROMAN OX-DRAWN SUPPLY CART (48x28 x 4 frames) ───────────────────────────

def draw_ox_cart_frame(frame: int) -> Image.Image:
    """
    48x28 Roman supply cart + pair of yoked oxen facing +X (right).
    frame 0: full load (3 bundles), walk A
    frame 1: full load (3 bundles), walk B
    frame 2: partial load (1-2 bundles)
    frame 3: empty/stripped cart
    """
    im = Image.new("RGBA", (48, 28), PAL["T"])
    step = 1 if frame == 1 else 0
    bundles = 3 if frame in (0, 1) else (1 if frame == 2 else 0)

    draw_shadow_oval(im, 15, 23, 12, 3.5, 115)
    draw_shadow_oval(im, 35, 23, 9, 3.5, 115)

    # Cart wooden wagon bed (left half: x=4..25)
    for y in range(12, 20):
        for x in range(5, 24):
            if y in (12, 19) or x in (5, 23):
                put(im, x, y, "B0")
            elif x % 4 == 0:
                put(im, x, y, "B1")
            else:
                put(im, x, y, "B2" if y < 16 else "B1")
    # Side rail posts
    for rx in (6, 11, 17, 22):
        for y in range(9, 13):
            put(im, rx, y, "B3" if y == 9 else "B2")
    for x in range(6, 23):
        put(im, x, 10, "B3")

    # Visible supply cargo (grain sacks, crates, wine amphorae)
    if bundles >= 1:
        for y in range(7, 13):
            for x in range(7, 13):
                put(im, x, y, "U2" if y < 9 else ("U1" if y < 11 else "U0"))
    if bundles >= 2:
        for y in range(6, 13):
            for x in range(13, 18):
                put(im, x, y, "AU1" if y == 8 else ("B3" if x == 13 else "B2"))
    if bundles >= 3:
        for y in range(7, 13):
            for x in range(18, 22):
                put(im, x, y, "C2" if y < 9 else "C1")   # Roman wine amphorae / crimson tarpaulin

    # Wooden spoked wheels (front & rear)
    for wx in (9, 20):
        wy = 20
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                d2 = dx * dx + dy * dy
                if 5 <= d2 <= 10:
                    put(im, wx + dx, wy + dy, "B1" if dy > 0 else "B3")
                elif d2 <= 1:
                    put(im, wx + dx, wy + dy, "I1")
                elif d2 < 5:
                    if (step == 0 and (dx == 0 or dy == 0)) or (step == 1 and abs(dx) == abs(dy)):
                        put(im, wx + dx, wy + dy, "B2")

    # Yoke shaft connecting cart to oxen
    for x in range(23, 38):
        put(im, x, 16, "B2"); put(im, x, 17, "B0")

    # Pair of draft oxen (rear ox offset slightly up-left, front ox lower)
    for ox_i, (ox, oy, c_lit, c_mid, c_drk) in enumerate(((30, 10, "B3", "B2", "B1"), (31, 14, "D3", "B2", "B0"))):
        leg_off = step if ox_i == 0 else (1 - step)
        # Body
        for y in range(oy, oy + 6):
            for x in range(ox, ox + 10):
                put(im, x, y, c_lit if y < oy + 2 else (c_drk if y > oy + 4 else c_mid))
        # Head & pale curved horns
        for y in range(oy, oy + 4):
            for x in range(ox + 9, ox + 13):
                put(im, x, y, c_mid if y < oy + 3 else c_drk)
        put(im, ox + 11, oy - 1, "P2"); put(im, ox + 12, oy - 2, "P2")
        put(im, ox + 10, oy - 1, "P1")
        # Legs
        for lx in (ox + 1 + leg_off, ox + 7 - leg_off):
            for ly in range(oy + 6, oy + 9):
                put(im, lx, ly, c_drk); put(im, lx + 1, ly, "B0")
    return add_outline(im)


def build_ox_cart():
    sheet = Image.new("RGBA", (48 * 4, 28), PAL["T"])
    for f in range(4):
        sheet.paste(draw_ox_cart_frame(f), (f * 48, 0))
    sheet.save(UNITS_DIR / "ox_cart.png")
    return sheet


def build_qa_contact_sheet(terrain: Image.Image, unit_sheets: dict, cart_sheet: Image.Image):
    """Generates a 4x nearest-neighbor QA contact sheet for visual inspection."""
    canvas = Image.new("RGBA", (320, 290), (20, 22, 26, 255))
    canvas.paste(terrain, (8, 8), terrain)
    # Props row
    prop_files = [
        "tree_cork_oak.png", "tree_pine.png", "roundhouse.png", "boulder_granite.png",
        "bush_heather.png", "prep_blockade.png", "prep_screen.png",
        "prep_false_trail.png", "prep_sling_perch.png", "prep_withdrawal.png", "supply_bundle.png",
    ]
    px, py = 8, 84
    for pf in prop_files:
        p = Image.open(PROPS_DIR / pf)
        if px + p.width + 6 > 312:
            px = 8
            py += 46
        canvas.paste(p, (px, py), p)
        px += p.width + 6
    # Units
    uy = py + 34
    for idx, (role, sh) in enumerate(unit_sheets.items()):
        col = idx % 2
        row = idx // 2
        canvas.paste(sh, (8 + col * 116, uy + row * 28), sh)
    # Cart
    canvas.paste(cart_sheet, (8, uy + 88), cart_sheet)
    big = canvas.resize((canvas.width * 4, canvas.height * 4), Image.Resampling.NEAREST)
    big.save(QA_DIR / "pixel_art_contact_4x.png")


def main():
    terrain = build_terrain_tileset()
    make_cork_oak().save(PROPS_DIR / "tree_cork_oak.png")
    make_pine_tree().save(PROPS_DIR / "tree_pine.png")
    make_roundhouse().save(PROPS_DIR / "roundhouse.png")
    make_boulder().save(PROPS_DIR / "boulder_granite.png")
    make_bush_heather().save(PROPS_DIR / "bush_heather.png")
    make_prep_props()
    unit_sheets = build_unit_sheets()
    cart_sheet = build_ox_cart()
    build_qa_contact_sheet(terrain, unit_sheets, cart_sheet)
    print("Pixel art assets generated in", ROOT)


if __name__ == "__main__":
    main()
