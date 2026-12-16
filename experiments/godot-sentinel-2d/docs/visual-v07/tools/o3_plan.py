"""O3 plan on parchment: districts, walls with gates and breaches, streets, ravine, numbered discoveries, exits, scale bar, the current 180x140 m field as a dashed box. Plus a scale comparison against the actual V0.6 Godot overview."""
import numpy as np, json
from PIL import Image, ImageDraw, ImageFont
S = __import__('os').environ.get('R2H_WORK', 'work'); D = __import__('os').environ.get('R2H_PROJECT', '..') + '/docs'
L = json.load(open(f'{S}/out/o3_layout.json')); MPT = L['metres_per_tile']
K = 8; M = 70; W, H = 192 * K + 2 * M, 120 * K + 2 * M + 60
F = lambda s: ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', s)
INK, FAINT, WALL, RED = (58, 42, 26), (120, 100, 72), (74, 54, 34), (140, 52, 34)
h = np.load(f'{S}/out/o3_height.npy'); h = np.asarray(Image.fromarray(h).resize((192 * K, 120 * K), Image.BILINEAR))
gy, gx = np.gradient(h); shade = np.clip(0.5 + (gx - gy) * 0.9, 0, 1)
base = np.array([228, 214, 184], float); tint = (h - h.min()) / (h.max() - h.min())
a = base * (0.86 + 0.14 * tint[..., None]) * (0.82 + 0.3 * shade[..., None])
im = Image.new('RGB', (W, H), (224, 210, 180)); im.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), (M, M))
d = ImageDraw.Draw(im)
P = lambda x, y: (M + x * K, M + y * K)
# contours every 8 m
for lv in range(-24, 76, 8):
    m = (h >= lv).astype(np.int8); e = (np.abs(np.diff(m, axis=0))[:, :-1] | np.abs(np.diff(m, axis=1))[:-1, :])
    ys, xs = np.nonzero(e)
    for x, y in zip(xs[::2], ys[::2]): d.point((M + x, M + y), fill=(170, 150, 116))
rv = L['ravine']['center']; d.line([P(x, y) for x, y in rv], fill=(96, 128, 140), width=3)
for name, pts in L['streets'].items():
    w = 5 if name in L['main_streets'] else 2
    d.line([P(x, y) for x, y in pts], fill=(168, 146, 108) if name != 'ravine_floor' else (110, 130, 120), width=w, joint='curve')
d.line([P(x, y) for x, y in L['road']], fill=(150, 120, 80), width=4, joint='curve')
for pts in L['tracks'].values(): d.line([P(x, y) for x, y in pts], fill=(150, 120, 80), width=3)
TH = {'high': 6, 'mid': 5, 'low': 4}
for wl in L['walls'].values():
    pts = wl['points']; n = len(pts); cut = set()
    for g0, g1 in wl['gaps'] + wl.get('breaches', []):
        cut |= {i % n for i in range(g0, g1)}
    for i in range(n):
        if i in cut or (i + 1) % n in cut: continue
        j = (i + 1) % n
        if j == 0 and np.hypot(pts[0][0] - pts[-1][0], pts[0][1] - pts[-1][1]) > 4: continue  # open arc: do not close it
        d.line([P(*pts[i][:2]), P(*pts[j][:2])], fill=WALL, width=TH[wl['height']])
    for g0, g1 in wl.get('breaches', []):
        for i in range(g0, g1, 2): x, y = pts[i % n][:2]; d.ellipse([P(x, y)[0] - 2, P(x, y)[1] - 2, P(x, y)[0] + 2, P(x, y)[1] + 2], fill=FAINT)
SYM = {'house': (96, 74, 52), 'footing': (150, 128, 98), 'rafters': (124, 96, 64), 'store': (160, 118, 52), 'council': RED, 'forge': (70, 70, 74), 'tower': (60, 60, 60), 'bath': (80, 110, 120)}
for s in L['structures']:
    x, y = P(s['x'], s['y']); r = 13 if s['kind'] in ('council', 'bath') else 9 if s['kind'] in ('house', 'store', 'forge', 'tower') else 7
    d.ellipse([x - r, y - r, x + r, y + r], outline=SYM[s['kind']], width=3 if s['kind'] != 'footing' else 2)
    if s['kind'] == 'house': d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=SYM['house'])
for gx_, gy_, side in L['gates']:
    x, y = P(gx_, gy_); d.rectangle([x - 5, y - 5, x + 5, y + 5], fill=(236, 224, 196), outline=INK, width=2)
