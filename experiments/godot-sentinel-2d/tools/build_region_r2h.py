"""
SENTINEL: EAGLES' ROAD — R2-H region builder (Hostile Highlands, P2A).

Writes data/campaign/region.json: 280 x 256 cells at 1 km, from committed inputs only:
    tools/r2h/terrain_1km.npz   elevation (m), drainage area (km2) and painted-woodland share per 1 km cell
    tools/r2h/layout.json       sites, crossings, Roman roads and tracks of the approved P1 layout (km)
    tools/r2h/v06_sites.json    the 40 V0.6 places, whose fields (except `cell`) are kept
The painted ground texture (assets/region/r2h_ground.jpg) comes from the same layout; see docs/visual-v07/.

    python3 tools/build_region_r2h.py           # writes the region
    python3 tools/build_region_r2h.py --check   # prints only; exits 1 if a place cannot be reached

Rules kept from V0.6: the same legend and terrain kinds, every one of the 40 place ids (fields other than `cell`
are carried over from the V0.6 region), the same patrol route names. Only the two large rivers block movement; they
are crossed at the bridge, the ferry and the fords. Rivers, ranges and forests carry no names.
"""
import json
import sys
from collections import deque
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "data" / "campaign" / "region.json"
W, H = 280, 256
BIG_RIVER_KM2 = 12000.0
N8 = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]

NEW_SITES = {   # proposed in P1, provisionally approved; positions are interpretation
    "helmantica": ("castro", "attested", "Polybius 3.14, Livy 21.5: Helmantica, taken by Hannibal in 220 BC. A Vettonian town; placed at its Salamanca site."),
    "caurium": ("castro", "attested", "Caurium (Coria) is a Roman-era name (Pliny, Ptolemy); its state in 147 BC is reconstruction."),
    "aravi": ("castro", "disputed", "Aravi, on the Alcántara bridge list (CIL II 760, AD 104-106). Name attested; position is interpretation."),
    "talori": ("castro", "disputed", "Talori, on the Alcántara bridge list (CIL II 760). Name attested; position is interpretation."),
    "colarni": ("castro", "disputed", "Colarni, on the Alcántara bridge list (CIL II 760). Name attested; position is interpretation."),
    "interannia": ("castro", "disputed", "Interannienses, on the Alcántara bridge list (CIL II 760). Name attested; position is interpretation."),
    "meidubriga": ("castro", "disputed", "Meidubrigenses, Alcántara bridge list and Pliny 4.118. Name attested; position is interpretation."),
    "castra_aestiva": ("fort", "fictional", "A Roman summer camp on the southern road; earth and timber."),
}
CONISTORGIS = ("Appian, Iberica 57-58: Conistorgis, town of the Conii, allied to Rome, taken by the Lusitanians under "
               "Caucaenus. Its real site is unknown and lay far to the south of this map; it is held at the southern edge "
               "only as a direction, not a location.")


def load():
    t = np.load(HERE / "r2h" / "terrain_1km.npz")
    return t["elevation"], t["drainage_km2"], t["woodland"], json.loads((HERE / "r2h" / "layout.json").read_text())


def terrain(E, A, wood):
    pad = np.pad(E, 1, mode="edge")
    stack = np.stack([pad[1 + dy:1 + dy + H, 1 + dx:1 + dx + W] for dx, dy in N8 + [(0, 0)]])
    relief = stack.max(0) - stack.min(0)
    rows = np.full((H, W), ".", dtype="<U1")
    rows[wood >= np.quantile(wood, 0.72)] = "f"
    rows[(relief > 140) | (E > 950)] = "h"
    rows[(relief > 330) | (E > 1550)] = "M"
    river = A >= BIG_RIVER_KM2
    # close diagonal-only steps so the river is a continuous barrier for 8-way movement
    for y in range(H - 1):
        for x in range(W - 1):
            if river[y, x] and river[y + 1, x + 1] and not river[y, x + 1] and not river[y + 1, x]:
                river[y, x + 1] = True
            if river[y, x + 1] and river[y + 1, x] and not river[y, x] and not river[y + 1, x + 1]:
                river[y, x] = True
    rows[river] = "~"
    return rows, E


def lay_roads(rows, L):
    for r in sorted(L["roads"], key=lambda r: r["kind"] != "track"):
        ch = "=" if r["kind"] == "roman_road" else ":"
        for cx, cy in r["cells"]:
            x, y = cx // 2, cy // 2
            if 0 <= x < W and 0 <= y < H and rows[y, x] != "~" and rows[y, x] != "=":
                rows[y, x] = ch


def lay_crossings(rows, L):
    """Each crossing opens the river cells within 1 km of it: bridge 'b', ferry and fords 'o'. Shallows stay hidden."""
    used = []
    for c in L["crossings"]:
        x, y = int(c["cell_km"][0]), int(c["cell_km"][1])
        if c["kind"] == "shallows":
            continue
        ch = "b" if c["kind"] == "bridge" else "o"
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if 0 <= x + dx < W and 0 <= y + dy < H and rows[y + dy, x + dx] == "~":
                    rows[y + dy, x + dx] = ch
        used.append(c["id"])
    return used


