"""Gameplay-zoom mockup: the painted terrain at the game's 28 px/km with company, patrol, fog and a restrained HUD."""
import numpy as np, json, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import ss, blur
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = __import__('os').environ.get('R2H_WORK', 'work'); G = __import__('os').environ.get('R2H_PROJECT', '..') + '/assets'
x0, y0, res = 92, 158, 35.71; kpx = 1000 / res
im = Image.open(f'{S}/out/closeup_gameplay.png').convert('RGBA'); W, H = im.size
L = json.load(open(f'{S}/out/r2h_layout.json')); P = {s['id']: s for s in L['sites']}
loc = lambda xk, yk: ((xk - x0) * kpx, (yk - y0) * kpx)
cx, cy = loc(124.5, 168.5)   # the company, marching east of Monsanto
# fog of war: what the company has not seen is muted and cool, never black
yy, xx = np.mgrid[0:H, 0:W]
seen = np.clip(1 - ss(np.hypot(xx - cx, yy - cy) / kpx, 12, 19), 0, 1)
trail = np.zeros((H, W))
for t in np.linspace(0, 1, 40):   # the way already marched, from the north-west
    px, py = cx - 420 * (1 - t), cy - 300 * (1 - t)
    trail = np.maximum(trail, 1 - ss(np.hypot(xx - px, yy - py) / kpx, 6, 11))
seen = np.maximum(seen, trail)
a = np.asarray(im.convert('RGB')).astype(float) / 255
grey = a.mean(axis=2, keepdims=True)
fog = a * 0.45 + grey * 0.35 + np.array([0.10, 0.11, 0.12]) * 0.55
a = a * seen[..., None] + fog * (1 - seen[..., None])
im = Image.fromarray((a * 255).astype(np.uint8)).convert('RGBA')
sheet = Image.open(f'{G}/vau/people32.png').convert('RGBA')
fr = lambda r, c=0: sheet.crop((c * 72, r * 56, c * 72 + 72, r * 56 + 56))
def put(img, spr, x, y, sc=0.75, flip=False):
    s = spr.resize((int(72 * sc), int(56 * sc)), Image.NEAREST)
    if flip: s = s.transpose(Image.FLIP_LEFT_RIGHT)
    sh = Image.new('RGBA', s.size, (0, 0, 0, 0)); sh.putalpha(s.getchannel('A').point(lambda v: int(v * 0.35)))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(2)), (int(x - s.width / 2 + 3), int(y - s.height + 4)))
    img.alpha_composite(s, (int(x - s.width / 2), int(y - s.height)))
for i, (dx, dy, r) in enumerate([(-14, 6, 5), (12, 8, 8), (0, 0, 0)]):
    put(im, fr(r, 2), cx + dx, cy + dy)
# a Roman patrol on the road ahead, only visible because it is within sight
for dx, dy in [(0, 0), (16, 6), (-14, 8), (4, 14)]:
    put(im, fr(16, 3), cx + 300 + dx, cy + 170 + dy, flip=True)
d = ImageDraw.Draw(im)
f = ImageFont.truetype('/usr/share/fonts/truetype/crosextra/Caladea-Regular.ttf', 15)
fu = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', 15)
fs = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', 13)
GOLD, CREAM, INK = (214, 178, 96), (236, 226, 204), (18, 14, 10)
for s in L['sites']:
    x, y = loc(*s['cell_km'])
    if 0 < x < W and 0 < y < H and seen[int(y), int(x)] > 0.5 and s['kind'] in ('village', 'castro', 'fort', 'refuge'):
        t = s['name']; tw = d.textlength(t, font=f)
        d.text((x - tw / 2, y + 8), t, font=f, fill=CREAM, stroke_width=2, stroke_fill=INK)
# HUD: one thin top bar, a short log, contextual actions; black, brown and muted gold
bar = Image.new('RGBA', (W, 40), (14, 11, 8, 225)); im.alpha_composite(bar, (0, 0))
d.line([(0, 40), (W, 40)], fill=(120, 96, 52, 255), width=1)
d.text((18, 11), '9 May 147 BC  ·  16:00  ·  overcast', font=fu, fill=CREAM)
right = 'marching  ·  13/13 fit  ·  Food 54 (21 d)  ·  Silver 20  ·  Fame 25'
d.text((W - 18 - d.textlength(right, font=fu), 11), right, font=fu, fill=CREAM)
log = ['15h  Smoke over the far ridge.', '16h  Romans on the river road.']
box = Image.new('RGBA', (300, 52), (14, 11, 8, 200)); im.alpha_composite(box, (12, H - 64))
for i, t in enumerate(log): d.text((24, H - 58 + i * 21), t, font=fs, fill=(214, 204, 182) if i == 0 else GOLD)
acts = ['Rest', 'Lie in ambush', 'Halt', 'The company']
x = W - 16
for t in reversed(acts):
    tw = d.textlength(t, font=fu); x -= tw + 26
    im.alpha_composite(Image.new('RGBA', (int(tw + 20), 32), (14, 11, 8, 215)), (int(x), H - 46))
    d.rectangle([x, H - 46, x + tw + 20, H - 14], outline=(110, 88, 48), width=1)
    d.text((x + 10, H - 40), t, font=fu, fill=CREAM if t != 'Lie in ambush' else GOLD)
# contextual card next to the sighted patrol
px, py = cx + 300, cy + 170
card = Image.new('RGBA', (246, 70), (14, 11, 8, 228)); im.alpha_composite(card, (int(px + 34), int(py - 70)))
d.rectangle([px + 34, py - 70, px + 280, py], outline=(110, 88, 48), width=1)
d.text((px + 46, py - 62), 'Roman patrol', font=fu, fill=GOLD)
d.text((px + 46, py - 40), '8 men · moving west · has not seen us', font=fs, fill=CREAM)
d.text((px + 46, py - 22), 'Cover here: woodland', font=fs, fill=(190, 180, 160))
im.convert('RGB').save(f'{S}/out/r2h_gameplay_mockup.png')
