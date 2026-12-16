"""Paint an R2-H landscape image from elevation + drainage. Used by the regional map, close-ups and gameplay mockup."""
import numpy as np, math, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import *
from PIL import Image, ImageDraw

C = {k: np.array(v, float) / 255 for k, v in dict(
    grass_wet=(104, 128, 66), grass_dry=(176, 160, 98), grass_high=(128, 130, 84), meadow=(132, 146, 70),
    field_gold=(200, 174, 106), field_green=(140, 148, 72), fallow=(156, 128, 86),
    oak=(58, 80, 42), oak_lit=(96, 116, 56), holm=(70, 82, 52), pine=(42, 62, 46), riparian=(60, 92, 50),
    heath=(116, 96, 86), broom=(150, 140, 74), rock=(176, 170, 156), rock_dark=(112, 108, 102),
    water=(54, 88, 96), water_hi=(92, 128, 128), bank=(78, 86, 60), road=(186, 160, 118), track=(160, 136, 100)).items()}

def lerp(a, b, t): return a + (b - a) * t[..., None]

def paint(E, res_m, A, R, acc_cell_km, scale, seed=1, exag=2.0, tree_r=1.2, tree_step=3, river_k=1.0,
          lat_south=None, west_wet=None, settle=None, river_min=60.0):
    """E: elevation (m) at res_m per px. A/R: drainage on a grid `scale` times coarser (acc in km2).
    lat_south / west_wet: (h,w) 0..1 climate gradients (south warmth, Atlantic wetness). settle: (h,w) 0..1 cleared land."""
    h, w = E.shape; px_km = res_m / 1000
    gy, gx = np.gradient(E, res_m)
    slope = np.degrees(np.arctan(np.hypot(gx, gy)))
    rel = E - blur(E, 2000 / res_m)            # local relief (ridges +, valleys -)
    relbig = E - blur(E, 9000 / res_m)
    north = -gy / (np.hypot(gx, gy) + 1e-6)     # +1 facing north (image up)
    n1 = noise(E.shape, 220 * 125 / res_m, seed); n2 = noise(E.shape, 60 * 125 / res_m, seed + 1); n3 = noise(E.shape, 14, seed + 2, 2)
    south = lat_south if lat_south is not None else np.zeros_like(E)
    wet = west_wet if west_wet is not None else np.full(E.shape, 0.5)
    # rivers raster (distance proxy for moisture) from drainage
    riv = np.zeros((h, w), np.float32)
    Ab = np.asarray(Image.fromarray(A.astype(np.float32), 'F').resize((w, h), Image.NEAREST))
    near = blur((Ab > river_min).astype(float), 1200 / res_m)
    moist = np.clip(0.35 * wet + 0.35 * ss(near, 0.0, 0.25) + 0.15 * ss(north, -0.3, 0.8) + 0.25 * (n1 - 0.5), 0, 1)
    # --- ground albedo
    dry = np.clip(0.75 * south + 0.4 * (1 - wet) - 0.35 * moist + 0.2 * (n1 - 0.5), 0, 1)
    g = lerp(C['grass_wet'], C['grass_dry'], ss(dry, 0.25, 0.85))
    g = lerp(g, C['grass_high'], ss(E, 900, 1500))
    g = lerp(g, C['meadow'], ss(near, 0.15, 0.5) * ss(-rel, -10, 60) * 0.6)
    g *= (0.90 + 0.20 * n2)[..., None]
    n4 = noise(E.shape, 35 * 125 / res_m, seed + 31, 3)
    g = lerp(g, g * np.array([1.06, 0.98, 0.86]), ss(n4, 0.55, 0.8) * ss(dry, 0.4, 0.8))   # straw and ochre patches in dry grass
    g = lerp(g, g * np.array([0.92, 0.98, 0.94]), ss(n4, 0.2, 0.0 + 0.45) * 0.0)
    # heath and broom on high ground / ridges
    heath = np.clip(ss(E, 950, 1450) + ss(rel, 60, 200) * 0.6 + (n2 - 0.5) * 0.5, 0, 1) * (1 - ss(-rel, 0, 80))
    hcol = lerp(C['heath'], C['broom'], ss(n1, 0.45, 0.75) * (1 - ss(E, 1300, 1700)))
    g = lerp(g, hcol, heath * 0.85)
    # granite: steep or very high, broken by noise
    rock = np.clip(ss(-rel, 70, 220) * ss(slope, 14, 28) * 0.9 + ss(slope, 22, 38) * 0.9 + ss(E, 1550, 1950) * 0.8 + ss(rel, 140, 320) * 0.5 - 0.35 + 0.6 * (n3 - 0.5), 0, 1)
    g = lerp(g, lerp(C['rock_dark'], C['rock'], ss(n2, 0.3, 0.8)), rock * 0.9)
    # cultivated land near settlements on gentle valley ground
    if settle is not None:
        org = noise(E.shape, 10 * 125 / res_m, seed + 41, 3)
        fields = ss(settle * 0.85 + (org - 0.5) * 0.9 - ss(rel, 10, 80) * 0.5, 0.42, 0.62) * ss(-slope, -8, -3) * (1 - rock)
        cells = noise(E.shape, 18 * 125 / res_m, seed + 9, 1)
        fc = np.where((cells > 0.62)[..., None], C['field_gold'], np.where((cells < 0.38)[..., None], C['field_green'], C['fallow']))
        g = lerp(g, fc, fields * 0.7)
    else:
        fields = np.zeros_like(E)
    # --- woodland density: distinct forest masses and clearings, not an even carpet
    nm = noise(E.shape, 90 * 125 / res_m, seed + 21, 3)
    raw = (0.40 * moist + 0.30 * (1 - ss(E, 1100, 1450)) + 0.55 * (nm - 0.5) + 0.30 * (n1 - 0.5)
           - 0.7 * rock - 0.6 * heath * ss(E, 1050, 1350) - ss(slope, 32, 44) * 0.4 - 1.2 * fields
           - 0.30 * ss(dry, 0.45, 0.9) + 0.25 * ss(near, 0.3, 0.7) - 0.25 * ss(rel, 80, 220))
    dryz = ss(dry, 0.45, 0.8)
    if res_m <= 60: raw = raw + (noise(E.shape, 9, seed + 51, 3) - 0.5) * 0.35
    wood = ss(raw + 0.30 * dryz, 0.28, 0.52) * 0.95 * (1 - dryz) + dryz * (0.10 + 0.22 * nm) * (1 - rock) * (1 - fields)
    open_ = 1 - wood
    # open ground in the west reads as green pasture and bracken, in the east as golden grass
    # under-canopy darkening so forest masses read between trees
    g = lerp(g, C['oak'] * 0.8, ss(wood, 0.35, 0.7) * 0.75)
    # --- relief shading
    lx, ly, lz = -0.55, -0.62, 0.56
    nz = 1 / np.sqrt((gx * exag) ** 2 + (gy * exag) ** 2 + 1)
    nx_, ny_ = -gx * exag * nz, -gy * exag * nz
    d = np.clip(-(nx_ * lx + ny_ * ly) + nz * lz, 0, 1.2)
    sky = np.clip(0.5 + rel / 300 + relbig / 1000, 0.1, 1.0)
    hyps = 0.94 + 0.14 * ss(E, 200, 1900)
    shade = (0.36 + 0.70 * d + 0.20 * (sky - 0.5)) * hyps
    clouds = 1 - 0.09 * ss(noise(E.shape, 700 * 125 / res_m, seed + 5, 3), 0.55, 0.8)
    img = g * (shade * clouds)[..., None]
    if res_m <= 60:
        rng0 = np.random.default_rng(seed + 61)
        micro = noise(E.shape, 3, seed + 71, 2)
        img *= (0.90 + 0.20 * micro)[..., None]
        sp = rng0.random(E.shape)
        tuft = (sp < 0.10 * (1 - wood)) & (rock < 0.5)
        img[tuft] *= np.where(heath[tuft][:, None] > 0.4, np.array([0.80, 0.72, 0.80]), np.array([0.84, 0.88, 0.80]))
        # granite tors: light-topped boulders with cast shadows where rock dominates
        by, bx = np.nonzero((sp > 0.9975 - 0.010 * rock) & (rock > 0.35))
        cols = (C['rock'] * (0.95 + 0.15 * rng0.random(by.size))[:, None]) * np.clip(shade[by, bx], 0.6, 1.2)[:, None]
        stamp_trees(img, by, bx, 1.6, cols, shadow=0.45, hi=1.18)
    # --- trees
    rng = np.random.default_rng(seed + 3)
    st = tree_step
    yy, xx = np.mgrid[0:h:st, 0:w:st]
    yy = (yy + rng.integers(0, st, yy.shape)).ravel(); xx = (xx + rng.integers(0, st, xx.shape)).ravel()
    m = (yy < h) & (xx < w); yy, xx = yy[m], xx[m]
    p = wood[yy, xx]; keep = rng.random(p.shape) < p ** 1.3 * 0.95
    yy, xx = yy[keep], xx[keep]
    t = rng.random(yy.shape)
    hi_ = ss(E[yy, xx], 700, 1300); dr = dry[yy, xx]
    base = np.where((t < 0.25 * hi_ + 0.08)[:, None], C['pine'],
            np.where((t < 0.55 * dr)[:, None], C['holm'], lerp(C['oak'], C['oak_lit'], rng.random(yy.shape))))
    rip = ss(near[yy, xx], 0.4, 0.8)[:, None]; base = base * (1 - rip * 0.5) + C['riparian'] * rip * 0.5
    sh = (shade * clouds)[yy, xx][:, None]
    cols = base * np.clip(sh * 1.05, 0.35, 1.25) * (0.84 + 0.30 * rng.random(yy.shape))[:, None] * (1 + 0.10 * (rng.random((yy.size, 3)) - 0.5))
    big = rng.random(yy.shape) < 0.45
    stamp_trees(img, yy[~big], xx[~big], tree_r * 0.8, cols[~big])
    stamp_trees(img, yy[big], xx[big], tree_r * 1.15, cols[big])
    return np.clip(img, 0, 1), dict(slope=slope, rel=rel, wood=wood, rock=rock, moist=moist, dry=dry, near=near)

