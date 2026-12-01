"""Atlas for the soldier kit: one colour map, one normal map and one metallic/roughness map.

Three textures serve both soldiers, so the kit costs one material and keeps the same

low material budget as the roman-logistics kit. Patches are painted procedurally in

numpy (no scans, no third-party textures) so the source is reproducible from the repo.

Images are written by the build script (bpy saves JPEG); this module only fills arrays.

Conventions: rows run top to bottom as stored, sRGB colour, +Y normal maps, and an

ORM map (G = roughness, B = metalness) as glTF expects.
"""

import numpy as np

SIZE = 1024

# name: (px, py, size, metres covered by the patch width)
PATCHES = {
    "hide":     (0,   0,   256, 0.22),
    "wool":     (256, 0,   256, 0.20),
    "wool_red": (512, 0,   256, 0.20),
    "linen":    (768, 0,   256, 0.18),
    "bronze":   (0,   256, 256, 0.20),
    "iron":     (256, 256, 256, 0.18),
    "wood":     (512, 256, 256, 0.25),
    "sinew":    (768, 256, 256, 0.20),
    "caetra":   (0,   512, 512, 0.60),
    "scutum":   (512, 512, 512, 0.68),
}

# material response per patch: (roughness, metalness)
SURFACE = {
    "hide": (.93, 0.0), "wool": (.98, 0.0), "wool_red": (.98, 0.0), "linen": (.95, 0.0),
    "bronze": (.40, 0.85), "iron": (.45, 0.90), "wood": (.86, 0.0), "sinew": (.90, 0.0),
    "caetra": (.90, 0.0), "scutum": (.88, 0.0),
}


def uv_rect(name):
    """UV rectangle (u0, v0, u1, v1) of a patch, with v measured from the bottom."""
    px, py, s, metres = PATCHES[name]
    return (px / SIZE, 1.0 - (py + s) / SIZE, (px + s) / SIZE, 1.0 - py / SIZE, metres)


def _smooth(rng, n, cells):
    """A smooth field in [0, 1]: a coarse random grid stretched to n × n."""
    g = rng.random((cells + 1, cells + 1)).astype(np.float32)
    xs = np.linspace(0, cells, n, endpoint=False, dtype=np.float32)
    i0 = xs.astype(np.int32)
    fx = xs - i0
    fx = fx * fx * (3 - 2 * fx)
    rows = g[:, i0] * (1 - fx) + g[:, i0 + 1] * fx
    ys = np.linspace(0, cells, n, endpoint=False, dtype=np.float32)
    j0 = ys.astype(np.int32)
    fy = ys - j0
    fy = fy * fy * (3 - 2 * fy)
    return rows[j0] * (1 - fy[:, None]) + rows[j0 + 1] * fy[:, None]


def _fbm(rng, n, base=4, octaves=4):
    out = np.zeros((n, n), np.float32)
    amp, cells = 1.0, base
    for _ in range(octaves):
        out += _smooth(rng, n, cells) * amp
        amp *= .5
        cells *= 2
    out -= out.min()
    return out / max(1e-6, out.max())


def _weave(n, threads=26, tight=.5):
    """Warp and weft threads of a woven cloth, with roughly every other thread over."""
    a = np.arange(n, dtype=np.float32)
    u = np.sin(np.pi * a / n * threads * 2)[None, :]
    v = np.sin(np.pi * a / n * threads * 2)[:, None]
    over = (np.floor(a / n * threads * 2)[None, :] + np.floor(a / n * threads * 2)[:, None]) % 2
    return np.where(over > 0, u, v) * tight


