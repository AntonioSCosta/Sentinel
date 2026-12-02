"""Small mesh primitives for the soldier kit (pure Python, no bpy).

Everything here is authored in glTF space: metres, +Y up, +Z front, and the

character's right is -X (the Quaternius body faces +Z). Coordinates are converted to

Blender space once, when the mesh is handed to bpy (see `to_blender` in soldiers_build.py).

A `Kit` collects faces for one mount bone and one part name; each face carries one UV

per corner, mapped into a patch of the shared atlas so texture scale stays in metres.
"""

import math


class Kit:
    """Faces for one object: vertices, polygons and one UV per face corner."""

    def __init__(self, name, mount):
        self.name = name
        self.mount = mount
        self.verts = []
        self.faces = []
        self.uvs = []          # one (u, v) per corner, in face order
        self.smooth = True
        self._tf = []          # stack of 4x4 transforms applied as points are added

    def push_tf(self, M):
        """Apply `M` (4x4, row-major nested lists) to everything added until `pop_tf`."""
        self._tf.append(M)

    def pop_tf(self):
        self._tf.pop()

    def _v(self, p):
        for M in reversed(self._tf):
            x = M[0][0] * p[0] + M[0][1] * p[1] + M[0][2] * p[2] + M[0][3]
            y = M[1][0] * p[0] + M[1][1] * p[1] + M[1][2] * p[2] + M[1][3]
            z = M[2][0] * p[0] + M[2][1] * p[1] + M[2][2] * p[2] + M[2][3]
            p = (x, y, z)
        self.verts.append((p[0], p[1], p[2]))
        return len(self.verts) - 1

    def face(self, pts, uvs, flip=False):
        idx = [self._v(p) for p in pts]
        if flip:
            idx.reverse()
            uvs = list(reversed(uvs))
        self.faces.append(idx)
        self.uvs.extend(uvs)

    def tri(self, pts, uvs, flip=False):
        self.face(pts, uvs, flip)

    def quad(self, pts, uvs, flip=False):
        self.face(pts, uvs, flip)

    def n_tris(self):
        return sum(len(f) - 2 for f in self.faces)


class Patch:
    """A rectangle of the atlas in UV space, with a texture scale in metres."""

    def __init__(self, u0, v0, u1, v1, metres=0.25):
        self.u0, self.v0, self.u1, self.v1 = u0, v0, u1, v1
        self.metres = metres       # metres of surface across the patch width

    def uv(self, a, b):
        """UV for planar coordinates a, b in metres, wrapped inside the patch."""
        du = (self.u1 - self.u0)
        dv = (self.v1 - self.v0)
        fa = (a / self.metres) % 1.0
        fb = (b / self.metres) % 1.0
        return (self.u0 + fa * du, self.v0 + fb * dv)


def lathe(kit, patch, profile, segs=24, centre=(0, 0, 0), close_top=False,
          arc=math.tau, start=0.0, a_scale=1.0, b_scale=1.0, flip=False):
    """Revolve a profile [(radius, y), ...] bottom to top about +Y.

    `a_scale`/`b_scale` squash the section into an ellipse (heads are deeper than wide).

    UVs run around by arc length and up the profile by its own length.
    """
    cx, cy, cz = centre
    rings = []
    arc_len = 0.0
    prev = None
    for r, y in profile:
        ring = []
        for s in range(segs):
            a = start + arc * s / segs
            x = cx + math.cos(a) * r * a_scale
            z = cz + math.sin(a) * r * b_scale
            ring.append((x, cy + y, z))
        rings.append(ring)
        if prev is not None:
            arc_len += abs(y - prev)
        prev = y
    # each ring gets its own v from the accumulated profile height
    vs, acc, prev = [], 0.0, None
    for r, y in profile:
        if prev is not None:
            acc += abs(y - prev)
        vs.append(acc)
        prev = y
    closed = abs(arc - math.tau) < 1e-6
    for j in range(len(rings) - 1):
        for s in range(segs):
            s2 = (s + 1) % segs
            if not closed and s == segs - 1:
                continue
            a0 = math.tau * s / segs * (arc / math.tau)
            a1 = math.tau * s2 / segs * (arc / math.tau)
            pts = [rings[j][s], rings[j][s2], rings[j + 1][s2], rings[j + 1][s]]
            uvs = [patch.uv(a0 * (profile[j][0] + profile[j + 1][0]) / 2, vs[j]),
                   patch.uv(a1 * (profile[j][0] + profile[j + 1][0]) / 2, vs[j]),
                   patch.uv(a1 * (profile[j][0] + profile[j + 1][0]) / 2, vs[j + 1]),
                   patch.uv(a0 * (profile[j][0] + profile[j + 1][0]) / 2, vs[j + 1])]
            kit.quad(pts, uvs, flip)
    if close_top and profile[-1][0] > 1e-4:
        top = [rings[-1][s] for s in range(segs)] if closed else rings[-1]
        apex = (cx, cy + profile[-1][1], cz)
        for s in range(len(top) - (0 if closed else 1)):
            s2 = (s + 1) % len(top)
            if not closed and s + 1 >= len(top):
                break
            a0 = math.tau * s / segs
            a1 = math.tau * (s + 1) / segs
            kit.tri([top[s], top[s2], apex],
                    [patch.uv(a0 * profile[-1][0], 0), patch.uv(a1 * profile[-1][0], 0),
                     patch.uv((a0 + a1) / 2 * profile[-1][0] * .5, profile[-1][0] * .5)], flip)
    return rings


