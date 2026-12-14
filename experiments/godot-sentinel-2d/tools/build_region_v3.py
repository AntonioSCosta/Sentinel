"""
SENTINEL: EAGLES' ROAD — region builder (World Expansion V3).

Writes data/campaign/region.json: an 80x52 km world whose north-west quarter is the V2 valley, cell for cell, so V2
positions, routes and saves stay valid. The other three quarters are authored here as features (massif, rivers, roads,
tracks, forests) on a deterministic noise base: same script, same map. Only the existing terrain kinds are used.

    python3 tools/build_region_v3.py            # writes the region and prints the map
    python3 tools/build_region_v3.py --check    # prints only; exits 1 if a site cannot be reached

Sources for named places: docs/HISTORICAL-SOURCES-V3.md. Data format: docs/WORLD-DATA-FORMAT-V3.md.
"""
import json
import math
import random
import sys
from collections import deque
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "data" / "campaign" / "region.json"
W, H = 80, 52

# The V2 valley (40x26), frozen exactly as shipped in 7695d3b.
V2_ROWS = [
    "...............~..............hhhhhh.hh.",
    "...............~............hhhhhMMhMh..",
    "...............~...........hhhhMMMMMMhhh",
    "....ff........~~..........hhhhMMMMMMrMMh",
    "...fffff......~..........hhhhMMMMMMMMMMM",
    "..fffffff.....~.........=.hhhhMMMMMMMMMM",
    "...ffffff.....~.....:::==.hhhMMMMMMMMMMh",
    "..fffrfff....~~....::..=::.hhMMMMMMMMMMM",
    ".fffffffff...o::::::f.==.::hhhMMMMMMMMMh",
    "..fffffff....~...ffff==...:..hhhh:MhMhh.",
    "..ffffffff...~..fffff=f...:.hh.h::hhh...",
    "...ffffff...~~..fffff=f...::..h::.h.....",
    "...fffff....~....fff==....h::h::h.......",
    ".....ff.....~.......=.....hh:::ff.......",
    "............~.......=.....hhh:ffff......",
    "............~~......=....hhhffffff......",
    ".............~.....==......hhfffff.h....",
    ".............~..====.........hff.hh.hh..",
    "............bb===..............hhhhhhhhh",
    "...........=b.................hhhhhhhhhh",
    "......======~........fffff...hhhhhhhhhhh",
    ".....==..f..~.......fffffhhhhhhhhhhhhhhh",
    "======fffff.~......ffffffhhrhhhhhhhhhhhh",
    "......ffffff~.......fffffhhhhhhhhhhhhhhh",
    "......fffff~~.......ffffff.h...hhhhhhhhh",
    "........f..~.....................hhh.hh.",
]
V2_SITES = [
    {"id": "ribeira", "kind": "village", "cell": [14, 19]},
    {"id": "vau", "kind": "village", "cell": [12, 8]},
    {"id": "souto", "kind": "village", "cell": [30, 15]},
    {"id": "penedo", "kind": "castro", "cell": [33, 9]},
    {"id": "fort_aquae", "kind": "fort", "cell": [20, 16], "name": "Castellum Aquae"},
    {"id": "fort_alta", "kind": "fort", "cell": [24, 4], "name": "Castra Alta"},
    {"id": "depot", "kind": "depot", "cell": [0, 22], "name": "Via Romana"},
    {"id": "lapa", "kind": "refuge", "cell": [36, 3], "name": "Lapa dos Mouros"},
    {"id": "mata_escura", "kind": "refuge", "cell": [5, 7], "name": "Mata Escura"},
    {"id": "penhas", "kind": "refuge", "cell": [27, 22], "name": "Penhas Negras"},
]
V2_ROUTES = {
    "road_south": [[20, 16], [16, 17], [12, 18], [14, 19], [16, 17]],
    "ford_watch": [[24, 4], [23, 7], [20, 6], [14, 8], [20, 6], [23, 7]],
    "hill_sweep": [[20, 16], [24, 14], [28, 13], [26, 9], [21, 11]],
}
V2_HIDDEN = [
    {"id": "shallows", "kind": "shallows", "cells": [[12, 14]]},
    {"id": "goat_pass", "kind": "pass", "cells": [[34, 8], [35, 7], [35, 6], [36, 5], [36, 4]]},
]