def draw_rivers(img, A, R, scale, thresh, wfun, ss_=2, smooth=3):
    """Draw drainage polylines (grid `scale` px per cell) onto img with banks; width px = wfun(acc)."""
    h, w, _ = img.shape
    base = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((w * ss_, h * ss_), Image.BILINEAR)
    dr = ImageDraw.Draw(base)
    paths = river_paths(A, R, thresh)
    k = scale * ss_
    lines = []
    for p in paths:
        pts = [((x + 0.5) * k, (y + 0.5) * k) for y, x, a in p]
        accs = [a for y, x, a in p]
        sp = chaikin(pts, smooth); sa = np.interp(np.linspace(0, len(accs) - 1, len(sp)), np.arange(len(accs)), accs)
        lines.append((sp, sa))
    for pass_, col, extra in ((0, C['bank'], 1.0), (1, C['water'], 0.0), (2, C['water_hi'], -0.45)):
        c = tuple(int(v * 255) for v in col)
        for sp, sa in lines:
            for i in range(len(sp) - 1):
                wpx = wfun(sa[i]) * ss_
                ww = wpx + extra * ss_ * 1.6 if pass_ < 2 else wpx * 0.35
                if pass_ == 2 and wpx < 3 * ss_: continue
                ww = max(1, int(round(ww)))
                dr.line([sp[i], sp[i + 1]], fill=c, width=ww)
                if ww > 3: dr.ellipse([sp[i][0] - ww / 2, sp[i][1] - ww / 2, sp[i][0] + ww / 2, sp[i][1] + ww / 2], fill=c)
    out = np.asarray(base.resize((w, h), Image.LANCZOS)).astype(float) / 255
    return out, lines
