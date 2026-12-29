"""The Republican marching camp the company can attack on the campaign (R5B): ditch and bank, palisade, four gates, tents in
rows, the commander's court in the middle and the stores by the east gate. Grid, posts, pictures and ground come from the one
layout below, with the colours of build_roman_camp.py.   python tools/build_roman_fort.py
Writes data/scenarios/roman-fort.json and assets/locations/roman_camp/roman-fort-ground.jpg.
"""
from pathlib import Path
import json, math, random
import numpy as np
from PIL import Image, ImageDraw
ROOT = Path(__file__).resolve().parents[1]
W, H, T, P = 76, 48, 16, 176
X0, X1, Y0, Y1 = 21, 61, 7, 35
rng = random.Random(150)
px = lambda x, y: [x * T + 8, y * T + 8]
# gates: side, from tile, to tile (open ground between the posts)
GATES = [('s', 38, 44), ('w', 18, 23), ('e', 18, 23), ('n', 39, 43)]
MID = {s: ((a + b) / 2 * T + 8) for s, a, b in GATES}


def opening(x, y):
    for s, a, b in GATES:
        if s == 's' and a <= x <= b and y >= Y1 - 2 or s == 'n' and a <= x <= b and y <= Y0 + 2 \
                or s == 'w' and a <= y <= b and x <= X0 + 2 or s == 'e' and a <= y <= b and x >= X1 - 2:
            return True
    return False


def ring(x, y, r):
    return (x in (X0 - r, X1 + r) and Y0 - r <= y <= Y1 + r) or (y in (Y0 - r, Y1 + r) and X0 - r <= x <= X1 + r)


def street(x, y):
    return 38 <= x <= 44 and y >= 18 or 18 <= y <= 23 or 39 <= x <= 43 and y <= 9


kinds, elev, cost, cover, props = [], [], [], [], []


def prop(kind, x, y, model='', length=34, rot=0):
    props.append(dict(kind=kind, tile=[x, y], px=px(x, y), model=model, length=length, rot=rot, canopy=kind.startswith('tree')))


def block(x, y):
    if 0 <= x < W and 0 <= y < H:
        i = y * W + x
        kinds[i], cost[i], cover[i] = 'CRAG', 0, 0.1


for y in range(H):
    for x in range(W):
        inside = X0 < x < X1 and Y0 < y < Y1
        shut = (ring(x, y, 0) or ring(x, y, 2)) and not opening(x, y)
        road = street(x, y) and (inside or opening(x, y) or 38 <= x <= 44 and y > Y1 or 18 <= y <= 23)
        kinds.append('CRAG' if shut else ('ROAD' if road else ('MEADOW' if inside else 'GRASS')))
        cost.append(0 if shut else (1 if road or inside else 1.12))
        elev.append(0)
        cover.append(.05 if inside else .18)
for y in range(Y0, Y1 + 1):
    for x in range(X0, X1 + 1):
        if ring(x, y, 0) and not opening(x, y):
            prop('camp_wall', x, y, 'palisade_front', 16, 0 if y in (Y0, Y1) else math.pi / 2)
for x, y, m in [(X0, Y0, 'tower_a'), (X1, Y0, 'tower_b'), (X0, Y1, 'tower_b'), (X1, Y1, 'tower_a')]:
    prop('camp_building', x, y, m, 49)
for s, a, b in GATES:
    for t, m in [(a - 1, 'gate_left'), (b + 1, 'gate_right')]:
        prop('camp_building', *((t, Y1 if s == 's' else Y0) if s in 'sn' else (X0 if s == 'w' else X1, t)), m, 36)
# model, tile, drawn width, blocked tiles wide and deep. Rows of tents either side of the streets, clear ground inside the bank.
BUILDINGS = [('command', 41, 14, 108, 6, 3), ('tent_b', 35, 14, 53, 3, 2), ('tent_a', 47, 14, 53, 3, 2)]
for i, (x, y) in enumerate([(26, 12), (31, 12), (26, 16), (31, 16), (26, 27), (31, 27), (26, 31), (31, 31), (35, 27), (35, 31)]):
    BUILDINGS.append((['tent_a', 'tent_b', 'tent_c'][i % 3], x, y, 53, 3, 2))
BUILDINGS += [('tent_c', 52, 12, 53, 3, 2), ('tent_a', 57, 12, 53, 3, 2), ('horse_picket', 53, 16, 89, 5, 2), ('smith', 48, 27, 56, 3, 2), ('tent_b', 48, 31, 53, 3, 2),
              ('store_tent', 54, 27, 68, 4, 2), ('supply_awning', 53, 31, 62, 3, 2), ('supplies', 57, 31, 34, 2, 1), ('supplies', 58, 27, 30, 2, 1), ('hearth', 29, 29, 30, 2, 1), ('hearth', 50, 10, 30, 2, 1)]
