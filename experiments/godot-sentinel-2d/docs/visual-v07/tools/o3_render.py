"""Render O3 Oxthraca at game scale (16 px per tile) from o3_layout.json, reusing Astra's ruin atlas and the Vau sprites."""
import numpy as np, json, math, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import blur, noise, ss
from PIL import Image, ImageDraw, ImageFilter
S = __import__('os').environ.get('R2H_WORK', 'work'); V = __import__('os').environ.get('R2H_PROJECT', '..') + '/assets/vau'
L = json.load(open(f'{S}/out/o3_layout.json'))
TW, TH = L['tiles']; T = 16; W, H = TW * T, TH * T
rng = np.random.default_rng(147)
# ---------- terrain (in px)
yy, xx = np.mgrid[0:H, 0:W] / T
g = lambda cx, cy, rx, ry: np.exp(-(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2))
h = 64 * g(62, 52, 44, 36) + 54 * g(150, 57, 32, 27) + 26 * g(106, 86, 34, 10) + 16 * (1 - yy / TH) + 8 * g(30, 10, 40, 20)
rc = 106 + 5 * np.sin(yy / 13)
depth = np.interp(yy, [0, 40, 70, 84, 100, 120], [46, 40, 30, 12, 18, 14])
hw = np.interp(yy, [0, 30, 70, 84, 120], [3.5, 5.5, 7, 9, 7])
h = h - depth * np.exp(-((xx - rc) / hw) ** 2)
h = h + 3 * (noise(h.shape, 160, 3, 4) - 0.5) + 0.35 * (noise(h.shape, 24, 4, 2) - 0.5)
gy, gx = np.gradient(h, 1 / T * 2.8)   # metres per metre (tile = 2.8 m)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
lx, ly, lz = -0.55, -0.65, 0.52
nz = 1 / np.sqrt((gx * 1.4) ** 2 + (gy * 1.4) ** 2 + 1)
shade = np.clip(-(-gx * 1.4 * nz * lx + -gy * 1.4 * nz * ly) + nz * lz, 0, 1.2)
shade = 0.45 + 0.62 * shade
rav = np.exp(-((xx - rc) / (hw * 1.6)) ** 2)
# masks: inside the walled areas
def inside(cx, cy, rx, ry): return ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 < 1
acro = inside(62, 52, 25, 19); lower = inside(62, 55, 35, 28) & ~acro & (xx < 94); east = inside(148, 56, 18, 14)
town = acro | lower | east
n1 = noise(h.shape, 260, 5, 4); n2 = noise(h.shape, 40, 6, 3); n3 = noise(h.shape, 6, 7, 2)
grass = np.array([112, 128, 72]) / 255; dryg = np.array([158, 150, 92]) / 255; trampled = np.array([128, 122, 88]) / 255
heathc = np.array([118, 100, 96]) / 255; fern = np.array([66, 92, 52]) / 255; rockc = np.array([150, 146, 134]) / 255
south_face = ss(gy, -0.05, 0.25)
col = grass * (1 - south_face * 0.5)[..., None] + dryg * (south_face * 0.5)[..., None]
col = col * (1 - (town * 0.55)[..., None]) + trampled * (town * 0.55)[..., None]
hz = ss(n1 * 0.8 + ss(h, 55, 80) * 0.5 - town * 0.8, 0.5, 0.75)
col = col * (1 - hz[..., None] * 0.7) + heathc * (hz[..., None] * 0.7)
col = col * (1 - rav[..., None] * 0.65) + fern * (rav[..., None] * 0.65)
rk = ss(slope, 30, 48) * (0.6 + 0.4 * n2)
col = col * (1 - rk[..., None]) + rockc * rk[..., None]
col *= (0.9 + 0.18 * n2 + 0.10 * (n3 - 0.5))[..., None]
img = np.clip(col * shade[..., None], 0, 1)
# terrace retaining walls along contours on the occupied slopes
cont = np.abs(((h / 5.5) % 1) - 0.5) < 0.035
terr = cont & (slope > 4) & (slope < 30) & (inside(61, 57, 46, 37) | inside(148, 58, 25, 20)) & ~acro & ~east & (rav < 0.3) & (n2 > 0.3)
img[terr] = img[terr] * 0.55 + np.array([0.62, 0.60, 0.54]) * 0.45
base = Image.fromarray((img * 255).astype(np.uint8)).convert('RGBA')
d = ImageDraw.Draw(base)
# stream on the ravine floor
pts = [(float(106 + 5 * math.sin(y / 13)) * T, y * T) for y in np.linspace(0, TH, 120)]
d.line(pts, fill=(60, 84, 84, 255), width=9); d.line(pts, fill=(96, 128, 124, 255), width=4)
# ---------- streets and road
def paved(poly, w):
    P = [(x * T, y * T) for x, y in poly]
    d.line(P, fill=(98, 92, 74, 255), width=int(w * T + 5), joint='curve')
    d.line(P, fill=(132, 124, 104, 255), width=int(w * T), joint='curve')