# V3 places. `era`: attested | uncertain | legendary | fictional (see the source register).
V3_SITES = [
    # Herminius massif (north-east)
    {"id": "covao", "kind": "village", "cell": [58, 9], "name": "Covão"},
    {"id": "cova_loba", "kind": "cave", "cell": [69, 4], "name": "Cova da Loba"},
    {"id": "cabeco", "kind": "sacred", "cell": [50, 3], "name": "Cabeço das Ofertas"},
    {"id": "berroes", "kind": "sacred", "cell": [63, 15], "name": "Berrões"},
    # Roman south-west
    {"id": "castra_hiberna", "kind": "fort", "cell": [14, 37], "name": "Castra Hiberna"},
    {"id": "fonte", "kind": "village", "cell": [19, 33], "name": "Fonte"},
    {"id": "vale_ermo", "kind": "abandoned", "cell": [30, 31], "name": "Vale Ermo"},
    {"id": "barca", "kind": "village", "cell": [25, 42], "name": "Barca"},
    {"id": "mons_veneris", "kind": "refuge", "cell": [11, 48], "name": "Mons Veneris"},
    # Rugged south-east
    {"id": "erisana", "kind": "castro", "cell": [56, 33], "name": "Erisana"},
    {"id": "oxthraca", "kind": "ruin", "cell": [71, 38], "name": "Oxthraca"},
    {"id": "anta", "kind": "ruin", "cell": [46, 48], "name": "Anta da Moura"},
]
V3_ROUTES = {
    # Castra Hiberna's patrol watches the road, the fords and the smiths.
    "river_watch": [[14, 37], [19, 34], [24, 41], [14, 41], [4, 40], [4, 36]],
}
V3_HIDDEN = [
    # Tribola: a thicket ravine through the south-eastern forest (name attested, place uncertain).
    {"id": "tribola", "kind": "track", "cells": [[44, 36], [45, 35], [46, 35], [47, 34], [48, 33], [49, 32], [50, 31]]},
    # The herders' track over the massif, from Covão down to the eastern hills.
    {"id": "herders_track", "kind": "pass", "cells": [[60, 8], [61, 7], [62, 6], [63, 6], [64, 5], [65, 5], [66, 5],
                                                      [67, 5], [68, 5]]},
    # A smugglers' crossing of the great river, below Erisana.
    {"id": "smugglers_ford", "kind": "shallows", "cells": [[52, 44]]},
]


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


def bump(x, y, cx, cy, r, h):
    d = math.hypot(x - cx, y - cy)
    return h * max(0.0, 1.0 - d / r)


rough2 = None


RIDGE = ((41, 29), (53, 39))   # the ridge Tribola's thicket cuts through


def ridge(x, y, a, b, w, h):
    """A raised line from a to b, `w` cells wide."""
    (ax, ay), (bx, by) = a, b
    t = max(0.0, min(1.0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)))
    d = math.hypot(x - (ax + t * (bx - ax)), y - (ay + t * (by - ay)))
    return h * max(0.0, 1.0 - d / w)


def elevation(x, y):
    """Authored relief, 0 (plain) .. 1 (high mountain)."""
    e = 0.28
    if x >= 40 and y < 26:                      # Herminius: high in the north, falling to the south
        e = 0.8 - max(0, y - 4) * 0.022 + (rough2[y][x] - 0.5) * 0.35
    elif x >= 40:                               # the rugged south-east
        e = 0.52
    elif y >= 26:                               # the Roman lowlands, a hill spine around Vale Ermo
        e = 0.26 + bump(x, y, 31, 31, 8, 0.32)
    if y >= 45:                                 # south of the great river: low, with the olive mountain
        e = 0.3 + bump(x, y, 11, 48, 6, 0.38) + bump(x, y, 46, 49, 6, 0.2)
    e += bump(x, y, 71, 38, 6, 0.18)            # Oxthraca's hill
    if 26 <= y < 43:
        e += ridge(x, y, *RIDGE, 2.2, 0.45)
    e -= bump(x, y, 58, 9, 6, 0.6)              # the glacial hollow of Covão
    e -= bump(x, y, 56, 33, 5, 0.25)            # Erisana's cleared ground
    return e


