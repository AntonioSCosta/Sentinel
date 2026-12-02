"""Period gear for the modular Republican kit (147 BC).

Nothing here generates anatomy: these are equipment shells that are fitted to
the imported base body by ray-casting it, then skinned to the shared rig.
"""

import math

import bpy
from mathutils import Vector

TAU = 2.0 * math.pi


def _mesh(name, verts, faces, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.materials.append(mat)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _loft(rings, close=True):
    verts, faces = [], []
    n = len(rings[0])
    for r in rings:
        verts.extend(r)
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n if close else min(i + 1, n - 1)
            faces.append((r * n + i, r * n + j, r * n + j + n, r * n + i + n))
    return verts, faces


def _solid(ob, t):
    m = ob.modifiers.new("Solidify", 'SOLIDIFY')
    m.thickness = t
    m.offset = 0.0
    m.use_rim = True


# --------------------------------------------------------------------------
# shoulder doubling
# --------------------------------------------------------------------------
def arm_radius(body, x, side, cy=0.065, cz=1.456):
    best = 0.05
    for k in range(16):
        a = TAU * k / 16
        d = Vector((0.0, math.cos(a), math.sin(a)))
        c = Vector((x, cy, cz))
        hit, loc, _, _ = body.ray_cast(c + d * 0.45, -d)
        if hit:
            best = max(best, (loc - c).length)
    return best


def shoulder_plate(name, side, arm, parts, mat):
    body = parts["body"]
    sgn = 1.0 if side == "l" else -1.0
    x0, x1 = 0.170 * sgn, 0.280 * sgn
    n = 18
    rings = []
    for s in range(6):
        x = x0 + (x1 - x0) * s / 5
        r = arm_radius(body, x, side) + 0.010
        pts = []
        for k in range(n + 1):
            # over the top of the arm only: -30deg .. 210deg
            a = math.radians(-5 + 190 * k / n)
            pts.append(Vector((x, 0.065 + math.cos(a) * r * 1.12, 1.456 + math.sin(a) * r * 1.05)))
        rings.append(pts)
    v, f = _loft(rings, close=False)
    ob = _mesh(name, v, f, mat)
    _solid(ob, 0.008)
    from build import bind  # local import: build imports gear
    bind(ob, arm, body)
    parts[name] = ob
    return ob


# --------------------------------------------------------------------------
# cingulum
# --------------------------------------------------------------------------
def belt(name, body, mat):
    n, z = 40, 0.985
    ys = []
    for d in (1.0, -1.0):
        hit, loc, _, _ = body.ray_cast(Vector((0.0, d * 1.0, z)), Vector((0.0, -d, 0.0)))
        if hit:
            ys.append(loc.y)
    cy = sum(ys) / len(ys) if len(ys) == 2 else 0.02
    rings = []
    for dz in (0.030, -0.030):
        pts = []
        for i in range(n):
            a = TAU * i / n
            d = Vector((math.cos(a), math.sin(a), 0.0))
            hit, loc, _, _ = body.ray_cast(Vector((0.0, cy, z + dz)) + d * 1.0, -d)
            r = (loc - Vector((0.0, cy, z + dz))).length + 0.030 if hit else 0.21
            pts.append(Vector((d.x * r, cy + d.y * r, z + dz)))
        rings.append(pts)
    v, f = _loft(rings)
    ob = _mesh(name, v, f, mat)
    _solid(ob, 0.010)
    # buckle
    bx, by, bz = 0.0, cy - 0.205, z
    cv = [Vector((bx + dx, by + dy, bz + dz)) for dx, dy, dz in (
        (-0.026, 0, -0.022), (0.026, 0, -0.022), (0.026, 0, 0.022), (-0.026, 0, 0.022))]
    v2 = [(p.x, p.y - 0.006, p.z) for p in cv] + [(p.x, p.y + 0.004, p.z) for p in cv]
    f2 = [(0, 1, 2, 3)[::-1], (4, 5, 6, 7), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    bk = _mesh(name + "_Buckle", v2, f2, mat, smooth=False)
    return [ob, bk]


# --------------------------------------------------------------------------
# Montefortino helmet
# --------------------------------------------------------------------------
def montefortino(name, arm, body, mat, crest=False):
    head = arm.matrix_world @ arm.data.bones["Head"].head_local
    cx, cy = head.x, head.y + 0.012

    def radius(z, ang):
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        c = Vector((cx, cy, z))
        hit, loc, _, _ = body.ray_cast(c + d * 0.6, -d)
        return (loc - c).length if hit else 0.09

    zs = [(1.694, 0.102), (1.716, 0.106), (1.740, 0.105), (1.762, 0.100),
          (1.782, 0.091), (1.800, 0.078), (1.815, 0.060), (1.828, 0.038)]
    n = 28
    rings = []
    for z, rr in zs:
        pts = []
        for k in range(n):
            a = TAU * k / n
            st = 1.0 + 0.05 * math.cos(a)          # slightly deeper than wide
            pts.append(Vector((cx + math.cos(a) * rr, cy + math.sin(a) * rr * st, z)))
        rings.append(pts)
    # close the dome
    rings.append([Vector((cx, cy, 1.842))] * n)
    v, f = _loft(rings)
    # pole cap faces
    base = (len(rings) - 2) * n
    top = (len(rings) - 1) * n
    for k in range(n):
        f.append((base + k, base + (k + 1) % n, top + k))
    ob = _mesh(name, v, f, mat)
    _solid(ob, 0.009)

    # brow band + neck guard + knob
    band_rings = []
    for z in (1.686, 1.704):
        pts = []
        for k in range(n):
            a = TAU * k / n
            r = 0.104
            pts.append(Vector((cx + math.cos(a) * r, cy + math.sin(a) * r, z)))
        band_rings.append(pts)
    bv, bf = _loft(band_rings)
    band = _mesh(name + "_Band", bv, bf, mat)
    _solid(band, 0.006)

    guard = []
    for t in range(4):
        pts = []
        for dz, dr in ((0.0, 0.020), (-0.055, 0.075)):
            pass
        guard.append(pts)
    # neck flare: a short skirt behind the bowl
    gv, gf = [], []
    steps = 12
    for s in range(3):
        r_add = 0.014 + 0.030 * s
        z_add = 1.698 - 0.024 * s
        pts = []
        for k in range(steps + 1):
            a = math.radians(20 + 140 * k / steps)  # back half
            r = 0.100 + r_add
            pts.append(Vector((cx + math.cos(a) * r, cy + math.sin(a) * r, z_add)))
        for p in pts:
            gv.append(p)
    for s in range(2):
        for k in range(steps):
            a0 = s * (steps + 1) + k
            gf.append((a0, a0 + 1, a0 + steps + 2, a0 + steps + 1))
    guard = _mesh(name + "_NeckGuard", gv, gf, mat)
    _solid(guard, 0.006)

    knob = _mesh(name + "_Knob",
                 [Vector((cx + math.cos(TAU * k / 10) * 0.022,
                          cy + math.sin(TAU * k / 10) * 0.022, 1.834)) for k in range(10)]
                 + [Vector((cx + math.cos(TAU * k / 10) * 0.012,
                            cy + math.sin(TAU * k / 10) * 0.012, 1.851)) for k in range(10)],
                 [(k, (k + 1) % 10, 10 + (k + 1) % 10, 10 + k) for k in range(10)], mat)

    out = [ob, band, guard, knob]
    if crest:
        fib = _mesh(name + "_Crest",
                    [Vector((cx + dx, cy + dy, cz)) for dx, dy, cz in (
                        (0, -0.075, 1.836), (0, 0.095, 1.842), (0, 0.075, 1.912),
                        (0, -0.055, 1.900))],
                    [(0, 1, 2, 3)], mat)
        _solid(fib, 0.030)
        out.append(fib)

    for part in out:
        from build import bind
        bind(part, arm, body)
    return ob


# --------------------------------------------------------------------------
# caligae
# --------------------------------------------------------------------------
def caligae(name, arm, mat):
    """Thin sole plus three straps per foot, following the foot bone."""
    parts = []
    for side, sgn in (("l", 1.0), ("r", -1.0)):
        fb = arm.matrix_world @ arm.data.bones[f"foot_{side}"].head_local
        cx, cy = fb.x, fb.y
        # sole outline: heel to toe (-Y forward)
        w, front, back = 0.052, 0.155, 0.075
        outline = []
        for k in range(24):
            a = TAU * k / 24
            x = math.cos(a) * w * (0.78 if math.sin(a) > 0 else 1.0)
            y = math.sin(a) * (front if math.sin(a) < 0 else back)
            outline.append(Vector((cx + x, cy - 0.045 + y, 0.006)))
        ring2 = [Vector((p.x, p.y, 0.026)) for p in outline]
        v, f = _loft([outline, ring2])
        v.append(Vector((cx, cy - 0.045, 0.030)))
        c = len(v) - 1
        for k in range(24):
            f.append((24 + k, 24 + (k + 1) % 24, c))
        sole = _mesh(f"{name}_{side}", v, f, mat)
        _solid(sole, 0.006)
        parts.append(sole)
        # straps
        for i, yy in enumerate((-0.035, -0.080, -0.125)):
            r = 0.050 - 0.004 * i
            cz = 0.030 + 0.012 * i
            n = 12
            a0 = [Vector((cx + math.cos(math.pi * k / (n - 1)) * r * 1.0,
                          cy - 0.045 + yy,
                          cz + math.sin(math.pi * k / (n - 1)) * (0.048 if i < 2 else 0.030)))
                  for k in range(n)]
            b0 = [Vector((p.x, p.y + 0.012, p.z * 1.0)) for p in a0]
            sv, sf = _loft([a0, b0], close=False)
            st = _mesh(f"{name}_Strap{i}_{side}", sv, sf, mat)
            _solid(st, 0.006)
            parts.append(st)
    return parts


# --------------------------------------------------------------------------
# scutum (oval, curved) + gladius
# --------------------------------------------------------------------------
def scutum(name, paint, bronze, scale=1.0):
    W, H, SAG, TH = 0.58 * scale, 1.02 * scale, 0.115 * scale, 0.014
    nu, nv = 26, 34
    hand = Vector((0.706, 0.065, 1.456))

    def panel(rw, rh, off, mat, sag_scale=1.0, smooth=True):
        """Oval disc of concentric elliptical rings, curved around Y."""
        verts = [Vector((hand.x, hand.y + off, hand.z))]
        faces = []
        rings = 10
        for j in range(1, rings + 1):
            t = j / rings
            for i in range(nu):
                a = TAU * i / nu
                x = math.cos(a) * rw * t
                z = math.sin(a) * rh * t
                y = -sag_scale * SAG * (x / W) ** 2
                verts.append(Vector((hand.x + x, hand.y + y + off, hand.z + z)))
        base = 1
        for i in range(nu):
            faces.append((0, base + i, base + (i + 1) % nu))
        for j in range(rings - 1):
            a0 = base + j * nu
            b0 = base + (j + 1) * nu
            for i in range(nu):
                faces.append((a0 + i, a0 + (i + 1) % nu, b0 + (i + 1) % nu, b0 + i))
        return _mesh(f"{name}_{mat.name}", verts, faces, mat, smooth)

    wood = bpy.data.materials.get("ShieldWood") or bpy.data.materials.new("ShieldWood")
    wood.use_nodes = True
    bs = wood.node_tree.nodes.get("Principled BSDF")
    if bs:
        bs.inputs["Base Color"].default_value = (0.22, 0.14, 0.08, 1)
        bs.inputs["Roughness"].default_value = 0.8

    back = panel(W / 2 + 0.012, H / 2 + 0.012, 0.010, wood, smooth=False)
    rim = panel(W / 2 + 0.006, H / 2 + 0.006, 0.000, bronze, smooth=False)
    face = panel(W / 2, H / 2, -0.012, paint)
    boss = _mesh(name + "_Boss",
                 [Vector((hand.x + math.cos(TAU * k / 16) * 0.075,
                          hand.y - 0.012 - 0.030,
                          hand.z + math.sin(TAU * k / 16) * 0.075)) for k in range(16)]
                 + [Vector((hand.x, hand.y - 0.012 - 0.075, hand.z))],
                 [(k, (k + 1) % 16, 16) for k in range(16)], bronze)
    grip = _mesh(name + "_Grip",
                 [Vector((hand.x - 0.09, hand.y + 0.030, hand.z - 0.018)),
                  Vector((hand.x + 0.09, hand.y + 0.030, hand.z - 0.018)),
                  Vector((hand.x + 0.09, hand.y + 0.030, hand.z + 0.018)),
                  Vector((hand.x - 0.09, hand.y + 0.030, hand.z + 0.018))],
                 [(0, 1, 2, 3)], wood, smooth=False)
    return [back, rim, face, boss, grip]


def gladius(name, bronze, leather):
    hand = Vector((-0.706, 0.065, 1.456))
    steel = bpy.data.materials.get("Steel") or bpy.data.materials.new("Steel")
    steel.use_nodes = True
    bs = steel.node_tree.nodes.get("Principled BSDF")
    if bs:
        bs.inputs["Base Color"].default_value = (0.62, 0.63, 0.66, 1)
        bs.inputs["Metallic"].default_value = 1.0
        bs.inputs["Roughness"].default_value = 0.35

    def box(nm, x0, x1, y0, y1, z0, z1, mat):
        v = [(hand.x + x0, hand.y + y0, hand.z + z0), (hand.x + x1, hand.y + y0, hand.z + z0),
             (hand.x + x1, hand.y + y1, hand.z + z0), (hand.x + x0, hand.y + y1, hand.z + z0),
             (hand.x + x0, hand.y + y0, hand.z + z1), (hand.x + x1, hand.y + y0, hand.z + z1),
             (hand.x + x1, hand.y + y1, hand.z + z1), (hand.x + x0, hand.y + y1, hand.z + z1)]
        f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        return _mesh(nm, [Vector(p) for p in v], f, mat, smooth=False)

    blade = box(name + "_Blade", -0.024, 0.024, -0.004, 0.004, -0.520, -0.055, steel)
    guard = box(name + "_Guard", -0.036, 0.036, -0.014, 0.014, -0.055, -0.030, bronze)
    grip = box(name + "_Grip", -0.017, 0.017, -0.015, 0.015, -0.030, 0.090, leather)
    pommel = box(name + "_Pommel", -0.030, 0.030, -0.022, 0.022, 0.090, 0.115, bronze)
    return [blade, guard, grip, pommel]
