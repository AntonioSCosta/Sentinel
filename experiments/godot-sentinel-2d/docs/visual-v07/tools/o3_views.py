"""Gameplay-zoom views of O3 (the current visit camera is 1.65x): approach on the south road, and a street in the acropolis."""
import numpy as np, json, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import ss
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = __import__('os').environ.get('R2H_WORK', 'work'); V = __import__('os').environ.get('R2H_PROJECT', '..') + '/assets/vau'
L = json.load(open(f'{S}/out/o3_layout.json')); T = 16
full = Image.open(f'{S}/out/o3_full.png').convert('RGBA')
sheet = Image.open(f'{V}/people32.png').convert('RGBA'); viriato = sheet.crop((72 * 2, 0, 72 * 3, 56))
ZOOM = 1.65; VW, VH = int(1600 / ZOOM), int(900 / ZOOM)
fu = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', 15)
fs = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', 13)
GOLD, CREAM = (214, 178, 96), (236, 226, 204)
def view(name, cx, cy, hero, reveal=None, caption=None):
    x0, y0 = int(cx - VW / 2), int(cy - VH / 2)
    crop = full.crop((x0, y0, x0 + VW, y0 + VH)).copy()
    hx, hy = hero[0] - x0, hero[1] - y0
    sh = Image.new('RGBA', viriato.size, (0, 0, 0, 0)); sh.putalpha(viriato.getchannel('A').point(lambda v: int(v * 0.35)))
    crop.alpha_composite(sh.filter(ImageFilter.GaussianBlur(2)), (int(hx - 36 + 3), int(hy - 52 + 3))); crop.alpha_composite(viriato, (int(hx - 36), int(hy - 52)))
    im = crop.resize((1600, 900), Image.NEAREST)
    a = np.asarray(im.convert('RGB')).astype(float) / 255
    if reveal is not None:   # what has not been walked yet is held back: muted, a little cool, never black
        yy, xx = np.mgrid[0:900, 0:1600]
        seen = reveal(xx / ZOOM + x0, yy / ZOOM + y0)
        g = a.mean(axis=2, keepdims=True); fog = a * 0.55 + g * 0.3 + np.array([0.07, 0.08, 0.09]) * 0.5
        a = a * seen[..., None] + fog * (1 - seen[..., None])
    yy, xx = np.mgrid[0:900, 0:1600]
    a *= (1 - 0.22 * ss(np.hypot((xx - 800) / 800, (yy - 450) / 450), 0.7, 1.4))[..., None]
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert('RGBA')
    d = ImageDraw.Draw(im)
    if caption:   # one contextual line, in the place of a pop-up
        tw = d.textlength(caption, font=fu)
        im.alpha_composite(Image.new('RGBA', (int(tw + 28), 34), (14, 11, 8, 210)), (int(800 - tw / 2 - 14), 820))
        d.text((800 - tw / 2, 827), caption, font=fu, fill=CREAM)
    d.text((18, 14), 'Oxthraca', font=fu, fill=GOLD, stroke_width=2, stroke_fill=(14, 11, 8))
    im.convert('RGB').save(f'{S}/out/{name}.png')
# approach: the company has climbed the south road; the city above is not yet walked
gx, gy = 66 * T, 98 * T
view('o3_approach', 78 * T, 98 * T, (82 * T, 111.5 * T),
     reveal=lambda X, Y: np.clip(1 - ss(Y, 96 * T, 86 * T) * 0.85 * ss(np.hypot(X - 82 * T, Y - 111 * T), 10 * T, 22 * T), 0, 1),
     caption='The south gate. The wall above it runs further than the eye can follow.')
cx, cy = L['council']
view('o3_street', cx * T - 40, cy * T - 60, (cx * T - 60, cy * T + 30), caption=None)