for k, poly in L['streets'].items():
    if k == 'ravine_floor':
        d.line([(x * T, y * T) for x, y in poly], fill=(110, 100, 78, 200), width=10, joint='curve'); continue
    paved(poly, 1.35 if k in L['main_streets'] else 0.85)
earth = [(x * T, y * T) for x, y in L['road']]
d.line(earth, fill=(104, 88, 62, 255), width=40, joint='curve'); d.line(earth, fill=(150, 128, 92, 255), width=30, joint='curve')
for k, poly in L['tracks'].items():
    P = [(x * T, y * T) for x, y in poly]; d.line(P, fill=(104, 88, 62, 255), width=30, joint='curve'); d.line(P, fill=(146, 126, 92, 255), width=22, joint='curve')
# slab texture on paved ground
arr = np.asarray(base).astype(float)
pav = (np.abs(arr[..., 0] - 132) < 3) & (np.abs(arr[..., 1] - 124) < 3) & (np.abs(arr[..., 2] - 104) < 3)
cells = noise((H, W), 2.2, 9, 1)
arr[pav, :3] *= (0.82 + 0.3 * cells[pav])[:, None]
edge = pav & (np.abs(noise((H, W), 2.2, 10, 1) - 0.5) < 0.04)
arr[edge, :3] *= 0.7
base = Image.fromarray(arr.astype(np.uint8))
d = ImageDraw.Draw(base)
# ---------- walls (procedural dry stone)
def in_gap(a, gaps):
    return any(((a - g0) % 360) < ((g1 - g0) % 360 or 360) for g0, g1 in gaps)
STONE = [(78, 76, 72), (104, 100, 92), (126, 122, 112), (146, 140, 128), (168, 162, 148)]
rubble = []
def wall(wd, thick):
    pts = wd['points']; gaps = wd['gaps'] + wd.get('breaches', [])
    for (x0, y0, a0), (x1, y1, a1) in zip(pts[:-1], pts[1:]):
        if in_gap(a0, gaps) or in_gap(a1, gaps):
            rubble.append(((x0 + x1) / 2, (y0 + y1) / 2)); continue
        P0, P1 = (x0 * T, y0 * T), (x1 * T, y1 * T)
        d.line([P0, P1], fill=(52, 50, 46, 255), width=thick + 6)
        d.line([P0, P1], fill=(96, 92, 84, 255), width=thick)
        L_ = math.hypot(P1[0] - P0[0], P1[1] - P0[1]); nx_, ny_ = -(P1[1] - P0[1]) / (L_ + 1e-6), (P1[0] - P0[0]) / (L_ + 1e-6)
        for t in np.linspace(0, 1, max(2, int(L_ / 6))):
            for side in np.linspace(-0.4, 0.4, 3):
                cx = P0[0] + (P1[0] - P0[0]) * t + nx_ * thick * side + rng.normal(0, 1); cy = P0[1] + (P1[1] - P0[1]) * t + ny_ * thick * side + rng.normal(0, 1)
                c = STONE[rng.integers(1, 5)]; s_ = rng.integers(3, 6)
                d.rectangle([cx - s_, cy - s_ * 0.7, cx + s_, cy + s_ * 0.7], fill=c + (255,), outline=(60, 58, 52, 255))
        if rng.random() < 0.08: rubble.append(((x0 + x1) / 2, (y0 + y1) / 2))
