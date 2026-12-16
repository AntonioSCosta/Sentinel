"""O3 'The Broken Saddle': authored anchors + packed compounds for Oxthraca, in tiles (16 px, ~2.8 m per tile)."""
import json, math, numpy as np
W, H = 192, 120
rng = np.random.default_rng(55)
def ring(cx, cy, rx, ry, a0=0, a1=360, gaps=(), seed=0, n=None):
    r = np.random.default_rng(seed); p1, p2 = r.uniform(0, 6.28, 2)
    n = n or int(abs(a1 - a0) / 2.5); pts = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n); k = 1 + 0.06 * math.sin(3 * a + p1) + 0.035 * math.sin(5 * a + p2)
        pts.append([round(cx + rx * k * math.cos(a), 2), round(cy + ry * k * math.sin(a), 2), round(math.degrees(a) % 360, 1)])
    return dict(points=pts, gaps=[list(g) for g in gaps])
WC = (62, 54); EC = (148, 57)
walls = {
 'west_inner':  dict(**ring(62, 52, 25, 19, gaps=[(86, 96), (176, 186), (312, 320)], seed=1), height='high', district='acropolis'),
 'west_middle': dict(**ring(62, 55, 35, 28, 25, 300, gaps=[(86, 93), (174, 181)], seed=2), height='mid', district='lower town'),
 'west_outer':  dict(**ring(61, 57, 45, 37, 35, 225, gaps=[(78, 84)], seed=3), height='low', district='terraces', breaches=[[118, 124], [196, 200]]),
 'east_inner':  dict(**ring(148, 56, 18, 14, gaps=[(354, 366), (170, 186)], seed=4), height='high', district='east height'),
 'east_outer':  dict(**ring(148, 58, 25, 20, 15, 165, gaps=[(84, 92)], seed=5), height='low', district='east terraces', breaches=[[40, 46]]),
}
def wig(pts, amp, seed):
    r = np.random.default_rng(seed); out = []
    for i, (x, y) in enumerate(pts):
        if 0 < i < len(pts) - 1: x += r.normal(0, amp); y += r.normal(0, amp)
        out.append([round(x, 2), round(y, 2)])
    return out
streets = {   # main ways (wider) and lanes (narrow); deliberately not a grid
 'main_south_north': wig([[62, 90], [62, 84], [61, 77], [63, 70], [61, 63], [64, 56], [62, 48], [60, 41], [62, 35]], 0.6, 11),
 'main_west_east':   wig([[27, 55], [33, 54], [38, 53], [45, 52], [52, 53], [58, 52], [66, 51], [74, 49], [81, 46], [86, 43]], 0.6, 12),
 'acropolis_ring':   [p[:2] for p in ring(62, 52, 21, 15.5, seed=13)['points']],
 'lane_nw': wig([[52, 53], [50, 47], [53, 41], [58, 37]], 0.4, 14), 'lane_sw': wig([[61, 63], [54, 63], [48, 60], [43, 56]], 0.4, 15),
 'lane_se': wig([[63, 63], [70, 64], [76, 60], [80, 55]], 0.4, 16), 'lane_ne': wig([[66, 51], [70, 45], [68, 39], [63, 36]], 0.4, 17),
 'lower_west': wig([[17, 57], [22, 56], [27, 55]], 0.3, 18), 'lower_south_lane': wig([[62, 84], [52, 79], [43, 74], [36, 67]], 0.5, 19),
 'east_main': wig([[131, 60], [137, 58], [143, 57], [150, 56], [157, 55], [164, 55]], 0.5, 20),
 'east_lane': wig([[143, 57], [141, 51], [145, 46], [150, 45]], 0.4, 21),
 'saddle_causeway': [[93, 84], [100, 85], [106, 85], [113, 84], [120, 80], [126, 70], [131, 60]],
 'ravine_floor': [[103, 82], [104, 62], [108, 42], [106, 22], [106, 2]],
}
MAIN = {'main_south_north', 'main_west_east', 'east_main', 'saddle_causeway'}
road = [[98, 119], [92, 115], [81, 112], [90, 107], [77, 103], [66, 98], [62, 90]]
tracks = {'west-track': [[17, 57], [8, 58], [0, 59]], 'east-track': [[165, 55], [176, 57], [191, 61]]}
# --- masks to place houses
yy, xx = np.mgrid[0:H, 0:W] + 0.5
def ell_in(c, rx, ry): return ((xx - c[0]) / rx) ** 2 + ((yy - c[1]) / ry) ** 2
def dist_poly(poly):
    d = np.full((H, W), 1e9)
    for (x0, y0), (x1, y1) in zip(poly[:-1], poly[1:]):
        vx, vy = x1 - x0, y1 - y0; t = np.clip(((xx - x0) * vx + (yy - y0) * vy) / (vx * vx + vy * vy + 1e-9), 0, 1)
        d = np.minimum(d, np.hypot(xx - x0 - t * vx, yy - y0 - t * vy))
    return d
street_d = np.full((H, W), 1e9)
for k, p in streets.items():
    if k != 'ravine_floor': street_d = np.minimum(street_d, dist_poly(p) - (0.6 if k in MAIN else 0.2))