def ellipse_disc(kit, patch, w, h, nu, nv, depth=0.0, bulge=0.0, sign=1.0, centre=(0, 0, 0),
                 rim_out=0.0, flip=False, curve=0.0):
    """A filled elliptical board in the XY plane, bowed in Z (a shield face).

    `depth` pushes the centre back (a concave face), `bulge` domes it forward and

    `rim_out` grows the outline so the edge can be rounded off by a binding.
    """
    cx, cy, cz = centre

    def snap(u, v):
        r = math.hypot(u, v)
        return (u / r, v / r) if r > 1.0 else (u, v)

    def pt(u, v, out=0.0):
        # u, v in -1..1 inside the ellipse; anything outside is pulled back onto its edge,
        # so the board is an ellipse and not a grid of squares with the corners cut off
        u, v = snap(u, v)
        x = u * (w / 2 + out)
        y = v * (h / 2 + out)
        r2 = min(1.0, u * u + v * v)
        z = cz + sign * (bulge * (1 - r2) - depth * (1 - r2)) + curve * x * x
        return (cx + x, cy + y, z)

    # polar rings: the outline of the board is the ellipse itself, not a staircase of grid cells
    def ring(theta, r, out=0.0):
        return pt(math.cos(theta) * r, math.sin(theta) * r, out)

    centre_pt = pt(0.0, 0.0, rim_out)
    for j in range(nv):
        r0, r1 = float(j) / nv, float(j + 1) / nv
        for i in range(nu):
            t0, t1 = math.tau * i / nu, math.tau * (i + 1) / nu
            if j == 0:
                pts = [centre_pt, ring(t1, r1, rim_out), ring(t0, r1, rim_out)]
            else:
                pts = [ring(t0, r0, rim_out), ring(t1, r0, rim_out), ring(t1, r1, rim_out), ring(t0, r1, rim_out)]
            uv = [patch.uv(p[0] - cx, p[1] - cy) for p in pts]
            # the rings run clockwise seen from +Z: reverse them so a face with flip=False looks at +Z
            kit.quad(pts[::-1], uv[::-1], flip)
    return centre_pt


def oval_band(kit, patch, w, h, nu, nv, z0=0.0, bend=0.0, out=0.0, centre=(0, 0, 0), flip=False):
    """The curved elliptical outline of a shield, as a strip of quads (a leather rim)."""
    cx, cy, cz = centre
    inner, outer = [], []
    for k in range(nu):
        a = math.tau * k / nu
        u, v = math.cos(a), math.sin(a)
        for dst, lst in ((0.0, inner), (out, outer)):
            x = u * (w / 2 + dst)
            y = v * (h / 2 + dst)
            z = cz + z0 + bend * (x * x)
            lst.append((cx + x, cy + y, z))
    for k in range(nu):
        k2 = (k + 1) % nu
        pts = [inner[k], inner[k2], outer[k2], outer[k]]
        uv = [patch.uv(0, 0), patch.uv(0.05, 0), patch.uv(0.05, out), patch.uv(0, out)]
        kit.quad(pts, uv, flip)