# current playable field, true size, centred on the acropolis for comparison
fw, fh = 180 / MPT, 140 / MPT; cx, cy = 62, 62
x0, y0 = P(cx - fw / 2, cy - fh / 2); x1, y1 = P(cx + fw / 2, cy + fh / 2)
for t in range(int(x0), int(x1), 16): d.line([(t, y0), (min(t + 9, x1), y0)], fill=RED, width=2); d.line([(t, y1), (min(t + 9, x1), y1)], fill=RED, width=2)
for t in range(int(y0), int(y1), 16): d.line([(x0, t), (x0, min(t + 9, y1))], fill=RED, width=2); d.line([(x1, t), (x1, min(t + 9, y1))], fill=RED, width=2)
d.text((x0 + 6, y0 + 6), 'current Oxthraca field, 180 x 140 m', font=F(14), fill=RED)
for i, (k, (x, y)) in enumerate(L['discoveries'].items()):
    px, py = P(x, y); d.ellipse([px - 12, py - 12, px + 12, py + 12], fill=(40, 30, 20)); t = str(i)
    d.text((px - d.textlength(t, font=F(15)) / 2, py - 10), t, font=F(15), fill=(236, 210, 140))
for k, (x, y) in L['exits'].items():
    px, py = P(x, y); d.text((px + (8 if x < 5 else -150 if x > 180 else 10), py + (6 if y < 3 else -24)), f'exit: {k}', font=F(15), fill=INK)
sx, sy = P(*L['spawn']); d.polygon([(sx, sy - 10), (sx - 8, sy + 6), (sx + 8, sy + 6)], fill=RED); d.text((sx + 12, sy - 10), 'arrival', font=F(14), fill=RED)
for txt, (x, y) in [('WEST HEIGHT · ACROPOLIS', (36, 30)), ('LOWER TOWN', (18, 84)), ('RAVINE', (113, 26)), ('BROKEN SADDLE', (104, 92)), ('EAST HEIGHT', (140, 36)), ('TERRACES', (150, 96))]:
    d.text(P(x, y), txt, font=F(16), fill=FAINT)
d.text((M, 18), 'O3 · Oxthraca, the Broken Saddle — proposed plan (concept, not engine output)', font=F(22), fill=INK)
# scale bar
bx, by = M, H - 70; m100 = 100 / MPT * K
for i in range(5):
    d.rectangle([bx + i * m100 / 2, by, bx + (i + 1) * m100 / 2, by + 8], fill=INK if i % 2 == 0 else (236, 224, 196), outline=INK)
d.text((bx, by + 12), '0', font=F(13), fill=INK); d.text((bx + 2 * m100 - 30, by + 12), '200 m', font=F(13), fill=INK)
d.text((bx, by + 34), f'192 x 120 tiles · {MPT} m per tile · about {192 * MPT:.0f} x {120 * MPT:.0f} m', font=F(14), fill=INK)
lx = W - 700
for i, (k, c) in enumerate([('house standing', SYM['house']), ('roofless / footing', SYM['footing']), ('collapsed roof', SYM['rafters']), ('store, forge, tower', SYM['store']), ('council / bath', RED)]):
    d.ellipse([lx + i * 128, by - 2, lx + i * 128 + 14, by + 12], outline=c, width=3); d.text((lx + i * 128 + 20, by - 2), k, font=F(12), fill=INK)
d.text((lx, by + 26), 'numbers = discoveries 0–9 (same ids as today) · squares = gates', font=F(13), fill=INK)
im.save(f'{S}/out/o3_plan.png')
# scale comparison: the real V0.6 Godot still (1280x720 frame, at most the 1024x640 px field) next to the new city, same metres per pixel
k2 = 3.0; cw, ch = int(192 * MPT * k2 / 2), int(120 * MPT * k2 / 2)   # 1.5 px per m
new = Image.open(f'{S}/out/o3_overview.png').resize((cw, ch), Image.LANCZOS)
old = Image.open(f'{D}/oxthraca/01-overview.png')
ow, oh = int(180 * 1.5), int(140 * 1.5); oldr = old.resize((ow, int(ow * 720 / 1280)), Image.LANCZOS)
cmp = Image.new('RGB', (cw + ow + 120, ch + 150), (20, 16, 12)); dc = ImageDraw.Draw(cmp)
cmp = Image.new('RGB', (cw + ow + 120, ch + 190), (20, 16, 12)); dc = ImageDraw.Draw(cmp)
cmp.paste(oldr, (40, 80 + (oh - oldr.size[1]) // 2)); dc.rectangle([40, 80, 40 + ow, 80 + oh], outline=(200, 90, 60), width=2)
cmp.paste(new, (ow + 80, 80))
dc.text((40, 24), 'Scale comparison at 1.5 px per metre', font=F(24), fill=(214, 178, 96))
dc.multiline_text((40, 80 + oh + 14), 'Before: the whole current field,\n180 x 140 m (scenario size_m).\nInside: actual Godot screenshot\n(V0.6 docs), fitted for orientation.', font=F(14), fill=(236, 226, 204), spacing=5)
dc.text((ow + 80, ch + 92), f'After: O3 concept image, about {192 * MPT:.0f} x {120 * MPT:.0f} m, 61 structures. About 7.2x the area.', font=F(15), fill=(236, 226, 204))
cmp.save(f'{S}/out/o3_scale.png')
print(im.size, cmp.size)
