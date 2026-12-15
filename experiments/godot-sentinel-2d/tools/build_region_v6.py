"""
SENTINEL: EAGLES' ROAD — region builder (Campaign V0.6).

Writes data/campaign/region.json: a 160x104 km world whose north-west quarter is the V3 world (80x52), cell for cell,
so V2/V3 positions, routes and saves stay valid. The three new quarters are authored here as features on a
deterministic noise base: same script, same map. Only the existing terrain kinds are used.

    python3 tools/build_region_v6.py            # writes the region and prints the new quarters
    python3 tools/build_region_v6.py --check    # prints only; exits 1 if a site cannot be reached

The map is a compressed, stylised region, not a survey: places named in the sources sit in their rough direction
from the Herminius massif, never at a measured position. Every site carries `history.category`:
    attested   named in the ancient sources and the identification is secure
    disputed   named in the ancient sources; where it stood is argued or unknown
    legendary  told in later legend or local tradition; no ancient source
    fictional  imagined for this campaign (a real kind of place may still be noted in `basis`)
Sources: docs/HISTORICAL-SOURCES-V6.md. Data format: docs/WORLD-DATA-FORMAT-V3.md (+ V6 notes in OPEN-WORLD-V06.md).
"""
import json
import math
import random
import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_region_v3 as v3  # noqa: E402

OUT = Path(__file__).resolve().parent.parent / "data" / "campaign" / "region.json"
W, H = 160, 104
OW, OH = v3.W, v3.H          # the V3 world, kept as the north-west quarter

# History of every V2/V3 site (the V3 register used `era` on places only; V6 classifies every site).
OLD_HISTORY = {
    "mons_veneris": ("disputed", "Appian, Iberica 64: Viriathus' camp on the Mount of Venus. Identification argued."),
    "erisana": ("disputed", "Appian, Iberica 69: Erisane, besieged by Servilianus. Site unknown."),
    "oxthraca": ("disputed", "Appian, Iberica 58: Oxthracae, the largest Lusitanian city, taken by Atilius (152 BC). "
                             "Site unknown; this ruin is a speculative reconstruction."),
    "berroes": ("fictional", "Granite boar and bull figures (berrões) are known in these uplands; this one is imagined."),
    "anta": ("fictional", "Megalithic chambers (antas) are common here and much older; this one is imagined."),
    "cabeco": ("fictional", "Hilltop offerings to native gods are attested in Lusitania; this summit is imagined."),
}

V6_SITES = [
    # The eastern uplands (north of the great river)
    {"id": "fraguas", "kind": "village", "cell": [99, 9], "name": "Fráguas"},
    {"id": "lameiro", "kind": "village", "cell": [103, 30], "name": "Lameiro"},
    {"id": "queimada", "kind": "abandoned", "cell": [113, 19], "name": "Queimada"},
    {"id": "lancia", "kind": "castro", "cell": [126, 12], "name": "Lancia"},
    {"id": "fonte_moura", "kind": "sacred", "cell": [143, 7], "name": "Fonte da Moura"},
    {"id": "penha_alta", "kind": "refuge", "cell": [118, 31], "name": "Penha Alta"},
    {"id": "igaedis", "kind": "castro", "cell": [124, 41], "name": "Igaedis"},
    {"id": "monsanto", "kind": "refuge", "cell": [133, 33], "name": "Monsanto"},
    # The far bank (south of the great river)
    {"id": "castra_ripae", "kind": "fort", "cell": [100, 57], "name": "Castra Ripae"},
    {"id": "castra_vetera", "kind": "ruin", "cell": [46, 56], "name": "Castra Vetera"},
    {"id": "azinhal", "kind": "village", "cell": [22, 66], "name": "Azinhal"},
    {"id": "montado", "kind": "village", "cell": [64, 70], "name": "Montado"},
    {"id": "castro_velho", "kind": "castro", "cell": [40, 82], "name": "Castro Velho"},
    {"id": "conistorgis", "kind": "castro", "cell": [34, 99], "name": "Conistorgis"},
    {"id": "lapa_sul", "kind": "refuge", "cell": [76, 92], "name": "Lapa do Sul"},
    {"id": "seixo", "kind": "village", "cell": [128, 66], "name": "Seixo"},
    {"id": "cromeleque", "kind": "sacred", "cell": [112, 82], "name": "Cromeleque"},
    {"id": "castro_queimado", "kind": "abandoned", "cell": [150, 90], "name": "Castro Queimado"},
]
V6_HISTORY = {
    "lancia": ("disputed", "Lancienses Oppidani: a people named on the Alcântara bridge inscription (CIL II 760, "
                           "AD 104-106). Where their town stood is argued (Belmonte and other places are proposed)."),
    "igaedis": ("attested", "Civitas Igaeditanorum, at Idanha-a-Velha: secure, but named only in Roman-era inscriptions. "
                            "The town of 147 BC is reconstructed."),
    "conistorgis": ("disputed", "Appian, Iberica 57-58: Conistorgis, town of the Conii, allied to Rome, taken by the "
                                "Lusitanians under Caucaenus. Site unknown; placed only as 'far to the south'."),
    "monsanto": ("legendary", "Local legend (Lenda da Bezerra): after a long siege the defenders fed a calf their last grain "
                              "and threw it from the walls, and the besiegers gave up. Versions name Romans, Moors or "
                              "Castilians. The rock is real; the siege has no ancient source."),
    "fonte_moura": ("legendary", "Springs of the enchanted Moura are a later folk motif across Portugal. "
                                 "No ancient source."),
    "cromeleque": ("fictional", "Stone circles (cromeleques) are known in the south and far older; this one is imagined."),
    "castra_vetera": ("fictional", "Roman marching camps of the earlier campaigns are recorded in general; "
                                   "this one is imagined."),
}

