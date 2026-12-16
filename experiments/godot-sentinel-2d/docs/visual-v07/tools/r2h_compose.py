"""Regional composition: fields around settlements, roads/tracks, crossings, site icons; clean and annotated versions."""
import numpy as np, json, sys, math
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import *
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = __import__('os').environ.get('R2H_WORK', 'work'); G = __import__('os').environ.get('R2H_PROJECT', '..') + '/assets/region'
L = json.load(open(f'{S}/out/r2h_layout.json'))
RES = 0.125; H, W = 2048, 2240
ICON = {'castro': 'castro', 'village': 'farm', 'refuge': 'high_refuge', 'cave': 'grotto', 'sacred': 'sanctuary',
        'abandoned': 'abandoned', 'fort': 'marching_camp', 'camp': 'marching_camp', 'depot': 'camp'}
def icon_for(s):
    if s['id'] == 'oxthraca': return 'oxthraca'
    if s['id'] == 'anta': return 'dolmen'
    if s['id'] == 'castra_vetera': return 'burned'
    if s['id'] == 'cromeleque' or s['id'] == 'cabeco': return 'sacred_grove'
    if s['kind'] == 'castro' and s['category'] == 'attested': return 'hillfort'
    return ICON[s['kind']]
def settle_mask():
    m = np.zeros((H, W))
    for s in L['sites']:
        if s['kind'] in ('village', 'castro') or s['side'] == 'rom' and s['kind'] != 'ruin':
            x, y = int(s['cell_km'][0] / RES), int(s['cell_km'][1] / RES)
            r = {'village': 30, 'castro': 24}.get(s['kind'], 12)
            m[max(0, y - r):y + r, max(0, x - r):x + r] = 1
    return np.clip(blur(m, 9) * 1.6, 0, 1)
if sys.argv[1] == 'mask':
    np.save(f'{S}/out/settle.npy', settle_mask().astype(np.float32)); sys.exit()
img = np.load(f'{S}/out/region_img.npy')
SS = 2
base = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((W * SS, H * SS), Image.BICUBIC).convert('RGBA')
over = Image.new('RGBA', base.size, (0, 0, 0, 0)); d = ImageDraw.Draw(over)
k = 0.5 / RES * SS   # px per 0.5 km cell
def poly(cells):
    pts = [((x + 0.5) * k, (y + 0.5) * k) for y, x in cells]
    pts = pts[::2] + [pts[-1]] if len(pts) > 4 else pts
    return chaikin(pts, 3)
for r in L['roads']:
    pts = poly(r['cells'])
    if r['kind'] == 'track':
        d.line(pts, fill=(92, 74, 50, 110), width=int(3.4 * SS), joint='curve')
        d.line(pts, fill=(204, 178, 128, 200), width=int(1.6 * SS), joint='curve')
for r in L['roads']:
    pts = poly(r['cells'])
    if r['kind'] == 'roman_road':
        d.line(pts, fill=(60, 46, 34, 210), width=int(5.0 * SS), joint='curve')
        d.line(pts, fill=(222, 202, 156, 245), width=int(2.8 * SS), joint='curve')
base = Image.alpha_composite(base, over)
def paste_icon(im, name, x, y, scale):
    ic = Image.open(f'{G}/{name}.png').convert('RGBA')
    ic = ic.resize((max(1, int(ic.width * scale)), max(1, int(ic.height * scale))), Image.NEAREST)
    sh = Image.new('RGBA', ic.size, (0, 0, 0, 0)); sh.putalpha(ic.getchannel('A').point(lambda a: int(a * 0.35)))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(2)), (int(x - ic.width / 2 + 3), int(y - ic.height * 0.7 + 3)))
    im.alpha_composite(ic, (int(x - ic.width / 2), int(y - ic.height * 0.7)))
# crossings
for c in L['crossings']:
    if c['id'] == 'shallows_hidden': continue
    x, y = c['cell_km'][0] / RES * SS, c['cell_km'][1] / RES * SS
    if c['kind'] == 'bridge':
        ic = Image.open(__import__('os').environ.get('R2H_PROJECT', '..') + '/assets/vau/bridge.png').convert('RGBA')
        ic = ic.resize((int(ic.width * 0.42 * SS / 2 * 2), int(ic.height * 0.42 * SS / 2 * 2)), Image.NEAREST); base.alpha_composite(ic, (int(x - ic.width / 2), int(y - ic.height / 2)))
    else:
        dd = ImageDraw.Draw(base)
        for i in range(-2, 3):
            dd.ellipse([x + i * 5 * SS / 2 - 3, y + (i % 2) * 3 - 3, x + i * 5 * SS / 2 + 3, y + (i % 2) * 3 + 3], fill=(186, 176, 150, 255), outline=(60, 56, 48, 255))
clean = base.copy()
for s in sorted(L['sites'], key=lambda s: s['cell_km'][1]):
    paste_icon(clean, icon_for(s), s['cell_km'][0] / RES * SS, s['cell_km'][1] / RES * SS, 0.42 * SS)
def finish(im, name):
    im = im.resize((W, H), Image.LANCZOS).convert('RGB')
    a = np.asarray(im).astype(float) / 255
    yy, xx = np.mgrid[0:H, 0:W]; v = 1 - 0.18 * ss(np.hypot((xx - W / 2) / (W / 2), (yy - H / 2) / (H / 2)), 0.65, 1.45)
    a = a * v[..., None]
    a = np.clip((a - 0.5) * 1.04 + 0.5 + np.array([0.012, 0.004, -0.01]), 0, 1)   # mild warm grade
    Image.fromarray((a * 255).astype(np.uint8)).save(f'{S}/out/{name}.png')
finish(clean, 'r2h_region_clean')
# annotated: names for settlements only, rivers and Roman zone emphasised
ann = clean.copy(); d = ImageDraw.Draw(ann)
f = ImageFont.truetype('/usr/share/fonts/truetype/crosextra/Caladea-Regular.ttf', int(15 * SS))
fi = ImageFont.truetype('/usr/share/fonts/truetype/crosextra/Caladea-Italic.ttf', int(14 * SS)) if __import__('os').path.exists('/usr/share/fonts/truetype/crosextra/Caladea-Italic.ttf') else f
for s in L['sites']:
    x, y = s['cell_km'][0] / RES * SS, s['cell_km'][1] / RES * SS
    col = (248, 232, 190) if s['side'] == 'lus' else (236, 196, 170)
    txt = s['name'] + (' *' if s['proposed'] else '')
    tw = d.textlength(txt, font=f)
    d.text((x - tw / 2, y + 10 * SS), txt, font=f, fill=col, stroke_width=int(2.2 * SS), stroke_fill=(30, 24, 18))
for c in L['crossings']:
    x, y = c['cell_km'][0] / RES * SS, c['cell_km'][1] / RES * SS
    lab = {'bridge': 'Roman bridge', 'ferry': 'ferry', 'ford': 'ford', 'shallows': 'hidden shallows'}[c['kind']]
    d.ellipse([x - 9 * SS, y - 9 * SS, x + 9 * SS, y + 9 * SS], outline=(240, 210, 120), width=int(2 * SS))
    d.text((x + 12 * SS, y - 8 * SS), lab, font=fi, fill=(240, 214, 140), stroke_width=int(2 * SS), stroke_fill=(30, 24, 18))
finish(ann, 'r2h_region_annotated')
