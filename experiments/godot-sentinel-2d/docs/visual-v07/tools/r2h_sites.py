"""Author R2-H sites (km), snap each to terrain that suits its kind, and route roads, tracks and crossings."""
import numpy as np, json, heapq, math, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import *
S = __import__('os').environ.get('R2H_WORK', 'work')
E = np.load(f'{S}/dem/elev_0.5.npy'); h, w = E.shape; CK = 0.5
A25 = np.load(f'{S}/dem/acc_0.25.npy')
A = A25[:h * 2, :w * 2].reshape(h, 2, w, 2).max(axis=(1, 3))
gy, gx = np.gradient(E, 500.0); slope = np.degrees(np.arctan(np.hypot(gx, gy)))
prom = E - blur(E, 3)
# id, kind, side (lus/rom), x_km, y_km, category, display name
SITES = [
 ('penedo','castro','lus',40,45,'fictional','Penedo'), ('vau','village','lus',95,54,'fictional','Vau'),
 ('lapa','refuge','lus',60,20,'fictional','Lapa dos Mouros'), ('cova_loba','cave','lus',140,30,'fictional','Cova da Loba'),
 ('cabeco','sacred','lus',115,32,'fictional','Cabeço das Ofertas'), ('fraguas','village','lus',172,78,'fictional','Fráguas'),
 ('lancia','castro','lus',150,98,'disputed','Lancia'), ('covao','village','lus',122,92,'fictional','Covão'),
 ('berroes','sacred','lus',205,52,'fictional','Berrões'), ('queimada','abandoned','lus',228,98,'fictional','Queimada'),
 ('fonte_moura','sacred','lus',258,36,'legendary','Fonte da Moura'), ('lameiro','village','lus',186,112,'fictional','Lameiro'),
 ('ribeira','village','lus',40,122,'fictional','Ribeira'), ('souto','village','lus',62,100,'fictional','Souto'),
 ('mata_escura','refuge','lus',22,152,'fictional','Mata Escura'), ('penhas','refuge','lus',80,136,'fictional','Penhas Negras'),
 ('erisana','castro','lus',108,128,'disputed','Erisana'), ('castro_velho','castro','lus',52,176,'fictional','Castro Velho'),
 ('vale_ermo','abandoned','lus',95,108,'fictional','Vale Ermo'), ('penha_alta','refuge','lus',168,143,'fictional','Penha Alta'),
 ('oxthraca','ruin','lus',146,150,'disputed','Oxthraca'), ('anta','ruin','lus',128,158,'fictional','Anta da Moura'),
 ('cromeleque','sacred','lus',200,122,'fictional','Cromeleque'), ('monsanto','refuge','lus',118,172,'legendary','Monsanto'),
 ('igaedis','castro','lus',116,179,'attested','Igaedis'), ('fonte','village','lus',86,160,'fictional','Fonte'),
 ('seixo','village','lus',232,124,'fictional','Seixo'), ('castro_queimado','abandoned','lus',258,112,'fictional','Castro Queimado'),
 ('barca','village','lus',88,221,'fictional','Barca'), ('azinhal','village','lus',122,232,'fictional','Azinhal'),
 ('montado','village','lus',200,218,'fictional','Montado'), ('mons_veneris','refuge','lus',98,247,'disputed','Mons Veneris'),
 ('conistorgis','castro','lus',250,246,'disputed','Conistorgis'), ('lapa_sul','refuge','lus',45,240,'fictional','Lapa do Sul'),
 ('fort_aquae','fort','rom',150,204,'fictional','Castellum Aquae'), ('castra_hiberna','fort','rom',176,236,'fictional','Castra Hiberna'),
 ('castra_ripae','fort','rom',232,186,'fictional','Castra Ripae'), ('castra_vetera','ruin','rom',62,206,'fictional','Castra Vetera'),
 ('fort_alta','fort','rom',186,168,'fictional','Castra Alta'), ('depot','depot','rom',156,254,'fictional','Via Romana'),
 # proposed additions for the larger territory
 ('helmantica','castro','lus',242,70,'attested','Helmantica'), ('caurium','castro','lus',167,179,'attested','Caurium'),
 ('aravi','castro','lus',108,76,'attested','Aravi'), ('talori','castro','lus',62,74,'attested','Talori'),
 ('colarni','castro','lus',30,96,'attested','Colarni'), ('interannia','castro','lus',70,198,'attested','Interannia'),
 ('meidubriga','castro','lus',214,146,'attested','Meidubriga'), ('castra_aestiva','camp','rom',212,170,'fictional','Castra Aestiva'),
]
NEW = {'helmantica','caurium','aravi','talori','colarni','interannia','meidubriga','castra_aestiva'}
REAL = {'helmantica','caurium','igaedis','monsanto'}   # placed at their real positions, not snapped far
def score(kind, y, x):
    e, s, p, a = E[y, x], slope[y, x], prom[y, x], A[y, x]
    if a > 300: return -1e9
    if kind == 'castro':   return p * 1.5 - abs(e - 750) * 0.05 - max(0, s - 18) * 5
    if kind == 'village':  return -s * 4 - abs(prom[y, x]) * 0.5 + (20 if 30 < a < 300 else 0) - max(0, e - 950) * 0.05
    if kind in ('refuge', 'cave'): return p + e * 0.05
    if kind == 'sacred':   return p * 2
    if kind in ('fort', 'camp', 'depot'): return -s * 6 - abs(p) * 0.3
    return -s * 2