for model, x, y, w, bw, bh in BUILDINGS:
    prop('camp_building', x, y, model, w)
    for yy in range(y - bh + 1, y + 1):
        for xx in range(x - bw // 2, x + (bw + 1) // 2):
            block(xx, yy)
# The country outside. A Roman camp clears its surroundings: brush near it, real trees only where a band can gather unseen.
WOODS = [(7, 40, 9), (4, 9, 7), (70, 42, 6), (71, 6, 6), (20, 45, 6)]
for y in range(1, H - 1):
    for x in range(1, W - 1):
        if X0 - 5 <= x <= X1 + 5 and Y0 - 5 <= y <= Y1 + 5 or 36 <= x <= 46 and y > Y1 or 16 <= y <= 25:
            continue
        near = max((1 - math.dist((x, y), (a, b)) / r) for a, b, r in WOODS)
        i = y * W + x
        if near > 0:
            kinds[i], cost[i], cover[i] = 'FOREST_FLOOR', 1.25, .78
            if (x + y) % 2 == 0 and rng.random() < .34:
                prop('tree_cork_oak' if rng.random() < .7 else 'tree_pine', x, y)
        elif rng.random() < .035:
            kind = rng.choice(['bush_heather', 'bush_heather', 'boulder_granite'])
            prop(kind, x, y)
            if kind == 'boulder_granite':
                block(x, y)

iw, ih = W * T + P * 2, H * T + P * 2
Y, X = np.mgrid[-P:H * T + P, -P:W * T + P].astype(np.float32)
rs = np.random.default_rng(150)


def noise(step):
    a = rs.integers(0, 256, (max(2, ih // step), max(2, iw // step)), dtype=np.uint8)
    return np.asarray(Image.fromarray(a).resize((iw, ih), Image.Resampling.BICUBIC)).astype(np.float32) / 255 - .5


def mix(src, dst, a):
    return src * (1 - a[..., None]) + np.array(dst) * a[..., None]


def band(v, width, fade):
    return np.clip((width + fade - np.abs(v)) / fade, 0, 1)


n = noise(65) * 25 + noise(17) * 17 + noise(3) * 10 + rs.normal(0, 2.4, (ih, iw))
d = np.maximum(np.maximum((X0 * 16 + 8) - X, X - (X1 * 16 + 8)), np.maximum((Y0 * 16 + 8) - Y, Y - (Y1 * 16 + 8)))
j = noise(24) * 5
interior = np.clip((-d - 3 + j) / 13, 0, 1)
a = np.tile(np.array([105., 113., 72.]), (ih, iw, 1)) + n[..., None]
a = mix(a, [145, 119, 85], interior * .94) + n[..., None] * .32
court = (41 * 16 + 8, 21 * 16)
south = band(X - MID['s'] + noise(72) * 22, 29, 25) * np.clip((Y - court[1] + 30) / 45, 0, 1)
across = band(Y - MID['w'] + noise(90) * 18, 24, 22)
north = band(X - MID['n'] + noise(65) * 16, 20, 20) * np.clip((170 - Y) / 35, 0, 1)
lanes = np.maximum(np.maximum(south, across), north)
lanes = np.maximum(lanes, np.clip(1.5 - np.hypot((X - court[0]) / 62, (Y - court[1]) / 44), 0, 1))      # the court
a = mix(a, [169, 143, 108], lanes * .48 * interior)
a = mix(a, [153, 129, 91], lanes * .80 * (1 - interior))
grass = np.clip((noise(51) + noise(15) * .32 - .09) * 2.1, 0, .60)
a = mix(a, [108, 111, 72], grass * interior * (1 - lanes * .85))
for model, x, y, w, bw, bh in BUILDINGS:
    qx, qy = px(x, y)
    a = mix(a, [132, 109, 78], np.exp(-(((X - qx) / (w * .82)) ** 2 + ((Y - qy + 5) / (w * .37)) ** 2)) * .30)
gap = np.zeros_like(X)
for s, t0, t1 in GATES:
    half = (t1 - t0 + 1) * 8 - 13
    along, out = (X, (Y - (Y1 * 16 - 36)) if s == 's' else (Y0 * 16 + 36) - Y) if s in 'sn' else (Y, (X0 * 16 + 36) - X if s == 'w' else X - (X1 * 16 - 36))
    gap = np.maximum(gap, band(along - MID[s], half, 9) * np.clip(out / 25, 0, 1))
closed = 1 - gap
ditch = np.clip((13 - np.abs(d - 33 + j)) / 5, 0, 1) * closed
a = mix(a, [82, 66, 45], ditch * .96)
a = mix(a, [124, 116, 76], np.exp(-((d - 12 + j) / 10) ** 2) * closed * .92)
a = mix(a, [161, 135, 94], np.exp(-((d - 20 + j) / 3.3) ** 2) * closed * .85)
a = mix(a, [65, 53, 36], np.exp(-((d - 42 + j) / 3.8) ** 2) * closed * .89)
a = mix(a, [170, 145, 101], np.exp(-((d - 47 + j) / 3.4) ** 2) * closed * .62)
a += n[..., None] * (.35 + .24 * ditch[..., None])
a += lanes[..., None] * noise(7)[..., None] * 9
im = Image.fromarray(np.uint8(np.clip(a, 0, 255)), 'RGB')
draw = ImageDraw.Draw(im, 'RGBA')
for i in range(13500):
    x, y = rng.randrange(iw), rng.randrange(ih)
    inside = X0 * 16 < x - P < X1 * 16 and Y0 * 16 < y - P < Y1 * 16
    col = (74, 59, 39, 42) if inside else (52, 68, 35, 55)
    if rng.random() < .45:
        col = (199, 182, 129, 55)
    draw.line((x, y, x + rng.choice([1, 2, 3]), y + rng.choice([0, 1, -1])), fill=col, width=1)
for off in (-13, 13):
    draw.line([(P + MID['s'] + off + math.sin(y * .025) * 2, P + y) for y in range(Y1 * 16, H * 16 + P, 4)], fill=(89, 69, 43, 78), width=2)
im.save(ROOT / 'assets/locations/roman_camp/roman-fort-ground.jpg', quality=88)


def post(i, name, x, y, heading, role, men, **more):
    return dict(id=i, name=name, px=px(x, y), heading=heading, roles=[role] * men, officer=False, scout=role == 'velite', order='defend') | more


# In the order they are filled: a weak garrison holds the main gate, the commander and the stores, and leaves the rest open.
N, S, E, O = -math.pi / 2, math.pi / 2, 0.0, math.pi
romans = [post(101, 'Main Gate Guard', 41, 31, S, 'legionario', 8), post(102, "Commander's Guard", 41, 19, S, 'legionario', 7, officer=True),
          post(103, 'Stores Guard', 55, 24, E, 'legionario', 6), post(104, 'West Gate Skirmishers', 25, 21, O, 'velite', 6), post(105, 'East Gate Skirmishers', 58, 21, E, 'velite', 5),
          post(106, 'First Tents', 29, 23, S, 'legionario', 8, reserve=True), post(107, 'Second Tents', 52, 19, S, 'legionario', 8, reserve=True),
          post(108, 'North Gate Skirmishers', 41, 10, N, 'velite', 5), post(109, 'Third Tents', 29, 19, S, 'legionario', 8, reserve=True)]
spawns = [dict(id=1, name='Wolves', px=px(13, 40), heading=-.5, roles=['viriato'] + ['espadeiro'] * 5), dict(id=2, name='Bears', px=px(19, 43), heading=-.5, roles=['lanceiro'] * 5),
          dict(id=3, name='Ravens', px=px(9, 35), heading=-.4, roles=['fundeiro'] * 5)]
for s in spawns:
    s |= dict(officer=False, scout=False, order='defend')
exit_at = lambda i, name, x, y: dict(id=i, name=name, center=px(x, y), rect=[x * T + 8 - 40, y * T + 8 - 32, 80, 64])
data = dict(format='sentinel.godot2d.scenario/1', export='sentinel.godot2d.export/1', id='roman-fort', title='Roman Camp', seed=150, tile_px=T,
            grid=dict(w=W, h=H, kinds=kinds, elev=elev, cost=cost, cover=cover), props=props,
            road=dict(waypoints=[px(41, y) for y in (46, 40, 34, 28, 22)]), trails=[[px(x, 21) for x in (2, 10, 20, 30)], [px(x, 21) for x in (52, 62, 74)]],
            exits=[exit_at('west', 'the western woods', 5, 40), exit_at('east', 'the eastern gully', 71, 40), exit_at('north', 'the northern heath', 5, 8)],
            prep_anchors=[], objectives=[], spawns=spawns, roman_column=romans,
            battle=dict(id='roman-fort', type='camp_assault', title='Roman Camp', subtitle='', camera_focus=px(26, 33), camera_zoom=1.35, allow_extract_victory=False, time_limit_s=480,
                        mission_zone=px(41, 21), mission_radius=56, mission_hold_s=12, stores_zone=px(55, 29), stores_radius=46),
            metadata=dict(battlefield_art='roman_camp', ground_texture='res://assets/locations/roman_camp/roman-fort-ground.jpg', ground_padding=P))
(ROOT / 'data/scenarios/roman-fort.json').write_text(json.dumps(data) + '\n', encoding='utf-8')
print(len(props), 'props', sum(len(r['roles']) for r in romans), 'posts')
