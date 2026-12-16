"""Close-up landscape concept: real z12 relief for a km window of the R2-H map, painted with the same rules."""
import numpy as np, sys, json, math, subprocess, os
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_paint import *
from PIL import Image, ImageDraw, ImageFilter
S = __import__('os').environ.get('R2H_WORK', 'work'); G = __import__('os').environ.get('R2H_PROJECT', '..') + '/assets'
name, x0, y0, wk, hk, res, seed = sys.argv[1], *map(float, sys.argv[2:7]), int(sys.argv[7])
tree_r = float(sys.argv[8]) if len(sys.argv) > 8 else 2.2
CLON, CLAT = -6.85, 40.44; kx = 111.32 * math.cos(math.radians(CLAT)); ky = 110.57
lon = lambda x: CLON + (x - 140) / kx; lat = lambda y: CLAT - (y - 128) / ky
z = 12; m = 0.05
cache = f'{S}/dem/z12_{name}.npy'
if not os.path.exists(cache):
    subprocess.run(['python3', '-I', f'{S}/scripts/fetch.py', '12', str(lon(x0) - m), str(lat(y0 + hk) - m), str(lon(x0 + wk) + m), str(lat(y0) + m), cache, f'{S}/dem/tiles12'], check=True)
H = np.load(cache)
LON0, LAT1 = lon(x0) - m, lat(y0) + m
def tx(lo): return (lo + 180) / 360 * 2 ** z * 256
def ty(la):
    r = np.radians(la); return (1 - np.log(np.tan(r) + 1 / np.cos(r)) / np.pi) / 2 * 2 ** z * 256