for k, wd in L['walls'].items():
    wall(wd, {'high': 24, 'mid': 18, 'low': 14}[wd['height']])
for x, y in rubble:   # tumbled stones at gates and breaches
    for _ in range(14):
        cx, cy = x * T + rng.normal(0, 14), y * T + rng.normal(0, 10); s_ = rng.integers(2, 5)
        d.rectangle([cx - s_, cy - s_ * 0.7, cx + s_, cy + s_ * 0.7], fill=STONE[rng.integers(0, 5)] + (255,), outline=(60, 58, 52, 255))
# ---------- sprites (y-sorted)
atlas = Image.open(f'{S}/astra/courses.png').convert('RGBA')
cell = lambda c, r: atlas.crop((c * 64, r * 64, c * 64 + 64, r * 64 + 64))
spr = {}
def vau(n, sc):
    k = (n, sc)
    if k not in spr:
        im = Image.open(f'{V}/{n}.png').convert('RGBA'); spr[k] = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)
    return spr[k]
items = []   # (y_base_px, image, x_px, y_px, anchor)
KIND = {'house': [(0, 0), (2, 0)], 'footing': [(1, 0), (4, 0), (5, 0)], 'rafters': [(3, 0)], 'tower': [(6, 0)], 'store': [(0, 2)], 'forge': [(1, 2)]}
compounds = {}
for s in L['structures']:
    compounds.setdefault(s['compound'], []).append(s)
    if s['kind'] in KIND:
        c, r = KIND[s['kind']][rng.integers(0, len(KIND[s['kind']]))]
        im_ = cell(c, r).resize((80, 80), Image.NEAREST)
        items.append((s['y'] * T, im_, s['x'] * T, s['y'] * T, (40, 67)))
# compound enclosures: low broken rings around family groups
for k, ss_ in compounds.items():
    if len(ss_) < 2: continue
    cx = np.mean([s['x'] for s in ss_]) * T; cy = np.mean([s['y'] for s in ss_]) * T + 6; r = (2.6 + 1.1 * len(ss_) ** 0.5) * T
    a0 = rng.uniform(0, 6.28); seg = []
    for a in np.linspace(a0, a0 + 2 * math.pi * 0.82, 50):   # a low enclosure wall, open where the yard meets the street
        rr = r * (1 + 0.08 * math.sin(3 * a)); seg.append((cx + rr * math.cos(a), cy + rr * 0.8 * math.sin(a)))
    d.line(seg, fill=(64, 62, 56, 255), width=8, joint='curve'); d.line(seg, fill=(120, 116, 106, 255), width=5, joint='curve')
    for q in seg[::2]:
        s_ = rng.integers(2, 4); d.rectangle([q[0] - s_, q[1] - s_ * 0.7, q[0] + s_, q[1] + s_ * 0.7], fill=STONE[rng.integers(2, 5)] + (255,), outline=(60, 58, 52, 255))
# council house: a large stone ring with an inner bench and the cold hearth
cx, cy = L['council'][0] * T, L['council'][1] * T
for rr, n_, sz in ((58, 110, 5), (44, 80, 3)):
    for a in np.linspace(0, 2 * math.pi, n_):
        if 1.35 < a < 1.75 and rr == 58: continue      # doorway to the south
        px, py = cx + rr * math.cos(a), cy + rr * 0.82 * math.sin(a)
        d.rectangle([px - sz, py - sz * 0.7, px + sz, py + sz * 0.7], fill=STONE[rng.integers(2, 5)] + (255,), outline=(56, 54, 48, 255))
items.append((cy, cell(7, 0), cx, cy + 10, (32, 54)))
# bath house in the ravine: stepped stone chambers and the carved slab
bx, by = 101.5 * T, 73 * T
for i, (w_, h_) in enumerate(((60, 40), (40, 30), (24, 20))):
    d.rectangle([bx - w_, by - h_ + i * 14, bx + w_, by + h_ + i * 14], outline=(70, 66, 60, 255), width=8)
