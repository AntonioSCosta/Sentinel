"""Builds data/region.json: the hand-placed Montes Hermínios region (40 x 26 cells of 1 km).

The layout is authored here as shapes (ridges, river, road, woods) so it stays editable; the output is plain
data the simulation reads. Run: python3 tools/build_region.py  (deterministic, no randomness)."""
import json
import math
import os

W, H = 40, 26
grid = [["." for _ in range(W)] for _ in range(H)]


def put(x, y, c, over="."):
    if 0 <= x < W and 0 <= y < H and grid[y][x] in over:
        grid[y][x] = c


def blob(cx, cy, rx, ry, c, over=".", wobble=0.0):
    for y in range(H):
        for x in range(W):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            if d <= 1.0 + wobble * math.sin(x * 1.7 + y * 2.3):
                put(x, y, c, over)


def line(points, c, over):
    """Rasterise a polyline cell by cell (4-connected so paths never cut corners)."""
    cells = []
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        x, y = x0, y0
        while (x, y) != (x1, y1):
            cells.append((x, y))
            if abs(x1 - x) >= abs(y1 - y):
                x += 1 if x1 > x else -1
            else:
                y += 1 if y1 > y else -1
        cells.append((x1, y1))
    for x, y in cells:
        put(x, y, c, over)
    return cells


# Mountains of the Hermínios in the north-east, hills on their skirts and a southern ridge.
blob(33, 5, 8, 6, "h", wobble=0.25)
blob(34, 5, 5.5, 4.2, "M", over="h", wobble=0.2)
blob(35, 21, 6, 4.5, "h", wobble=0.3)
blob(27, 22, 2.5, 2, "h", wobble=0.2)
blob(29, 14, 4, 3, "h", wobble=0.2)
# Woods: the dark western wood, the oak wood between the forts (the road runs through it), chestnuts by Souto, a southern wood.
blob(5, 8, 4, 5, "f", wobble=0.3)
blob(19, 10, 3.5, 2.5, "f", wobble=0.2)
blob(31, 15, 3, 2.2, "f", over=".h", wobble=0.2)
blob(23, 22, 4, 2.5, "f", wobble=0.25)
blob(8, 23, 3, 2, "f", wobble=0.2)
# The river comes down from the north, west of centre.
river = line([(15, 0), (14, 4), (13, 8), (12, 12), (13, 16), (12, 19), (11, 25)], "~", over=".fhM")
# The Roman road: from the depot at the south-west edge, over the bridge, to the lower fort, then up to the high fort.
road = line([(0, 22), (6, 20), (12, 18), (16, 17), (20, 15), (21, 11), (23, 7), (24, 5)], "=", over=".fh")
for x, y in road:
    if (x, y) in river:
        grid[y][x] = "b"
# The ford: the only crossing outside the Roman bridge.
grid[8][13] = "o"
# A herders' track from the ford to Souto and on up to the castro.
line([(14, 8), (20, 6), (26, 9), (29, 14)], ":", over=".fh")
line([(29, 14), (31, 11), (33, 9)], ":", over=".fhM")
# Refuges: places to hide and recover.
refuges = {"lapa": (36, 3), "mata_escura": (5, 7), "penhas": (27, 22)}
for x, y in refuges.values():
    grid[y][x] = "r"

sites = [
    {"id": "ribeira", "kind": "village", "cell": [14, 19]},
    {"id": "vau", "kind": "village", "cell": [12, 8]},
    {"id": "souto", "kind": "village", "cell": [30, 15]},
    {"id": "penedo", "kind": "castro", "cell": [33, 9]},
    {"id": "fort_aquae", "kind": "fort", "cell": [20, 16], "name": "Castellum Aquae"},
    {"id": "fort_alta", "kind": "fort", "cell": [24, 4], "name": "Castra Alta"},
    {"id": "depot", "kind": "depot", "cell": [0, 22], "name": "Via Romana"},
    {"id": "lapa", "kind": "refuge", "cell": list(refuges["lapa"]), "name": "Lapa dos Mouros"},
    {"id": "mata_escura", "kind": "refuge", "cell": list(refuges["mata_escura"]), "name": "Mata Escura"},
    {"id": "penhas", "kind": "refuge", "cell": list(refuges["penhas"]), "name": "Penhas Negras"},
]
# Settlements sit on open ground (a village is never inside a river cell).
for s in sites:
    x, y = s["cell"]
    if grid[y][x] in "~M":
        raise SystemExit(f"site {s['id']} on impassable terrain")

# Patrol routes (waypoints in cells) and the starting placement of Roman parties.
routes = {
    "road_south": [[20, 16], [16, 17], [12, 18], [14, 19], [16, 17]],
    "ford_watch": [[24, 4], [23, 7], [20, 6], [14, 8], [20, 6], [23, 7]],
    "hill_sweep": [[20, 16], [24, 14], [28, 13], [26, 9], [21, 11]],
}

region = {
    "name": "Montes Hermínios",
    "width": W, "height": H, "km_per_cell": 1.0,
    "legend": {".": "plain", "=": "road", ":": "track", "f": "forest", "h": "hills", "M": "mountain",
               "~": "river", "o": "ford", "b": "bridge", "r": "refuge"},
    "rows": ["".join(r) for r in grid],
    "sites": sites,
    "routes": routes,
    "company_start": [8, 10],
}
out = os.path.join(os.path.dirname(__file__), "..", "data", "region.json")
with open(out, "w", encoding="utf-8") as f:
    json.dump(region, f, ensure_ascii=False, indent=1)
print("\n".join(region["rows"]))