def reachable(rows, start, open_cells=()):
    seen = {start}
    q = deque([start])
    extra = set(open_cells)
    while q:
        x, y = q.popleft()
        for dx, dy in N8:
            n = (x + dx, y + dy)
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and (rows[n[1], n[0]] != "~" or n in extra):
                seen.add(n)
                q.append(n)
    return seen


def nearest_land(rows, x, y):
    for r in range(0, 12):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if max(abs(dx), abs(dy)) == r and 0 <= x + dx < W and 0 <= y + dy < H and rows[y + dy, x + dx] != "~":
                    return [x + dx, y + dy]
    raise ValueError(f"no land near {x},{y}")


def penhas_cell(E, rows, x, y):
    """Penhas Negras: rough refuge ground below the bare summit (1100-1500 m), nearest to the P1 spot."""
    best = None
    for dy in range(-14, 15):
        for dx in range(-14, 15):
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H and 1100 <= E[ny, nx] <= 1500 and rows[ny, nx] in "hM":
                d = dx * dx + dy * dy
                if best is None or d < best[0]:
                    best = (d, [nx, ny])
    return best[1]


def route_near(rows, home, want, radius, n=4):
    """A patrol beat: `n` cells of the wanted kinds around a home post, spaced around it, all on its side of the rivers."""
    hx, hy = home
    side = reachable(rows, (hx, hy))
    pts = [[hx, hy]]
    for k in range(n):
        ang = 2 * np.pi * k / n + 0.4
        best = None
        for r in range(radius // 2, radius + 1):
            x, y = int(hx + r * np.cos(ang)), int(hy + r * np.sin(ang))
            if (x, y) in side and rows[y, x] in want:
                best = [x, y]
                break
        if best is None:
            for r in range(radius, 2, -1):
                x, y = int(hx + r * np.cos(ang)), int(hy + r * np.sin(ang))
                if (x, y) in side:
                    best = [x, y]
                    break
        if best:
            pts.append(best)
    return pts


SPEED = {".": 1.0, "=": 1.25, ":": 1.1, "f": 0.65, "h": 0.6, "M": 0.35, "o": 0.5, "b": 1.2, "r": 0.6}
SHALLOWS_SPEED = 0.45   # world_rules terrain "shallows"


def travel_from(rows, src):
    """Hours-per-km cost of walking from a cell to every cell (8-way, the company's speeds; rivers block)."""
    import heapq
    dist = np.full((H, W), np.inf)
    dist[src[1], src[0]] = 0.0
    q = [(0.0, src[0], src[1])]
    while q:
        d, x, y = heapq.heappop(q)
        if d > dist[y, x]:
            continue
        for dx, dy in N8:
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H and rows[ny, nx] in SPEED:
                nd = d + (1.414 if dx and dy else 1.0) / SPEED[rows[ny, nx]]
                if nd < dist[ny, nx]:
                    dist[ny, nx] = nd
                    heapq.heappush(q, (nd, nx, ny))
    return dist


def pick_crossings(rows, A, sites, avoid, n=2, min_sep=45, min_open=25, max_ratio=0.6, edge=14):
    """Hidden shallows on the two large rivers: the river cells (modest flow, a riffle rather than a gorge) with land on both
    banks that most shorten the walk between pairs of native places. Returns [(cell, best pair, closed h, open h, pairs won)]."""
    native = [s for s in sites if s["kind"] not in ("fort", "depot", "camp")]
    dist = {s["id"]: travel_from(rows, s["cell"]) for s in native}
    open_x = [(x, y) for y in range(H) for x in range(W) if rows[y, x] in "ob"]
    w = 1.0 / SHALLOWS_SPEED
    cands = []
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            if rows[y, x] != "~" or A[y, x] < BIG_RIVER_KM2:
                continue
            if min(x, y, W - 1 - x, H - 1 - y) < edge:   # a headwater at the map edge is not a place anyone knows
                continue
            if any((x - ox) ** 2 + (y - oy) ** 2 < min_open ** 2 for ox, oy in open_x) or any((x - ax) ** 2 + (y - ay) ** 2 < 15 ** 2 for ax, ay in avoid):
                continue
            for a, b in (((x, y - 1), (x, y + 1)), ((x - 1, y), (x + 1, y))):
                if rows[a[1], a[0]] in SPEED and rows[b[1], b[0]] in SPEED:
                    cands.append(((x, y), a, b))
                    break
    best = []
    for c, a, b in cands:
        won, top = 0, None
        for s in native:
            for t in native:
                if s["id"] >= t["id"]:
                    continue
                ds, dt = dist[s["id"]], dist[t["id"]]
                closed = ds[t["cell"][1], t["cell"][0]]
                via = min(ds[a[1], a[0]] + w + dt[b[1], b[0]], ds[b[1], b[0]] + w + dt[a[1], a[0]])
                if np.isfinite(closed) and via <= max_ratio * closed and closed - via > 8:
                    won += 1
                    if top is None or closed - via > top[2]:
                        top = (s["id"] + " -> " + t["id"], closed, closed - via, via)
        if top:
            best.append((won * top[2], c, top, won))
    best.sort(reverse=True)
    out = []
    for half in (lambda y: y < H // 2, lambda y: y >= H // 2):   # one on each large river
        for _, c, top, won in best:
            if half(c[1]):
                out.append((list(c), top[0], round(top[1], 1), round(top[3], 1), won))
                break
    return out


def build():
    E, A, wood, L = load()
    rows, E = terrain(E, A, wood)
    lay_roads(rows, L)
    used = lay_crossings(rows, L)
    old = {s["id"]: s for s in json.loads((HERE / "r2h" / "v06_sites.json").read_text(encoding="utf-8"))}  # the 40 V0.6 places
    sites = []
    for s in L["sites"]:
        x, y = int(s["cell_km"][0]), int(s["cell_km"][1])
        if s["id"] == "penhas":
            x, y = penhas_cell(E, rows, x, y)
        cell = nearest_land(rows, x, y)
        if s["id"] in old:
            site = dict(old[s["id"]])
            site["cell"] = cell
            if s["id"] == "conistorgis":
                site["history"] = {"category": "disputed", "basis": CONISTORGIS}
        else:
            kind, cat, basis = NEW_SITES[s["id"]]
            site = {"id": s["id"], "kind": kind, "cell": cell, "name": s["name"], "history": {"category": cat, "basis": basis}}
        if site["kind"] == "refuge":
            rows[cell[1], cell[0]] = "r"
        sites.append(site)
    missing = set(old) - {s["id"] for s in sites}
    assert not missing, f"lost place ids: {missing}"
    at = {s["id"]: tuple(s["cell"]) for s in sites}
    routes = {
        "road_south": route_near(rows, at["fort_aquae"], "=", 14),
        "ford_watch": route_near(rows, at["fort_alta"], "=:", 12),
        "hill_sweep": route_near(rows, at["fort_aquae"], "h", 16),
        "river_watch": route_near(rows, at["castra_hiberna"], "=.", 14),
        "south_bank": route_near(rows, at["castra_ripae"], "=.", 14, n=5),
    }
    # hidden paths keep their ids and kinds: shallows are river cells that open once found; passes cross high ground
    river_cells = [(x, y) for y in range(H) for x in range(W) if rows[y, x] == "~"]

    def river_near(x, y):
        return list(min(river_cells, key=lambda c: (c[0] - x) ** 2 + (c[1] - y) ** 2))

    deep = river_near(at["cova_loba"][0], at["cova_loba"][1] - 6)
    found = pick_crossings(rows, A, sites, [tuple(deep)])
    assert len(found) == 2, "no strategic shallows found"
    for c, pair, closed, via, won in found:
        print(f"shallows at {c}: {pair} {closed} h -> {via} h, shortens {won} pairs")
    # the first is the shallows (rumoured upstream), the second the smugglers' ford
    def pass_from(site, dx, dy, k):
        x, y = at[site]
        return [nearest_land(rows, x + dx * i, y + dy * i) for i in range(1, k + 1)]
    hidden = [
        {"id": "shallows", "kind": "shallows", "cells": [found[0][0]]},
        {"id": "goat_pass", "kind": "pass", "cells": pass_from("lapa", 1, 1, 5)},
        {"id": "tribola", "kind": "track", "cells": pass_from("erisana", 1, -1, 7)},
        {"id": "herders_track", "kind": "pass", "cells": pass_from("penhas", -1, 1, 9)},
        {"id": "smugglers_ford", "kind": "shallows", "cells": [found[1][0]]},
        {"id": "gardunha_pass", "kind": "pass", "cells": pass_from("penha_alta", 1, 0, 7)},
        {"id": "deep_ford", "kind": "shallows", "cells": [river_near(at["cova_loba"][0], at["cova_loba"][1] - 6)]},
        {"id": "cork_track", "kind": "track", "cells": pass_from("azinhal", 1, 0, 8)},
    ]
    start = nearest_land(rows, at["vau"][0] - 3, at["vau"][1] + 2)   # as in V0.6: the company begins just outside Vau
    region = {
        "name": "Montes Hermínios",
        "about": "R2-H (P2A): 280x256 km on real elevation. Built by tools/build_region_r2h.py from tools/r2h/.",
        "width": W, "height": H, "km_per_cell": 1,
        "legend": {".": "plain", "=": "road", ":": "track", "f": "forest", "h": "hills", "M": "mountain",
                   "~": "river", "o": "ford", "b": "bridge", "r": "refuge"},
        "rows": ["".join(r) for r in rows], "sites": sites, "routes": routes, "company_start": start,
        "hidden_paths": hidden,
    }
    reach = reachable(rows, tuple(start))
    lost = [s["id"] for s in sites if tuple(s["cell"]) not in reach]
    return region, lost, used


def main():
    region, lost, used = build()
    print(f"{len(region['sites'])} places, crossings {used}, unreachable: {lost or 'none'}")
    if lost:
        sys.exit(1)
    if "--check" not in sys.argv:
        OUT.write_text(json.dumps(region, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