V6_ROUTES = {
    # Castra Ripae's patrol keeps the south-bank road and the ford below Lameiro.
    "south_bank": [[100, 57], [84, 57], [70, 57], [84, 57], [100, 57], [97, 51], [100, 46], [97, 51]],
}
V6_HIDDEN = [
    # A goat path straight over the ridge between Igaedis and the highlands.
    {"id": "gardunha_pass", "kind": "pass", "cells": [[124, 34], [124, 33], [124, 32], [124, 31], [124, 30],
                                                      [124, 29], [124, 28]]},
    # Shallows across the great river below Seixo.
    {"id": "deep_ford", "kind": "shallows", "cells": [[140, 48]]},
    # A charcoal-burners' track through the cork woods, Azinhal to Castro Velho.
    {"id": "cork_track", "kind": "track", "cells": [[24, 68], [26, 70], [28, 72], [30, 74], [32, 76], [34, 78],
                                                    [36, 80], [38, 81]]},
]

RIDGE = ((112, 34), (138, 26))    # the Gardunha-like ridge south of the highlands
SOUTH_RIDGE = ((52, 66), (72, 92))


def noise(seed, scale):
    """Smooth value noise in 0..1 on the W x H grid."""
    rnd = random.Random(seed)
    gw, gh = W // scale + 2, H // scale + 2
    grid = [[rnd.random() for _ in range(gw)] for _ in range(gh)]
    out = [[0.0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            fx, fy = x / scale, y / scale
            ix, iy = int(fx), int(fy)
            tx, ty = fx - ix, fy - iy
            tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
            a = grid[iy][ix] * (1 - tx) + grid[iy][ix + 1] * tx
            b = grid[iy + 1][ix] * (1 - tx) + grid[iy + 1][ix + 1] * tx
            out[y][x] = a * (1 - ty) + b * ty
    return out


def great_river_y(x):
    """The great river's line east of the V3 world (it leaves V3 at (79,44))."""
    pts = [(79, 44), (86, 46), (95, 45), (104, 47), (116, 46), (126, 48), (136, 47), (146, 49), (159, 48)]
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        if ax <= x <= bx:
            return ay + (by - ay) * (x - ax) / (bx - ax)
    return 51.0      # west of x=79 the V3 rows hold the river; the new land starts below row 51


def elevation(x, y, r2):
    """Authored relief, 0 (plain) .. 1 (high mountain)."""
    north = y < great_river_y(x)
    if north:
        e = 0.34
        if x < 98:                                   # the massif runs on east of V3, falling away
            e = 0.82 - (x - 80) * 0.025 - max(0, y - 6) * 0.012 + (r2[y][x] - 0.5) * 0.3
        elif y < 22 and x >= 114:                    # the forested highlands of the north-east
            e = 0.56 + (r2[y][x] - 0.5) * 0.35
        e += v3.ridge(x, y, *RIDGE, 3.4, 0.6)
        e += v3.bump(x, y, 133, 33, 3.2, 0.6)       # Monsanto's inselberg
        e += v3.bump(x, y, 118, 31, 2.5, 0.25)      # Penha Alta, on the ridge's flank
        e -= v3.bump(x, y, 124, 41, 6, 0.15)        # Igaedis' open plain
        e -= v3.bump(x, y, 103, 30, 5, 0.2)         # Lameiro's meadow
    else:
        e = 0.27                                     # the far bank: low, rolling, wooded
        if x >= 104:
            e = 0.5 + (r2[y][x] - 0.5) * 0.35         # broken hills to the south-east
        e += v3.ridge(x, y, *SOUTH_RIDGE, 2.4, 0.5)
        e += v3.bump(x, y, 76, 92, 4, 0.35)          # the hill of Lapa do Sul
        e -= v3.bump(x, y, 64, 70, 5, 0.2)
    return e


def line(a, b):
    (x0, y0), (x1, y1) = a, b
    n = max(abs(x1 - x0), abs(y1 - y0)) or 1
    return [(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)) for i in range(n + 1)]


def poly(points):
    cells = []
    for a, b in zip(points, points[1:]):
        cells += line(a, b)
    return cells


def is_new(x, y):
    return x >= OW or y >= OH


def build():
    old = v3.build()
    g = [["."] * W for _ in range(H)]
    rough, veg, r2 = noise(61, 5), noise(73, 4), noise(89, 3)
    level = {"M": 0.85, "h": 0.6, "r": 0.7, "f": 0.35, "~": 0.2}
    for y in range(H):
        for x in range(W):
            if not is_new(x, y):
                g[y][x] = old[y][x]
                continue
            e = elevation(x, y, r2) + (rough[y][x] - 0.5) * 0.3
            # Blend into the V3 world's east and south edges over five cells.
            if x >= OW and y < OH and x < OW + 5:
                e += (level.get(old[y][OW - 1], 0.3) - e) * (OW + 5 - x) / 6
            if y >= OH and x < OW and y < OH + 5:
                e += (level.get(old[OH - 1][x], 0.3) - e) * (OH + 5 - y) / 6
            k = "M" if e > 0.74 else ("h" if e > 0.5 else ".")
            south = y >= great_river_y(x)
            forest_line = 0.6 if south else 0.64     # the cork and holm-oak woods of the far bank are thicker
            if k != "M" and veg[y][x] > forest_line:
                k = "f"
            g[y][x] = k

    def put(cells, ch, keep=()):
        for (x, y) in cells:
            if 0 <= x < W and 0 <= y < H and is_new(x, y) and g[y][x] not in keep:
                g[y][x] = ch

    # Rivers.
    great = poly([(80, 45), (86, 46), (95, 45), (104, 47), (116, 46), (126, 48), (136, 47), (146, 49), (159, 48)])
    upland = poly([(108, 0), (107, 14), (110, 26), (107, 38), (110, 47)])          # the valley river, into the great
    south = poly([(84, 103), (80, 90), (86, 76), (82, 64), (87, 53), (88, 47)])     # a tributary from the south
    stream = poly([(50, 61), (46, 72), (50, 86), (46, 103)])                       # off the south ridge, out of the map
    put([(80, 44)], "~")                                                            # joins the V3 river at (79,44)
    for r in (great, upland, south, stream):
        put(r, "~")
    # Crossings sit on the river's own cells: fords on the great river and the valley river, a Roman bridge and a
    # ford on the tributary.
    def on_x(river, x):
        return [c for c in river if c[0] == x][:1]

    def on_y(river, y):
        return [c for c in river if c[1] == y][:1]

    put(on_x(great, 97) + on_x(great, 131), "o")
    put(on_y(upland, 8) + on_y(upland, 24) + on_y(upland, 35), "o")
    put(on_y(south, 57), "b")
    put(on_y(south, 87), "o")
    # Roman roads: the via south from the V3 road head, and the south-bank road east to Castra Ripae and beyond.
    road = poly([(5, 52), (6, 62), (14, 74), (24, 86), (30, 103)]) + \
        poly([(6, 62), (30, 60), (52, 58), (82, 57)]) + poly([(84, 57), (100, 57), (125, 58), (150, 60), (159, 62)])
    put(road, "=", keep=("~", "b", "o"))
    tracks = [
        poly([(80, 22), (88, 20), (95, 14), (99, 9)]),                       # from the V3 plain up to Fráguas
        poly([(99, 9), (101, 18), (103, 30)]),                               # Fráguas → Lameiro, down the valley
        poly([(103, 30), (106, 27), (109, 24), (113, 19)]),                  # Lameiro → Queimada over the ford
        poly([(103, 30), (99, 38), (97, 46), (97, 51), (100, 57)]),          # Lameiro → the great ford → Ripae
        poly([(103, 30), (108, 35), (116, 39), (124, 41)]),                  # Lameiro → Igaedis
        poly([(124, 41), (129, 37), (133, 33)]),                             # Igaedis → Monsanto
        poly([(124, 41), (140, 36), (142, 24), (134, 16), (126, 12)]),       # Igaedis → round the ridge → Lancia
        poly([(126, 12), (135, 9), (143, 7)]),                               # Lancia → Fonte da Moura
        poly([(126, 12), (115, 10), (107, 8), (99, 9)]),                     # Lancia → Fráguas over the ford
        poly([(116, 39), (118, 31)]),                                        # up to Penha Alta
        poly([(124, 41), (131, 47), (131, 52), (128, 58)]),                  # Igaedis → great ford → the road
        poly([(46, 52), (46, 56)]),                                          # the V3 south bank → the old camp
        poly([(52, 58), (58, 64), (64, 70)]),                                # road → Montado
        poly([(14, 70), (22, 66)]),                                          # road → Azinhal
        poly([(24, 86), (32, 84), (40, 82)]),                                # road → Castro Velho
        poly([(28, 96), (34, 99)]),                                          # road → Conistorgis
        poly([(64, 70), (70, 82), (76, 92)]),                                # Montado → Lapa do Sul
        poly([(76, 92), (84, 87), (96, 84), (112, 82)]),                     # Lapa do Sul → the stone circle
        poly([(125, 58), (128, 66)]),                                        # road → Seixo
        poly([(128, 66), (120, 75), (112, 82)]),                             # Seixo → Cromeleque
        poly([(128, 66), (140, 78), (150, 90)]),                             # Seixo → Castro Queimado
    ]
    for t in tracks:
        put(t, ":", keep=("~", "b", "o", "="))
    put([(118, 31), (133, 33), (76, 92)], "r")       # refuges are terrain too (deep cover)
    for s in V6_SITES:                                # every place stands on open ground of its own kind
        x, y = s["cell"]
        if s["kind"] in ("village", "castro", "fort", "abandoned"):
            if g[y][x] in ("M", "~", "f"):
                g[y][x] = "."
        elif g[y][x] == "~":
            g[y][x] = "h"
    for hp in V6_HIDDEN:                              # hidden paths are walked as their base terrain until known
        for x, y in hp["cells"]:
            if hp["kind"] == "shallows":
                g[y][x] = "~"
            elif g[y][x] in ("~", "o", "b", "=", ":"):
                pass
            elif hp["kind"] == "pass":
                g[y][x] = "M"          # the ridge stands over the goat path until someone shows it
            else:
                g[y][x] = "f"
    return ["".join(r) for r in g]


def reachable(rows, start):
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and rows[n[1]][n[0]] != "~":
                seen.add(n)
                q.append(n)
    return seen


def history(site_id):
    cat, basis = V6_HISTORY.get(site_id) or OLD_HISTORY.get(site_id) or ("fictional", "")
    out = {"category": cat}
    if basis:
        out["basis"] = basis
    return out


def main():
    rows = build()
    sites = [dict(s) for s in v3.V2_SITES + v3.V3_SITES + V6_SITES]
    for s in sites:
        s["history"] = history(s["id"])
    reach = reachable(rows, (8, 10))
    bad = [s["id"] for s in sites if tuple(s["cell"]) not in reach]
    for y in range(H):
        print("%3d %s" % (y, rows[y][OW:] if y < OH else rows[y]))
    print("sites %d, unreachable: %s" % (len(sites), bad or "none"))
    if bad:
        sys.exit(1)
    if "--check" in sys.argv:
        return
    region = {
        "name": "Montes Hermínios",
        "about": "V0.6: 160x104 km. The north-west quarter is the V3 world unchanged. Built by tools/build_region_v6.py.",
        "width": W, "height": H, "km_per_cell": 1, "legend": v3.LEGEND, "rows": rows,
        "sites": sites, "routes": {**v3.V2_ROUTES, **v3.V3_ROUTES, **V6_ROUTES}, "company_start": [8, 10],
        "hidden_paths": v3.V2_HIDDEN + v3.V3_HIDDEN + V6_HIDDEN,
    }
    OUT.write_text(json.dumps(region, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