def build():
    g = [["."] * W for _ in range(H)]
    global rough2
    rough, veg, rough2 = noise(11, 5), noise(23, 4), noise(37, 3)
    edge = {"M": 0.85, "h": 0.6, "r": 0.7}
    for y in range(H):
        for x in range(W):
            e = elevation(x, y) + (rough[y][x] - 0.5) * 0.3
            # Blend into the V2 valley's east and south edges over four cells.
            if x >= 40 and y < 26 and x < 44:
                e += (edge.get(V2_ROWS[y][39], 0.3) - e) * (44 - x) / 5
            if y >= 26 and x < 40 and y < 30:
                e += (edge.get(V2_ROWS[25][x], 0.3) - e) * (30 - y) / 5
            k = "M" if e > 0.74 else ("h" if e > 0.5 else ".")
            forest_line = 0.58 if (x >= 40 and y >= 26) else 0.66
            if k != "M" and veg[y][x] > forest_line:
                k = "f"
            g[y][x] = k
    for y in range(26):                         # the V2 valley, exactly
        for x in range(40):
            g[y][x] = V2_ROWS[y][x]

    def put(cells, ch, keep=()):
        for (x, y) in cells:
            if 0 <= x < W and 0 <= y < H and g[y][x] not in keep:
                g[y][x] = ch

    def line(a, b):
        (x0, y0), (x1, y1) = a, b
        n = max(abs(x1 - x0), abs(y1 - y0))
        return [(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)) for i in range(n + 1)]

    def poly(points):
        cells = []
        for a, b in zip(points, points[1:]):
            cells += line(a, b)
        return cells

    # Thickets: Tribola's forest and the woods under Herminius.
    for y in range(28, 42):
        for x in range(40, 56):
            if veg[y][x] > 0.35 and g[y][x] not in ("M", "h"):
                g[y][x] = "f"
    # Rivers (8-connected lines block: diagonals need both sides open).
    great = poly([(0, 44), (9, 45), (18, 43), (27, 44), (36, 45), (45, 43), (54, 44), (63, 45), (72, 43), (79, 44)])
    west = poly([(11, 25), (12, 30), (10, 35), (11, 40), (9, 45)])
    zezere = poly([(66, 12), (68, 18), (67, 24), (69, 31), (68, 37), (72, 43)])
    for r in (great, west, zezere):
        put(r, "~")
    # Crossings: a Roman bridge, the ferry ford at Barca, fords on the eastern river.
    put([(4, 44)], "b")
    put([(26, 44)], "o")
    put([(10, 35), (11, 35)], "b")
    put([(69, 31)], "o")
    put([(75, 44)], "o")
    put([(67, 24)], "o")
    # The Roman road: depot south to Castra Hiberna, on to the bridge and beyond the river.
    road = poly([(3, 22), (3, 35), (9, 35), (12, 36), (14, 37)]) + poly([(3, 35), (4, 43)]) + poly([(4, 45), (5, 51)])
    put(road, "=", keep=("~", "b", "o"))
    # Tracks: the people's ways.
    tracks = [
        poly([(27, 23), (28, 27), (30, 31), (27, 36), (25, 41)]),            # Penhas → Vale Ermo → Barca
        poly([(19, 33), (22, 31), (28, 27)]),                                # Fonte joins the hill track
        poly([(39, 12), (46, 12), (52, 13), (56, 11), (58, 9)]),             # Penedo's hills → Covão
        poly([(36, 17), (44, 22), (50, 27), (56, 33)]),                      # Souto → Erisana
        poly([(56, 33), (62, 35), (68, 31), (69, 31), (70, 36), (71, 38)]),  # Erisana → Oxthraca (fords the river)
        poly([(26, 44), (30, 47), (40, 49), (46, 48)]),                      # Barca → the anta, south bank
        poly([(58, 9), (60, 13), (63, 15), (66, 20), (67, 24)]),             # Covão → Berrões → the eastern ford
    ]
    for t in tracks:
        put(t, ":", keep=("~", "b", "o", "="))
    # Refuges are terrain too (deep cover); the cave and the olive mountain.
    put([(69, 4), (11, 48)], "r")
    for s in V3_SITES:                          # every place stands on open ground of its own kind
        x, y = s["cell"]
        if s["kind"] in ("village", "castro", "fort", "abandoned"):
            if g[y][x] in ("M", "~", "f"):
                g[y][x] = "."
        elif g[y][x] in ("~",):
            g[y][x] = "h"
    for hp in V3_HIDDEN:                        # hidden paths are walked as their base terrain until known
        for x, y in hp["cells"]:
            if hp["kind"] == "shallows":
                g[y][x] = "~"
            elif g[y][x] in ("~", "o", "b", "="):
                pass
            else:
                # a pass, or a thicket track through the ridge, hides in the mountain it crosses
                g[y][x] = "M" if hp["kind"] == "pass" or g[y][x] == "M" or hp["id"] == "tribola" and ridge(x, y, *RIDGE, 2.2, 1.0) > 0.3 else "f"
    return ["".join(r) for r in g]


LEGEND = {".": "plain", "=": "road", ":": "track", "f": "forest", "h": "hills", "M": "mountain", "~": "river",
          "o": "ford", "b": "bridge", "r": "refuge"}


def reachable(rows, start, extra_open=()):
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and (rows[n[1]][n[0]] != "~" or n in extra_open):
                seen.add(n)
                q.append(n)
    return seen


def main():
    rows = build()
    sites = V2_SITES + V3_SITES
    reach = reachable(rows, (8, 10))
    bad = [s["id"] for s in sites if tuple(s["cell"]) not in reach]
    print("\n".join("%2d %s" % (i, r) for i, r in enumerate(rows)))
    print("sites %d, unreachable: %s" % (len(sites), bad or "none"))
    if bad:
        sys.exit(1)
    if "--check" in sys.argv:
        return
    region = {
        "name": "Montes Hermínios",
        "about": "V3: 80x52 km. The north-west quarter is the V2 valley unchanged. Built by tools/build_region_v3.py.",
        "width": W, "height": H, "km_per_cell": 1, "legend": LEGEND, "rows": rows,
        "sites": sites, "routes": {**V2_ROUTES, **V3_ROUTES}, "company_start": [8, 10],
        "hidden_paths": V2_HIDDEN + V3_HIDDEN,
    }
    OUT.write_text(json.dumps(region, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