ox, oy = tx(LON0), ty(LAT1)
nx, ny = int(wk * 1000 / res), int(hk * 1000 / res)
xs = x0 + (np.arange(nx) + 0.5) * res / 1000; ys = y0 + (np.arange(ny) + 0.5) * res / 1000
LON, LAT = np.meshgrid(lon(xs), lat(ys))
px = tx(LON) - ox; py = ty(LAT) - oy
xi = np.clip(np.floor(px).astype(int), 0, H.shape[1] - 2); yi = np.clip(np.floor(py).astype(int), 0, H.shape[0] - 2); fx = px - xi; fy = py - yi
E = (H[yi, xi] * (1 - fx) * (1 - fy) + H[yi, xi + 1] * fx * (1 - fy) + H[yi + 1, xi] * (1 - fx) * fy + H[yi + 1, xi + 1] * fx * fy)
E = np.maximum(blur(E, 1), 0); E = E + 0.8 * (E - blur(E, 4))
# drainage at 2x coarser, with inflow from the regional network at the window edges
dc = 2; Ec = E[:ny // dc * dc, :nx // dc * dc].reshape(ny // dc, dc, nx // dc, dc).mean(axis=(1, 3)); hc, wc = Ec.shape
AR = np.load(f'{S}/dem/acc_0.25.npy')
def reg_acc(xk, yk):
    i, j = int(yk / 0.25), int(xk / 0.25); return float(AR[max(0, i - 3):i + 4, max(0, j - 3):j + 4].max()) if 0 <= i < AR.shape[0] and 0 <= j < AR.shape[1] else 0
cell_km = res * dc / 1000
A, R = drainage(Ec, cell_km, (), seed=seed, outlets='nsew')
A = np.minimum(A, 150.0)   # local streams only; big rivers come from the regional network below
settle = np.zeros((ny, nx))
L = json.load(open(f'{S}/out/r2h_layout.json'))
for s_ in L['sites']:
    if s_['kind'] in ('village', 'castro') or (s_['side'] == 'rom' and s_['kind'] != 'ruin'):
        sx, sy = (s_['cell_km'][0] - x0) * 1000 / res, (s_['cell_km'][1] - y0) * 1000 / res
        r = (2600 if s_['kind'] == 'village' else 2000) / res
        yy, xx = np.ogrid[0:ny, 0:nx]; settle = np.maximum(settle, np.clip(1 - np.hypot(yy - sy, xx - sx) / r, 0, 1))
yy, xx = np.mgrid[0:ny, 0:nx]
south = np.clip(ss((y0 + yy * res / 1000) / 256, 0.35, 1.0) * 0.8 + ss((x0 + xx * res / 1000) / 280, 0.5, 1.0) * 0.35, 0, 1)
wet = 1 - ss((x0 + xx * res / 1000) / 280, 0.05, 0.75)
img, info = paint(E, res, A, R, cell_km, dc, seed=seed, exag=float(os.environ.get('EXAG', '2.3')), tree_r=tree_r, tree_step=max(3, int(tree_r * 2)), lat_south=south, west_wet=wet,
                  settle=ss(settle, 0, 0.7), river_min=40)
img, lines = draw_rivers(img, A, R, dc, 40, lambda a: (0.7 + 0.12 * math.sqrt(a)) * (25 / res), ss_=2, smooth=3)
# regional rivers above 150 km2, each point snapped to the lowest local ground within 700 m, then smoothed
RR = np.load(f'{S}/dem/recv_0.25.npy')
big = []
for p_ in river_paths(AR, RR, 150):
    pts = [((x + 0.5) * 0.25, (y + 0.5) * 0.25, a) for y, x, a in p_ if a >= 150]
    loc = [((xk - x0) * 1000 / res, (yk - y0) * 1000 / res, a) for xk, yk, a in pts]
    if not any(-50 < px_ < nx + 50 and -50 < py_ < ny + 50 for px_, py_, a in loc): continue
    sn = []
    rr = int(700 / res)
    for px_, py_, a in loc:
        ix, iy = int(px_), int(py_)
        if 0 <= ix < nx and 0 <= iy < ny:
            ya, yb, xa, xb = max(0, iy - rr), min(ny, iy + rr + 1), max(0, ix - rr), min(nx, ix + rr + 1)
            sub = E[ya:yb, xa:xb]; j = np.unravel_index(sub.argmin(), sub.shape); sn.append((xa + j[1], ya + j[0], a))
        else: sn.append((px_, py_, a))
    # densify and smooth
    xs_ = np.array([q[0] for q in sn], float); ys_ = np.array([q[1] for q in sn], float); as_ = np.array([q[2] for q in sn])
    for _ in range(3):
        xs_[1:-1] = (xs_[:-2] + 2 * xs_[1:-1] + xs_[2:]) / 4; ys_[1:-1] = (ys_[:-2] + 2 * ys_[1:-1] + ys_[2:]) / 4
    big.append((list(zip(xs_, ys_)), as_))
from PIL import ImageDraw as _D
bi = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((nx * 2, ny * 2), Image.BICUBIC); bd = _D.Draw(bi)
wf = lambda a: (1.6 + 0.055 * math.sqrt(a)) * (25 / res)
for pass_, col, k_ in ((0, C['bank'], 1.0), (1, C['water'], 0.0), (2, C['water_hi'], -1)):
    c_ = tuple(int(v * 255) for v in col)
    for pts, as_ in big:
        pts2 = [(x_ * 2, y_ * 2) for x_, y_ in pts]
        pts2 = chaikin(pts2, 3); aa = np.interp(np.linspace(0, len(as_) - 1, len(pts2)), np.arange(len(as_)), as_)
        for i in range(len(pts2) - 1):
            wv = wf(aa[i]) * 2; ww = wv + k_ * 4 if pass_ < 2 else wv * 0.35
            if pass_ == 2 and wv < 8: continue
            ww = max(1, int(round(ww))); bd.line([pts2[i], pts2[i + 1]], fill=c_, width=ww)
            if ww > 3: bd.ellipse([pts2[i][0] - ww / 2, pts2[i][1] - ww / 2, pts2[i][0] + ww / 2, pts2[i][1] + ww / 2], fill=c_)
img = np.asarray(bi.resize((nx, ny), Image.LANCZOS)).astype(float) / 255
SS = 2
base = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((nx * SS, ny * SS), Image.BICUBIC).convert('RGBA')
over = Image.new('RGBA', base.size, (0, 0, 0, 0)); d = ImageDraw.Draw(over)
kpx = 1000 / res * SS
for r_ in L['roads']:
    pts = [(((x + 0.5) * 0.5 - x0) * kpx, ((y + 0.5) * 0.5 - y0) * kpx) for y, x in r_['cells']]
    if all(not (-200 < p[0] < nx * SS + 200 and -200 < p[1] < ny * SS + 200) for p in pts): continue
    pts = chaikin(pts[::2] + [pts[-1]], 3)
    # wobble so tracks bend with the ground rather than follow a ruler
    P_ = np.array(pts); t_ = np.cumsum(np.r_[0, np.hypot(*np.diff(P_, axis=0).T)])
    if len(P_) > 3:
        tang = np.gradient(P_, axis=0); nrm = np.stack([-tang[:, 1], tang[:, 0]], 1); nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-9
        off = (np.sin(t_ / (180 * SS) + len(pts)) * 0.6 + np.sin(t_ / (63 * SS) + 1.7) * 0.4) * 7 * SS
        P_ = P_ + nrm * off[:, None]; pts = [tuple(q) for q in P_]
    if r_['kind'] == 'roman_road':
        d.line(pts, fill=(64, 50, 36, 190), width=int(9 * SS), joint='curve'); d.line(pts, fill=(206, 186, 144, 245), width=int(5 * SS), joint='curve')
    else:
        d.line(pts, fill=(90, 72, 50, 120), width=int(5 * SS), joint='curve'); d.line(pts, fill=(176, 150, 106, 210), width=int(2.4 * SS), joint='curve')
base = Image.alpha_composite(base, over)
ICON = {'castro': 'castro', 'village': 'farm', 'refuge': 'high_refuge', 'cave': 'grotto', 'sacred': 'sanctuary', 'abandoned': 'abandoned',
        'fort': 'marching_camp', 'camp': 'marching_camp', 'depot': 'camp'}
for s_ in sorted(L['sites'], key=lambda s: s['cell_km'][1]):
    sx, sy = (s_['cell_km'][0] - x0) * kpx, (s_['cell_km'][1] - y0) * kpx
    if not (0 < sx < nx * SS and 0 < sy < ny * SS): continue
    n = {'oxthraca': 'oxthraca', 'anta': 'dolmen', 'castra_vetera': 'burned'}.get(s_['id']) or ('hillfort' if s_['kind'] == 'castro' and s_['category'] == 'attested' else ICON[s_['kind']])
    ic = Image.open(f'{G}/region/{n}.png').convert('RGBA'); sc = 0.9 * SS
    ic = ic.resize((int(ic.width * sc), int(ic.height * sc)), Image.NEAREST)
    sh = Image.new('RGBA', ic.size, (0, 0, 0, 0)); sh.putalpha(ic.getchannel('A').point(lambda a: int(a * 0.4)))
    base.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)), (int(sx - ic.width / 2 + 6), int(sy - ic.height * 0.7 + 6)))
    base.alpha_composite(ic, (int(sx - ic.width / 2), int(sy - ic.height * 0.7)))
for c in L['crossings']:
    sx, sy = (c['cell_km'][0] - x0) * kpx, (c['cell_km'][1] - y0) * kpx
    if c['kind'] == 'bridge' and 0 < sx < nx * SS and 0 < sy < ny * SS:
        ic = Image.open(f'{G}/vau/bridge.png').convert('RGBA'); ic = ic.resize((int(ic.width * 0.8 * SS), int(ic.height * 0.8 * SS)), Image.NEAREST)
        base.alpha_composite(ic, (int(sx - ic.width / 2), int(sy - ic.height / 2)))
im = base.resize((nx, ny), Image.LANCZOS).convert('RGB')
a = np.asarray(im).astype(float) / 255
v = 1 - 0.16 * ss(np.hypot((xx - nx / 2) / (nx / 2), (yy - ny / 2) / (ny / 2)), 0.6, 1.45)
a = np.clip((a * v[..., None] - 0.5) * 1.05 + 0.5 + np.array([0.012, 0.004, -0.01]), 0, 1)
Image.fromarray((a * 255).astype(np.uint8)).save(f'{S}/out/closeup_{name}.png')
print(name, E.min(), E.max())