acro = ell_in((62, 52), 23.5, 17.5) < 1
lower = (ell_in((62, 55), 33, 26) < 1) & (ell_in((62, 52), 27, 21) > 1) & (xx < 92)
east = ell_in((148, 56), 16.5, 12.5) < 1
council = (67, 58); plaza = np.hypot(xx - council[0], yy - council[1]) < 6.5
keep_out = plaza | (street_d < 2.0)
def poisson(mask, spacing, n_max, seed):
    r = np.random.default_rng(seed); ys, xs = np.nonzero(mask); order = r.permutation(len(ys)); pts = []
    for i in order:
        x, y = xs[i] + r.random(), ys[i] + r.random()
        if all((x - a) ** 2 + (y - b) ** 2 > spacing ** 2 for a, b in pts): pts.append((x, y))
        if len(pts) >= n_max: break
    return pts
houses = {'acropolis': poisson(acro & ~keep_out, 3.5, 33, 1), 'lower town': poisson(lower & ~keep_out, 3.7, 12, 2),
          'east height': poisson(east & ~keep_out, 3.6, 12, 3)}
C = []
def kinds_for(district, x, y):
    cond = {'acropolis': [0.30, 0.45, 0.25], 'lower town': [0.15, 0.55, 0.30], 'east height': [0.05, 0.45, 0.50]}[district]
    return rng.choice(['house', 'footing', 'rafters'], p=cond)
for dist, pts in houses.items():
    # family compounds: group neighbours (greedy, 2-4 houses each)
    left = list(pts); gi = 0
    while left:
        a = left.pop(0); grp = [a]
        left.sort(key=lambda p: (p[0] - a[0]) ** 2 + (p[1] - a[1]) ** 2)
        while left and len(grp) < rng.integers(2, 5) and (left[0][0] - a[0]) ** 2 + (left[0][1] - a[1]) ** 2 < 6.5 ** 2: grp.append(left.pop(0))
        for x, y in grp:
            C.append(dict(district=dist, x=round(x, 1), y=round(y, 1), kind=str(kinds_for(dist, x, y)), compound=f'{dist}:{gi}'))
        gi += 1
# chief's house: the structure nearest the summit becomes a standing house
ch = min((c for c in C if c['district'] == 'acropolis'), key=lambda c: (c['x'] - 62) ** 2 + (c['y'] - 46) ** 2); ch['kind'] = 'house'; ch['role'] = 'chief'
C.append(dict(district='acropolis', x=council[0], y=council[1], kind='council', compound='council'))
C += [dict(district='lower town', x=38, y=74, kind='store', compound='granaries'), dict(district='lower town', x=42.5, y=77, kind='store', compound='granaries'),
      dict(district='lower town', x=22, y=61, kind='forge', compound='workshops'), dict(district='east height', x=165, y=51, kind='tower', compound='lookout'),
      dict(district='ravine', x=101.5, y=73, kind='bath', compound='bath house')]
for x, y in ((112, 101), (115, 104), (84, 107)):
    C.append(dict(district='extramural', x=x, y=y, kind='footing', compound='extramural'))
ch_xy = [ch['x'], ch['y']]
DISC = {
 'oxthraca-ruins.discovery.cold-hearth': [council[0], council[1]], 'oxthraca-ruins.discovery.chief-house': ch_xy,
 'oxthraca-ruins.discovery.old-granary': [40, 75.5], 'oxthraca-ruins.discovery.forge': [22, 62],
 'oxthraca-ruins.discovery.lookout': [165, 51], 'oxthraca-ruins.discovery.gate-stone': [66, 98],
 'oxthraca-ruins.discovery.hidden-cleft': [106, 5], 'oxthraca-ruins.discovery.cairn': [144, 44],
 'oxthraca-ruins.discovery.overgrown-orchard': [148, 79], 'oxthraca-ruins.discovery.abandoned-cart': [88, 108]}
EXITS = {'west-track': [0, 59], 'east-track': [191, 61], 'hidden-cleft': [106, 0]}
GATES = [[66, 98, 'S'], [62, 90, 'S'], [61, 76, 'S'], [37, 52, 'W'], [27, 55, 'W'], [86, 43, 'E'], [131, 60, 'W'], [165, 55, 'E']]
out = dict(format='sentinel.o3.layout/concept-2', tiles=[W, H], tile_px=16, metres_per_tile=2.8, walls=walls, ravine=dict(center=[[round(106 + 5 * math.sin(y / 13), 2), y] for y in range(0, 121, 4)]),
           streets=streets, main_streets=sorted(MAIN), road=road, tracks=tracks, structures=C, discoveries=DISC, exits=EXITS, gates=GATES, spawn=[98, 118],
           orchard=[148, 79], shrine=[144, 44], council=list(council))
json.dump(out, open('/tmp/claude-0/s/268416436751/scratchpad/p1/out/o3_layout.json', 'w'), indent=1)
from collections import Counter
print(len(C), 'structures', Counter(c['district'] for c in C), Counter(c['kind'] for c in C))