placed = []
for sid, kind, side, xk, yk, cat, name in SITES:
    cx, cy = int(xk / CK), int(yk / CK); r = 2 if sid in REAL else 10
    best, bxy = -1e18, (cy, cx)
    for y in range(max(1, cy - r), min(h - 1, cy + r + 1)):
        for x in range(max(1, cx - r), min(w - 1, cx + r + 1)):
            sc = score(kind, y, x) - math.hypot(y - cy, x - cx) * 0.8
            if sc > best: best, bxy = sc, (y, x)
    placed.append(dict(id=sid, kind=kind, side=side, cell_km=[round(bxy[1] * CK + 0.25, 2), round(bxy[0] * CK + 0.25, 2)],
                       elev=round(float(E[bxy]), 0), category=cat, name=name, proposed=sid in NEW))
P = {s['id']: s for s in placed}
# --- routing
BIG0 = A >= 12000
BIG = BIG0.copy()
for dy, dx in N8: BIG |= np.roll(np.roll(BIG0, dy, 0), dx, 1)   # no diagonal leaks through a D8 river line
MID = (A >= 500) & ~BIG
CROSS = {  # deliberate crossings of the two major rivers: kind and approximate km
 'bridge_aquae': ('bridge', 150, 201), 'ferry_barca': ('ferry', 88, 217), 'ford_ripae': ('ford', 232, 182),
 'ford_vau': ('ford', 95, 51), 'ford_upper': ('ford', 30, 54), 'shallows_hidden': ('shallows', 118, 205)}
cross_cells = {}
for cid, (ck, xk, yk) in CROSS.items():
    cy, cx = int(yk / CK), int(xk / CK)
    cand = [(A[y, x], y, x) for y in range(cy - 8, cy + 9) for x in range(cx - 8, cx + 9) if 0 <= y < h and 0 <= x < w and BIG0[y, x]]
    cand.sort(key=lambda t: (t[1] - cy) ** 2 + (t[2] - cx) ** 2)
    if cand: cross_cells[cid] = (ck, cand[0][1], cand[0][2])
def cost_grid(roman):
    c = (1 + (slope / 7.0) ** 2 + np.where(E > 1300, (E - 1300) / 150, 0)) * (0.6 + 0.9 * noise(E.shape, 6, 77, 3))
    if roman: c = c + np.where(slope > 6, 3, 0) + np.where(E > 900, 4, 0)    # Romans keep to open, low ground
    c = c + MID * 6
    c = np.where(BIG, 1e6, c)
    for cid, (ck, y, x) in cross_cells.items():
        if roman == (ck == 'bridge') or (roman and ck == 'ford' and cid == 'ford_ripae') or (not roman and ck in ('ferry', 'ford', 'shallows')):
            c[max(0, y - 2):y + 3, max(0, x - 2):x + 3] = 3
    return c