def tube(kit, patch, path, radius, segs=6, closed=False, flip=False, cap=False):
    """A round tube through `path` points (rims, straps, chinstraps)."""
    n = len(path)
    rings = []
    for i, p in enumerate(path):
        nxt = path[(i + 1) % n] if closed or i + 1 < n else path[i]
        prv = path[(i - 1) % n] if closed or i > 0 else path[i]
        tx, ty, tz = (nxt[0] - prv[0], nxt[1] - prv[1], nxt[2] - prv[2])
        tl = math.hypot(tx, ty, tz) or 1.0
        tx, ty, tz = tx / tl, ty / tl, tz / tl
        # any vector not parallel to the tangent
        ax, ay, az = (0, 1, 0) if abs(ty) < 0.9 else (1, 0, 0)
        ux, uy, uz = (ty * az - tz * ay, tz * ax - tx * az, tx * ay - ty * ax)
        ul = math.hypot(ux, uy, uz) or 1.0
        ux, uy, uz = ux / ul, uy / ul, uz / ul
        vx, vy, vz = (ty * uz - tz * uy, tz * ux - tx * uz, tx * uy - ty * ux)
        ring = []
        for s in range(segs):
            a = math.tau * s / segs
            ca, sa = math.cos(a) * radius, math.sin(a) * radius
            ring.append((p[0] + ux * ca + vx * sa, p[1] + uy * ca + vy * sa, p[2] + uz * ca + vz * sa))
        rings.append(ring)
    count = n if closed else n - 1
    for i in range(count):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for s in range(segs):
            s2 = (s + 1) % segs
            pts = [r0[s], r0[s2], r1[s2], r1[s]]
            u0 = math.tau * s / segs * radius
            u1 = math.tau * s2 / segs * radius
            uv = [patch.uv(u0, i * 0.05), patch.uv(u1, i * 0.05), patch.uv(u1, (i + 1) * 0.05), patch.uv(u0, (i + 1) * 0.05)]
            kit.quad(pts, uv, flip)
    if cap and not closed:
        for ring, p, in ((rings[0], path[0]), (rings[-1], path[-1])):
            for s in range(segs):
                s2 = (s + 1) % segs
                kit.tri([ring[s], ring[s2], p], [patch.uv(0, 0)] * 3, flip)
    return rings


def box(kit, patch, size, centre=(0, 0, 0), rot=(0, 0, 0)):
    """An axis-aligned (then rotated about X, Y, Z) box with metre-scaled UVs."""
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    rx, ry, rz = rot
    cxr, sxr = math.cos(rx), math.sin(rx)
    cyr, syr = math.cos(ry), math.sin(ry)
    czr, szr = math.cos(rz), math.sin(rz)

    def R(p):
        x, y, z = p
        y, z = y * cxr - z * sxr, y * sxr + z * cxr
        x, z = x * cyr + z * syr, -x * syr + z * cyr
        x, y = x * czr - y * szr, x * szr + y * czr
        return (x + centre[0], y + centre[1], z + centre[2])

    corners = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
               (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)]
    for f in faces:
        pts = [R(corners[i]) for i in f]
        # planar UVs from the face's own extents
        o = pts[0]
        ax = (pts[1][0] - o[0], pts[1][1] - o[1], pts[1][2] - o[2])
        ay = (pts[3][0] - o[0], pts[3][1] - o[1], pts[3][2] - o[2])
        al = math.sqrt(sum(v * v for v in ax)) or 1
        bl = math.sqrt(sum(v * v for v in ay)) or 1
        uv = []
        for k, p in enumerate(pts):
            du = ((p[0] - o[0]) * ax[0] + (p[1] - o[1]) * ax[1] + (p[2] - o[2]) * ax[2]) / al
            dv = ((p[0] - o[0]) * ay[0] + (p[1] - o[1]) * ay[1] + (p[2] - o[2]) * ay[2]) / bl
            uv.append(patch.uv(du, dv))
        kit.quad(pts, uv)


