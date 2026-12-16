"""Shared terrain painting for the R2-H concept renders (numpy + PIL only)."""
import numpy as np, math, heapq
from PIL import Image, ImageDraw

def blur(a, r):
    """Separable box blur, three passes (close to a gaussian), edge-clamped. r in px."""
    r = max(1, int(r)); out = a.astype(np.float64)
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]; pad[axis] = (r + 1, r)
            p = np.pad(out, pad, mode='edge'); c = np.cumsum(p, axis=axis)
            hi = c.take(np.arange(2 * r + 1, p.shape[axis]), axis=axis)
            lo = c.take(np.arange(0, p.shape[axis] - 2 * r - 1), axis=axis)
            out = (hi - lo) / (2 * r + 1)
    return out

def noise(shape, cell, seed, octaves=4, gain=0.5):
    """Value-noise fBm in [0,1] via bicubic upscaling of random grids."""
    rng = np.random.default_rng(seed); h, w = shape; acc = np.zeros(shape); amp = 1.0; tot = 0
    for o in range(octaves):
        c = max(2, cell / (2 ** o))
        gh, gw = int(h / c) + 3, int(w / c) + 3
        g = Image.fromarray(rng.random((gh, gw)).astype(np.float32), 'F')
        big = np.asarray(g.resize((int(gw * c), int(gh * c)), Image.BICUBIC))[:h, :w]
        acc += amp * big; tot += amp; amp *= gain
    acc /= tot
    return np.clip((acc - acc.mean()) / (acc.std() * 4) + 0.5, 0, 1)

def ss(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t)

N8 = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]

def drainage(E, cell_km, inflows=(), seed=7, outlets='ws'):
    """Priority-flood fill on a lightly noised surface (meanders through flats) and D8 accumulation in km2.
    inflows: (y, x, km2) added at boundary cells for rivers entering from outside the window."""
    h, w = E.shape
    F = E.astype(np.float64) + noise(E.shape, 12, seed, 3) * 6.0
    seen = np.zeros((h, w), bool); pq = []
    edge = {'w': [(y, 0) for y in range(h)], 'e': [(y, w - 1) for y in range(h)],
            'n': [(0, x) for x in range(w)], 's': [(h - 1, x) for x in range(w)]}
    for side in outlets:
        for y, x in edge[side]:
            if not seen[y, x]: pq.append((F[y, x], y, x)); seen[y, x] = True
    heapq.heapify(pq); order = []
    R = -np.ones((h, w), np.int64)
    while pq:
        e, y, x = heapq.heappop(pq); order.append(y * w + x)
        for dy, dx in N8:
            yy, xx = y + dy, x + dx
            if 0 <= yy < h and 0 <= xx < w and not seen[yy, xx]:
                seen[yy, xx] = True; R[yy, xx] = y * w + x
                heapq.heappush(pq, (max(F[yy, xx], e), yy, xx))
    A = np.full(h * w, cell_km * cell_km)
    for y, x, km2 in inflows: A[y * w + x] += km2
    Rf = R.ravel()
    for i in reversed(order):
        r = Rf[i]
        if r >= 0: A[r] += A[i]
    return A.reshape(h, w), R

def lowest_edge(E, side, centre, span):
    """Lowest cell on a window edge near index `centre` (rows for east/west, cols for north/south)."""
    h, w = E.shape; lo, hi = max(0, centre - span), min((h if side in 'ew' else w), centre + span)
    if side == 'e': i = lo + int(np.argmin(E[lo:hi, w - 1])); return (i, w - 1)
    if side == 'w': i = lo + int(np.argmin(E[lo:hi, 0])); return (i, 0)
    if side == 'n': i = lo + int(np.argmin(E[0, lo:hi])); return (0, i)
    i = lo + int(np.argmin(E[h - 1, lo:hi])); return (h - 1, i)

def river_paths(A, R, thresh):
    """Polylines (list of [(y,x,acc)]) following receivers from every cell above `thresh` that has no upstream above it."""
    h, w = A.shape; Af = A.ravel(); Rf = R.ravel(); big = Af >= thresh
    has_up = np.zeros(h * w, bool)
    src = np.nonzero(big)[0]
    r = Rf[src]; ok = r >= 0; has_up[r[ok]] = True
    heads = src[~has_up[src]]
    heads = heads[np.argsort(-Af[heads])]  # irrelevant order; longest first below
    taken = np.zeros(h * w, bool); paths = []
    for hd in sorted(heads, key=lambda i: Af[i]):
        p = []; i = hd
        while i >= 0:
            p.append((i // w, i % w, Af[i]))
            if taken[i]: break
            taken[i] = True; i = Rf[i]
        if len(p) > 2: paths.append(p)
    return paths

def chaikin(pts, it=3):
    for _ in range(it):
        q = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            q.append(tuple(0.75 * np.array(a) + 0.25 * np.array(b)))
            q.append(tuple(0.25 * np.array(a) + 0.75 * np.array(b)))
        q.append(pts[-1]); pts = q
    return pts

def stamp_trees(img, ys, xs, radius, cols, shade_dir=(1, 1), shadow=0.55, hi=1.25):
    """Draw round canopies: shadow disc offset, body, top-left highlight. cols: (n,3) float colours."""
    h, w, _ = img.shape
    order = np.argsort(ys); ys, xs, cols = ys[order], xs[order], cols[order]
    r = radius; rr = int(math.ceil(r)) + 1
    offs = [(dy, dx) for dy in range(-rr, rr + 1) for dx in range(-rr, rr + 1) if dy * dy + dx * dx <= r * r + 0.5]
    sd = max(1, int(round(r * 0.6)))
    for dy, dx in offs:  # shadow
        y = ys + dy + sd; x = xs + dx + sd; m = (y >= 0) & (y < h) & (x >= 0) & (x < w)
        img[y[m], x[m]] *= shadow
    for dy, dx in offs:  # canopy with simple spherical shading
        y = ys + dy; x = xs + dx; m = (y >= 0) & (y < h) & (x >= 0) & (x < w)
        lit = 1.0 + 0.35 * (-(dy + dx) / (2 * r + 1e-6))
        img[y[m], x[m]] = cols[m] * lit
    if r >= 1.5:
        y = ys - int(r * 0.4); x = xs - int(r * 0.4); m = (y >= 0) & (y < h) & (x >= 0) & (x < w)
        img[y[m], x[m]] = np.clip(cols[m] * hi, 0, 1)