def _grain(n, rng, strands=90):
    """Long streaks (grain, fibres, forge scale) running down the patch."""
    fine = rng.random((n // 8 + 2, strands + 2)).astype(np.float32)
    xs = np.linspace(0, strands, n, endpoint=False)
    i0 = xs.astype(np.int32)
    fx = xs - i0
    cols = fine[:, i0] * (1 - fx) + fine[:, i0 + 1] * fx
    ys = np.linspace(0, n // 8, n, endpoint=False)
    j0 = ys.astype(np.int32)
    fy = ys - j0
    out = cols[j0] * (1 - fy[:, None]) + cols[j0 + 1] * fy[:, None]
    return (out - out.min()) / max(1e-6, out.max() - out.min())


def _mix(a, b, t):
    return a + (b - a) * t[..., None]


class Atlas:
    """The three maps, painted patch by patch."""

    def __init__(self, seed=150147):
        self.rng = np.random.default_rng(seed)
        self.col = np.zeros((SIZE, SIZE, 3), np.float32)
        self.nrm = np.zeros((SIZE, SIZE, 3), np.float32)
        self.orm = np.zeros((SIZE, SIZE, 3), np.float32)
        self._paint()

    def _put(self, name, rgb, height, rough=None, metal=None):
        px, py, s, _ = PATCHES[name]
        r, m = SURFACE[name]
        self.col[py:py + s, px:px + s] = np.clip(rgb, 0, 1)
        # normals from the height field, slight relief rather than a hammered surface
        h = np.pad(height, 1, mode="edge")
        dx = (h[1:-1, 2:] - h[1:-1, :-2]) * 2.2
        dy = (h[2:, 1:-1] - h[:-2, 1:-1]) * 2.2
        nx, ny, nz = -dx, -dy, np.ones_like(dx)
        ln = np.sqrt(nx * nx + ny * ny + nz * nz)
        self.nrm[py:py + s, px:px + s] = np.stack([nx / ln * .5 + .5, ny / ln * .5 + .5, nz / ln * .5 + .5], -1)
        self.orm[py:py + s, px:px + s, 0] = 1.0
        self.orm[py:py + s, px:px + s, 1] = np.clip(rough if rough is not None else r, 0, 1)
        self.orm[py:py + s, px:px + s, 2] = np.clip(metal if metal is not None else m, 0, 1)

    # --- the patches -------------------------------------------------------
    def _paint(self):
        rng = self.rng
        # rawhide: mottled tan, creases and a few darker patches
        n = 256
        m = _fbm(rng, n, 3, 5)
        crease = _fbm(rng, n, 12, 3)
        base = np.array([.56, .46, .34], np.float32)
        dark = np.array([.40, .32, .23], np.float32)
        col = _mix(base, dark, np.clip(m * 1.1 - .2, 0, 1) * .8)
        col = _mix(col, np.array([.30, .24, .17], np.float32), np.clip(crease - .72, 0, 1) * 1.6)
        self._put("hide", col, m * .55 + crease * .45)

        # undyed wool: a woven, slightly felted brown-grey
        w = _weave(n, 30, .55)
        f = _fbm(rng, n, 6, 4)
        base = np.array([.44, .38, .31], np.float32)
        col = _mix(base, np.array([.34, .29, .23], np.float32), np.clip(f * 1.3 - .35, 0, 1))
        col = col * (1 + w[..., None] * .18)
        self._put("wool", col, _weave(n, 30, .9) * .5 + f * .5, rough=.98, metal=0)

        # madder-dyed wool, muted and uneven (a dye bath, not a poster red)
        w = _weave(n, 28, .55)
        f = _fbm(rng, n, 4, 4)
        red = np.array([.44, .15, .11], np.float32)
        dull = np.array([.33, .12, .10], np.float32)
        col = _mix(red, dull, np.clip(f * 1.2, 0, 1)) * (1 + w[..., None] * .16)
        self._put("wool_red", col, _weave(n, 28, .8) * .5 + f * .5, rough=.98, metal=0)

        # linen: pale, fine even weave
        w = _weave(n, 44, .45)
        f = _fbm(rng, n, 8, 3)
        base = np.array([.72, .68, .57], np.float32)
        col = _mix(base, np.array([.62, .58, .47], np.float32), f * .6) * (1 + w[..., None] * .14)
        self._put("linen", col, _weave(n, 44, .7) * .55 + f * .45, rough=.95, metal=0)

        # bronze: a warm, aged alloy with green patina in the hollows and hammer marks
        pat = _fbm(rng, n, 4, 5)
        ham = _smooth(rng, n, 9)
        bronze = np.array([.55, .40, .21], np.float32)
        patina = np.array([.27, .38, .30], np.float32)
        col = _mix(bronze, np.array([.42, .29, .15], np.float32), ham * .55)
        col = _mix(col, patina, np.clip(pat - .58, 0, 1) * 1.8)
        metal = np.clip(1.0 - np.clip(pat - .58, 0, 1) * 3.0, 0, 1) * .9
        rough = np.clip(.28 + ham * .18 + np.clip(pat - .58, 0, 1) * 1.6, 0, 1)
        self._put("bronze", col, pat * .6 + ham * .4, rough=rough, metal=metal)

        # iron: dark, hammered, with forge scale and a little rust
        pit = _fbm(rng, n, 7, 5)
        sc = _fbm(rng, n, 3, 4)
        iron = np.array([.26, .26, .28], np.float32)
        col = _mix(iron, np.array([.15, .14, .15], np.float32), np.clip(sc * 1.5 - .3, 0, 1))
        col = _mix(col, np.array([.36, .22, .15], np.float32), np.clip(pit - .80, 0, 1) * 2.2)
        self._put("iron", col, pit * .7 + sc * .3, rough=np.clip(.35 + pit * .3, 0, 1), metal=np.clip(1 - np.clip(pit - .8, 0, 1) * 3, 0, 1) * .85)

        # ash wood: long grain, a few knots, warm grey-brown
        g1 = _grain(n, rng, 60)
        g2 = _grain(n, rng, 14)
        wood = np.array([.52, .44, .33], np.float32)
        col = _mix(wood, np.array([.36, .29, .21], np.float32), g1 * .7)
        col = _mix(col, np.array([.28, .22, .16], np.float32), np.clip(g2 - .78, 0, 1) * 2.0)
        self._put("wood", col, g1 * .6 + np.clip(g2 - .78, 0, 1) * 1.4)

        # sinew and leather of a Lusitanian cap: pale, fibrous, stained
        fib = _grain(n, rng, 40)
        stain = _fbm(rng, n, 5, 4)
        col = _mix(np.array([.66, .58, .45], np.float32), np.array([.48, .41, .31], np.float32), fib * .7)
        col = _mix(col, np.array([.40, .33, .24], np.float32), np.clip(stain - .6, 0, 1) * 1.4)
        self._put("sinew", col, fib * .7 + stain * .3)

        self._caetra()
        self._scutum()

    def _caetra(self):
        """Lusitanian caetra face: hide with concentric ochre and madder bands and a spiral."""
        n = 512
        rng = self.rng
        yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n * 2 - 1
        r = np.sqrt(xx * xx + yy * yy)
        a = np.arctan2(yy, xx)
        grain = _fbm(rng, n, 5, 5)
        weave_l = _grain(n, rng, 70)
        hide = np.array([.55, .45, .32], np.float32)
        col = _mix(hide, np.array([.38, .31, .22], np.float32), grain * .8)
        ochre = np.array([.62, .45, .18], np.float32)
        madder = np.array([.38, .13, .11], np.float32)
        band = np.floor(r * 5.2) % 2
        col = _mix(col, np.where((band > 0)[..., None], madder, ochre), np.clip(1.0 - r, 0, 1) * .85)
        # a painted spiral in the middle: the arm of a running scroll
        spiral = np.sin(a * 1.0 + r * 9.0)
        col = _mix(col, np.array([.30, .11, .09], np.float32), (spiral > .75) * (r < .55) * .8)
        # edge darkening and wear down to the hide
        col = _mix(col, hide * .82, np.clip(r - .82, 0, 1) * 2.4)
        col = _mix(col, hide, np.clip(grain - .78, 0, 1) * 1.5)
        col = col * (1 + weave_l[..., None] * .06)
        self._put("caetra", col, grain * .7 + np.clip(1 - r, 0, 1) * .3)

    def _scutum(self):
        """Roman scutum face: painted red field, brass winged emblem and a laurel border."""
        n = 512
        rng = self.rng
        yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n * 2 - 1
        # the painted field sits inside the rim, so the outer band is the leather binding
        e = np.sqrt(xx * xx + yy * yy)
        wear = _fbm(rng, n, 6, 5)
        brush = _grain(n, rng, 120)
        red = np.array([.40, .14, .12], np.float32)
        deep = np.array([.28, .09, .08], np.float32)
        col = _mix(red, deep, np.clip(wear * 1.2 - .2, 0, 1) * .8)
        col = col * (1 + brush[..., None] * .07)
        brass = np.array([.66, .52, .24], np.float32)
        dark = np.array([.22, .16, .10], np.float32)
        # a vertical thunderbolt with two wings, in brass, high on the board
        bolt = (np.abs(xx) < .055 - np.abs(yy) * .02) & (np.abs(yy) < .40 - .10 * np.abs(xx) * 6)
        zig = (np.abs(xx + .02 * np.sign(yy)) < .05) & (np.abs(yy) < .38)
        wing = ((np.abs(yy - .10) < .16 - np.abs(xx) * .55) & (np.abs(xx) > .05) & (np.abs(xx) < .52)) | \
               ((np.abs(yy + .12) < .12 - np.abs(xx) * .45) & (np.abs(xx) > .05) & (np.abs(xx) < .44))
        laurel = ((np.abs(e - .78) < .022) & (np.sin(np.arctan2(yy, xx) * 16) > .3))
        for mask in (wing, bolt | zig, laurel):
            col = _mix(col, brass, mask * .9)
            col = _mix(col, dark, mask * (np.clip(wear - .6, 0, 1) * 1.2))
        # the binding itself: rawhide, darker, and the painted field's edge
        edge = np.clip(e - .90, 0, 1) * 4
        col = _mix(col, np.array([.50, .41, .29], np.float32), np.clip(edge, 0, 1))
        col = _mix(col, np.array([.30, .24, .17], np.float32), np.clip((np.abs(e - .91) < .012) * 1.0, 0, 1))
        # chipped paint along the rim and old scratches across the field
        chip = (np.clip(wear - .82, 0, 1) * 6) * (e > .55)
        col = _mix(col, np.array([.52, .42, .30], np.float32), np.clip(chip, 0, 1))
        self._put("scutum", col, wear * .6 + brush * .4)

    # --- writing -----------------------------------------------------------
    def arrays(self):
        """(colour sRGB 0-255 flipped for Blender, normal 0-255 flipped, ORM 0-255 flipped)."""
        def flip(a):
            return np.ascontiguousarray(a[::-1])
        col = flip(np.clip(self.col, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)
        nrm = flip(np.clip(self.nrm, 0, 1) * 255).astype(np.uint8)
        orm = flip(np.clip(self.orm, 0, 1) * 255).astype(np.uint8)
        return col, nrm, orm