def dijkstra(c, src, targets=None):
    d = np.full((h, w), np.inf); par = -np.ones((h, w), np.int64); d[src] = 0; pq = [(0.0, src[0], src[1])]
    tg = set(targets or [])
    while pq:
        dd, y, x = heapq.heappop(pq)
        if dd > d[y, x]: continue
        if (y, x) in tg:
            tg.discard((y, x))
            if not tg and targets: break
        for dy, dx in N8:
            yy, xx = y + dy, x + dx
            if 0 <= yy < h and 0 <= xx < w:
                nd = dd + c[yy, xx] * math.hypot(dy, dx)
                if nd < d[yy, xx]: d[yy, xx] = nd; par[yy, xx] = y * w + x; heapq.heappush(pq, (nd, yy, xx))
    return d, par
def path(par, src, dst):
    p = []; i = dst[0] * w + dst[1]; s = src[0] * w + src[1]
    while i >= 0 and i != s: p.append((i // w, i % w)); i = par[i // w, i % w]
    p.append(src); return p[::-1]
cell = lambda s: (int(P[s]['cell_km'][1] / CK), int(P[s]['cell_km'][0] / CK))
roads = []
cr = cost_grid(True)
for a, b in [('depot', 'castra_hiberna'), ('castra_hiberna', 'fort_aquae'), ('fort_aquae', 'fort_alta'), ('fort_aquae', 'castra_ripae'),
             ('fort_alta', 'castra_aestiva'), ('castra_hiberna', 'castra_vetera')]:
    d, par = dijkstra(cr, cell(a), [cell(b)]); roads.append(dict(kind='roman_road', a=a, b=b, cells=path(par, cell(a), cell(b))))
# Lusitanian tracks: minimum spanning tree over native places plus a few loops
cl = cost_grid(False)
lus = [s['id'] for s in placed if s['side'] == 'lus' and s['kind'] not in ('ruin',) or s['id'] in ('oxthraca', 'anta')]
D = {}; PAR = {}
for a in lus:
    d, par = dijkstra(cl, cell(a)); PAR[a] = par
    for b in lus:
        if b != a: D[(a, b)] = d[cell(b)]
edges = sorted((D[(a, b)], a, b) for i, a in enumerate(lus) for b in lus[i + 1:])
root = {s: s for s in lus}
def find(s):
    while root[s] != s: s = root[s]
    return s
mst = []
for c_, a, b in edges:
    if c_ >= 1e5: continue
    ra, rb = find(a), find(b)
    if ra != rb: root[ra] = rb; mst.append((a, b))
extra = [(a, b) for c_, a, b in edges if (a, b) not in mst and c_ < 260 and sum(1 for e_ in mst if a in e_) < 3][:10]
for a, b in mst + extra:
    roads.append(dict(kind='track', a=a, b=b, cells=path(PAR[a], cell(a), cell(b))))
# crossings actually used
used = []
for r in roads:
    cs = set(map(tuple, r['cells']))
    for cid, (ck, y, x) in cross_cells.items():
        if any((y + dy, x + dx) in cs for dy in (-2, -1, 0, 1, 2) for dx in (-2, -1, 0, 1, 2)): used.append(cid)
crossings = [dict(id=cid, kind=ck, cell_km=[x * CK + 0.25, y * CK + 0.25], used=cid in used) for cid, (ck, y, x) in cross_cells.items()]
json.dump(dict(sites=placed, crossings=crossings, roads=[dict(kind=r['kind'], a=r['a'], b=r['b'], cells=[[int(y), int(x)] for y, x in r['cells']]) for r in roads]),
          open(f'{S}/out/r2h_layout.json', 'w'))
print(len(placed), 'sites', len(roads), 'roads', 'crossings used', sorted(set(used)))
unreach = [a for a in lus if all(D[(a, b)] >= 1e5 for b in lus if b != a)]
print('unreachable', unreach)