def plate(kit, patch, w, h, bend, thickness, centre=(0, 0, 0), rot=(0, 0, 0), nu=6, nv=4):
    """A curved rectangular plate (cheek guard, greave, shoulder strap) with a little thickness.

    The plate stands in the XZ plane facing +Z, bowed about the Y axis by `bend` (1/m).
    """
    cx, cy, cz = centre
    rx, ry, rz = rot

    def R(p):
        x, y, z = p
        y, z = y * math.cos(rx) - z * math.sin(rx), y * math.sin(rx) + z * math.cos(rx)
        x, z = x * math.cos(ry) + z * math.sin(ry), -x * math.sin(ry) + z * math.cos(ry)
        x, y = x * math.cos(rz) - y * math.sin(rz), x * math.sin(rz) + y * math.cos(rz)
        return (x + cx, y + cy, z + cz)

    for side in (1, -1):
        grid = []
        for j in range(nv + 1):
            row = []
            for i in range(nu + 1):
                x = -w / 2 + w * i / nu
                y = -h / 2 + h * j / nv
                z = -bend * x * x + side * thickness / 2
                row.append(R((x, y, z)))
            grid.append(row)
        for j in range(nv):
            for i in range(nu):
                pts = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
                uv = [patch.uv(i * w / nu, j * h / nv), patch.uv((i + 1) * w / nu, j * h / nv),
                      patch.uv((i + 1) * w / nu, (j + 1) * h / nv), patch.uv(i * w / nu, (j + 1) * h / nv)]
                kit.quad(pts, uv, side < 0)


def blade(kit, patch, outline, thickness, centre=(0, 0, 0), plane="xz", taper=1.0):
    """Extrude a 2D outline (x, y) into a blade of the given thickness.

    `plane` "xz" stands the outline up facing +Z (sword held upright, point +Y).
    """
    cx, cy, cz = centre

    def P(x, y, z):
        if plane == "xz":
            return (x + cx, y + cy, z + cz)
        return (x + cx, y + cy, z + cz)

    # outline must be given counter-clockwise; build both faces plus the edge strip
    n = len(outline)
    for sgn in (1, -1):
        pts = [P(x, y, sgn * thickness / 2) for (x, y) in outline]
        uv = [patch.uv(x, y) for (x, y) in outline]
        if sgn > 0:
            kit.face(pts, uv)
        else:
            kit.face(pts, uv, flip=True)
    for i in range(n):
        j = (i + 1) % n
        a = P(outline[i][0], outline[i][1], thickness / 2)
        b = P(outline[j][0], outline[j][1], thickness / 2)
        c = P(outline[j][0], outline[j][1], -thickness / 2)
        d = P(outline[i][0], outline[i][1], -thickness / 2)
        uv = [patch.uv(outline[i][0], outline[i][1]), patch.uv(outline[j][0], outline[j][1]),
              patch.uv(outline[j][0], outline[j][1]), patch.uv(outline[i][0], outline[i][1])]
        kit.quad([a, b, c, d], uv)


def feather(kit, patch, length, width, centre=(0, 0, 0), rot=(0, 0, 0), curve=0.25, segs=5):
    """A tapered feather/plume that reads from both sides (a thin bent blade)."""
    outline = []
    for i in range(segs + 1):
        t = i / segs
        outline.append((width * 0.5 * math.sin(math.pi * min(1.0, t * 1.15)) ** 0.7, t * length))
    for i in range(segs, -1, -1):
        t = i / segs
        outline.append((-width * 0.5 * math.sin(math.pi * min(1.0, t * 1.15)) ** 0.7, t * length))
    # bend the quill back a little along -Z
    bent = [(x, y) for (x, y) in outline]
    cx, cy, cz = centre
    rx, ry, rz = rot

    def R(x, y, z):
        # the curve is applied in the feather's own frame
        z = z - curve * (y / max(length, 1e-6)) ** 2 * length
        yy, zz = y * math.cos(rx) - z * math.sin(rx), y * math.sin(rx) + z * math.cos(rx)
        xx, zz = x * math.cos(ry) + zz * math.sin(ry), -x * math.sin(ry) + zz * math.cos(ry)
        xx, yy = xx * math.cos(rz) - yy * math.sin(rz), xx * math.sin(rz) + yy * math.cos(rz)
        return (xx + cx, yy + cy, zz + cz)

    for sgn in (1, -1):
        pts = [R(x, y, sgn * 0.0015) for (x, y) in bent]
        uv = [patch.uv(x, y) for (x, y) in bent]
        kit.face(pts, uv, flip=sgn < 0)