d.polygon([(bx - 30, by + 36), (bx + 30, by + 30), (bx + 26, by + 46), (bx - 26, by + 50)], fill=(176, 168, 150, 255), outline=(80, 76, 68, 255))
# gates: posts and threshold stones at the main openings
for gx_, gy_, o in L['gates']:
    c = (6, 1) if o == 'S' else (7, 1)
    items.append((gy_ * T, cell(*c), gx_ * T, gy_ * T, (32, 54))); items.append((gy_ * T - 1, cell(6, 2), gx_ * T, gy_ * T + 6, (32, 54)))
# discoveries' own props
items.append((108 * T, cell(2, 2), 88 * T, 108 * T, (32, 54)))     # abandoned cart on the approach
sx_, sy_ = L['shrine']
items.append((sy_ * T, cell(3, 2), sx_ * T, sy_ * T, (32, 54)))      # cairn
for dx, dy in ((-3, 0), (3, -1)): items.append(((sy_ + dy) * T, cell(5, 2), (sx_ + dx) * T, (sy_ + dy) * T, (32, 54)))   # standing stones
items.append((5 * T, cell(5, 2), 104 * T, 6 * T, (32, 54)))
for i in range(9):   # the orchard on the east terraces
    ox, oy = L['orchard'][0] - 4 + (i % 3) * 4 + rng.normal(0, 0.6), L['orchard'][1] - 4 + (i // 3) * 3.4
    items.append((oy * T, cell(4, 2), ox * T, oy * T, (32, 54)))
# vegetation: reclaiming the city
def scatter(n, sel, names):
    ys, xs = np.nonzero(sel[::8, ::8]); 
    if len(ys) == 0: return
    idx = rng.choice(len(ys), size=min(n, len(ys)), replace=False)
    for i in idx:
        x, y = xs[i] * 8 + rng.integers(0, 8), ys[i] * 8 + rng.integers(0, 8)
        nm, sc = names[rng.integers(0, len(names))]
        im = vau(nm, sc); items.append((y, im, x, y, (im.width // 2, im.height - 4)))
road_mask = np.asarray(base)[..., 0] < 0   # placeholder
paved_like = pav
free = ~paved_like
outside = ~inside(61, 57, 47, 38) & ~inside(148, 58, 26, 21)
scatter(380, outside & (rav < 0.4) & (n1 > 0.42) & free & (yy < 112), [('oak', 0.42), ('holm', 0.40), ('pine', 0.45), ('oak', 0.36)])
scatter(160, (rav > 0.5) & free, [('oak', 0.38), ('poplar', 0.5), ('pine', 0.42)])
scatter(40, east & free & (n2 > 0.45), [('oak', 0.34), ('holm', 0.32)])
scatter(30, (acro | lower) & free & (n2 > 0.55), [('holm', 0.26), ('scrub', 0.9)])
scatter(420, free & (rav < 0.5), [('heather', 0.8), ('scrub', 0.8), ('heather', 0.65)])
scatter(110, free & ~town & (rk > 0.2) | (free & ~town & (n3 > 0.92)), [('granite', 0.7), ('rock', 0.8)])
items.sort(key=lambda t: t[0])
for yb, im, x, y, (ax, ay) in items:
    sh = Image.new('RGBA', im.size, (0, 0, 0, 0)); sh.putalpha(im.getchannel('A').point(lambda v: int(v * 0.28)))
    base.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)), (int(x - ax + 5), int(y - ay + 5)))
    base.alpha_composite(im, (int(x - ax), int(y - ay)))
# light grade: soft overcast, warm in the light, no rain
a = np.asarray(base.convert('RGB')).astype(float) / 255
cloud = 1 - 0.08 * ss(noise((H, W), 500, 12, 3), 0.5, 0.8)
a = np.clip((a * cloud[..., None] - 0.5) * 1.05 + 0.5 + np.array([0.01, 0.005, -0.005]), 0, 1)
full = Image.fromarray((a * 255).astype(np.uint8))
full.save(f'{S}/out/o3_full.png')
full.resize((W // 2, H // 2), Image.LANCZOS).save(f'{S}/out/o3_overview.png')
np.save(f'{S}/out/o3_height.npy', h.astype(np.float32))
print('ok', W, H)
