"""Village buildings and yard pieces (V0.10a), modelled and rendered in Blender, then baked to the pack's pixels.
  blender -b --factory-startup -P tools/village_art/render.py -- OUT_DIR [name ...]     (then bake.py OUT_DIR)
Same view as assets/vau/hut.png: orthographic, facing south, light from the upper left. Units: about a metre.
Everything is seeded by name, so a rebuild gives the same picture.
"""
import bpy, math, random, sys
from mathutils import Vector, Matrix, noise

args = sys.argv[sys.argv.index("--") + 1:]
OUT, ONLY = args[0], args[1:]
PX_PER_UNIT = 20.0      # pixels of the final sprite per unit
SS = 6                  # supersampling, reduced by bake.py
rng = random.Random(1)
MATS = {}


def mat(rgb, emit=0.0):
    key = (tuple(round(c, 3) for c in rgb), emit)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    lin = [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in rgb]
    b.inputs["Base Color"].default_value = (*lin, 1)
    b.inputs["Roughness"].default_value = 1.0
    b.inputs["Specular IOR Level"].default_value = 0.1
    if emit:
        b.inputs["Emission Color"].default_value = (*lin, 1)
        b.inputs["Emission Strength"].default_value = emit
    MATS[key] = m
    return m


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


STONE = [hexc(h) for h in ("a8937a", "95836e", "b39c80", "877868", "ab8a68", "9c8b75", "8b7a68")]
THATCH = [hexc(h) for h in ("c18b44", "b5803c", "c9964e", "a87539", "bd8947", "a06e36")]
OLD_THATCH = [hexc(h) for h in ("a2834c", "967845", "ab8d57", "8a6f41", "9d8150", "82693f")]
WOOD = [hexc(h) for h in ("8a5a34", "7a4d2d", "9a6a3e", "6d452b")]
CHAR = [hexc(h) for h in ("2b2522", "38302b", "1f1b1a", "443a33")]
SOOT_STONE = [hexc(h) for h in ("6b635b", "5a534d", "746a5e", "4d4743")]


def quant(c, j=0.06):
    k = 1 + rng.choice((-1, -.5, 0, 0, .5, 1)) * j
    return tuple(min(1, max(0, v * k)) for v in c)


def add(me, loc=(0, 0, 0), rot=(0, 0, 0)):
    o = bpy.data.objects.new("o", me)
    o.location, o.rotation_euler = loc, rot
    bpy.context.collection.objects.link(o)
    return o


def block(loc, size, rot=(0, 0, 0), color=(.5, .5, .5), rough=0.12, emit=0.0, bevel=0.0):
    """A hewn block: a cube with its corners knocked about."""
    half = [s / 2 for s in size]
    vs = [tuple(sg * h * (1 - rng.random() * rough * 1.6) for sg, h in zip((a, b, c), half))
          for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
    me = bpy.data.meshes.new("b")
    me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    me.materials.append(mat(color, emit))
    o = add(me, loc, rot)
    if bevel:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments = bevel, 2
    return o


def lathe(profile, loc, color, seg=14, rot=(0, 0, 0)):
    vs = [(r * math.cos(math.tau * i / seg), r * math.sin(math.tau * i / seg), z) for r, z in profile for i in range(seg)]
    fs = [(j * seg + i, j * seg + (i + 1) % seg, (j + 1) * seg + (i + 1) % seg, (j + 1) * seg + i)
          for j in range(len(profile) - 1) for i in range(seg)]
    fs.append(tuple(range((len(profile) - 1) * seg, len(profile) * seg)))
    me = bpy.data.meshes.new("l")
    me.from_pydata(vs, [], fs)
    me.materials.append(mat(color))
    return add(me, loc, rot)


def pole(a, b, r, color, sides=7):
    a, b = Vector(a), Vector(b)
    d = b - a
    return lathe([(r, 0), (r * .85, d.length)], a, color, sides, d.to_track_quat("Z", "Y").to_euler())


def ball(loc, r, color, scale=(1, 1, 1), lumps=0.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=loc)
    o = bpy.context.object
    off = Vector((rng.random() * 9, rng.random() * 9, 3))
    for v in o.data.vertices:
        v.co *= 1 + lumps * noise.noise(v.co / r * 1.3 + off)
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    o.data.materials.append(mat(color))
    return o


def boulder(loc, r, color):
    return ball(loc, r, color, (1, 1, .7), .35)


def wall(points, height, thick=0.45, course=0.36, colors=STONE, gap=None, ragged=0.0):
    """Dry-stone wall along a polyline: broken bond, uneven courses, dark joints. gap(point, z) leaves an opening."""
    seg = [(Vector(points[i]), Vector(points[i + 1])) for i in range(len(points) - 1)]
    total = sum((b - a).length for a, b in seg)

    def at(s):
        for i, (a, b) in enumerate(seg):
            length = (b - a).length
            if s <= length or i == len(seg) - 1:
                return a.lerp(b, min(1, s / length)), math.atan2(b.y - a.y, b.x - a.x)
            s -= length

    z = 0.0
    while z < height - 0.05:
        h = course * rng.uniform(.82, 1.15)
        s = -rng.random() * 0.4
        while s < total:
            w = rng.uniform(.38, .86)
            m = s + w / 2
            if 0 <= m <= total:
                p, ang = at(m)
                top = height * (1 - ragged * (0.5 + noise.noise(Vector((p.x * 1.1, p.y * 1.1, 4.0)))))
                if z < top and not (gap and gap(p, z)):
                    block((p.x, p.y, z + h / 2), (w * .97, thick * rng.uniform(.92, 1.1), h * .95),
                          (rng.uniform(-.03, .03), rng.uniform(-.03, .03), ang + rng.uniform(-.05, .05)),
                          quant(rng.choice(colors), .07), .11, bevel=.07)
            s += w
        z += h
    n = max(4, int(total / .3))         # the dark heart of the wall, seen between the stones
    for i in range(n):
        p, ang = at(total * (i + .5) / n)
        if not (gap and gap(p, .2)):
            z2 = height * (1 - ragged) - .12
            block((p.x * .985, p.y * .985, z2 / 2), (total / n * 1.05, thick * .7, z2), (0, 0, ang), (.26, .23, .20), 0)


def ring(rx, ry, stretch=0.0, n=52):
    """A closed wall line, seam at the back. stretch pulls the two halves apart along x: a longer, round-ended house."""
    pts = []
    for i in range(n + 1):
        a = math.pi / 2 + math.tau * i / n
        x = rx * math.cos(a)
        pts.append((x + math.copysign(min(stretch, abs(x) * 2), x), ry * math.sin(a), 0))
    return pts


def straw(p, down, w, length, color, lift=0.0):
    q = down.normalized().to_track_quat("Y", "Z").to_euler()
    c = p + down.normalized() * length / 2 + Vector((0, 0, lift))
    block(c, (w, length, .07), (q.x + rng.uniform(-.05, .05), q.y + rng.uniform(-.12, .12), q.z + rng.uniform(-.06, .06)), color, .25)


def thatch(rx, ry, z0, z1, courses=4, colors=THATCH, burnt=None, ridge=0.0, cap=True):
    """Lapped courses of straw on a cone (ridge > 0: a hipped roof along x), eave a little uneven."""
    def top(a):
        return Vector((ridge * max(-1, min(1, math.cos(a) * 1.7)), 0, z1))

    def eave(a):
        wob = 1 + .035 * noise.noise(Vector((math.cos(a) * 1.5, math.sin(a) * 1.5, z0)))
        return Vector((rx * math.cos(a) * wob, ry * math.sin(a) * wob, z0 - .16 * noise.noise(Vector((math.cos(a) * 1.4, math.sin(a), 7)))))

    n = 48
    vs = [tuple(top(math.tau * i / n)) for i in range(n)] + [tuple(eave(math.tau * i / n)) for i in range(n)]
    me = bpy.data.meshes.new("t")
    me.from_pydata(vs, [], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n) if not (burnt and burnt(math.tau * i / n, .6))])
    me.materials.append(mat(tuple(v * .45 for v in colors[3])))
    add(me, (0, 0, -.06))
    for k in range(courses):
        for layer in range(2):
            t = 1 - (k + (.3 if layer else 0)) / courses       # where this lap ends: 1 = the eave
            length = 1.45 / courses
            m = int((math.tau * max(rx, ry) * max(t, .12) + ridge * 2) / .095)
            tone = rng.uniform(.95, 1.03)
            for i in range(m):
                a = math.tau * (i + rng.random() * .7) / m
                if burnt and burnt(a, t):
                    continue
                run = eave(a) - top(a)
                col = tuple(v * tone for v in quant(rng.choice(colors), .1))
                s0 = max(0, t - length)
                down = run + Vector((0, 0, .30 / max(length, .01) * .55))      # each lap kicks up at its foot, over the next
                straw(top(a) + run * s0, down, rng.uniform(.09, .15), run.length * (t - s0) * rng.uniform(.95, 1.05), col, .05 + .035 * layer)
    if cap:
        for i in range(16):
            a = math.tau * i / 16
            block((math.cos(a) * .1, math.sin(a) * .1, z1 + .22), (.09, .09, .55), (math.sin(a) * -.35, math.cos(a) * .35, 0), quant(colors[0], .1), .2)
        lathe([(.19, 0), (.21, .1), (.19, .18)], (0, 0, z1 + .08), WOOD[0])


def door(x, y, w, h, ang=0.0):
    R = Matrix.Rotation(ang, 3, "Z")

    def at(dx, dy, z):
        return Vector((x, y, 0)) + R @ Vector((dx, dy, z))
    block(at(0, .12, h / 2), (w, .3, h), (0, 0, ang), (.05, .05, .07), 0)
    for s in (-1, 1):
        z = 0
        while z < h - .05:
            hh = rng.uniform(.3, .46)
            block(at(s * (w / 2 + .15), -.06, z + hh / 2), (.34, .42, hh * .96), (0, 0, ang), quant(hexc("b5966f"), .08), .1, bevel=.06)
            z += hh
    block(at(0, -.1, h + .1), (w + .75, .4, .24), (0, 0, ang + .02), WOOD[2], .1)


def basket(loc, r=.3, h=.34, fill=None, rot=(0, 0, 0)):
    lathe([(r * .75, 0), (r * .98, h * .5), (r, h), (r * .82, h * .98), (r * .8, h * .7)], loc, quant(hexc("9a6b3a"), .08), rot=rot)
    if not any(rot):
        lathe([(r * 1.04, 0), (r * 1.06, .05), (r * .85, .05), (r * .8, -.1)], (loc[0], loc[1], loc[2] + h - .03), hexc("c1935a"))
        ball((loc[0], loc[1], loc[2] + h * .82), r * .8, fill or (.13, .1, .08), (1, 1, .5 if fill else .1))


def sack(loc, s=.36):
    ball((loc[0], loc[1], loc[2] + s * .85), s, quant(hexc("e0b877"), .06), (1, .8, 1.05), .1)
    block((loc[0], loc[1], loc[2] + s * 1.95), (.16, .14, .2), (0, 0, .4), hexc("c79a5e"), .3)


def jar(loc, s=.34, rot=(0, 0, 0)):
    lathe([(s * .45, 0), (s * .95, s * .7), (s, s * 1.2), (s * .55, s * 1.9), (s * .45, s * 2.1), (s * .62, s * 2.3), (s * .4, s * 2.2)], loc,
          quant(hexc("a9623a"), .08), rot=rot)


def grass(points, n=3):
    for x, y in points:
        for _ in range(n):
            h = rng.uniform(.14, .34)
            block((x + rng.uniform(-.25, .25), y + rng.uniform(-.1, .1), h / 2), (.06, .05, h), (rng.uniform(-.4, .4), rng.uniform(-.4, .4), rng.random() * 3),
                  quant(rng.choice([hexc("6f7d34"), hexc("57682d"), hexc("86903f")]), .1), .3)


def foot_stones(rx, ry, cy=0.0, n=9, colors=STONE, a0=1.02, a1=1.98, skip=None):
    for i in range(n):
        a = math.pi * (a0 + (a1 - a0) * (i + rng.random() * .6) / n)
        p = (rx * math.cos(a), cy + ry * math.sin(a))
        if skip and skip(p):
            continue
        if rng.random() < .55:
            boulder((p[0], p[1], .06), rng.uniform(.12, .3), quant(rng.choice(colors), .06))
        grass([p], 2)


# ───────────────────────── houses ─────────────────────────

def hut(rx, ry, h, rise, dx, colors=THATCH, courses=4, stretch=0.0, cap=True):
    """A roundhouse of the pack's kind. dx moves the door round the wall, so no two need face the same way."""
    s = dx / (rx + stretch)
    y = -ry * math.sqrt(max(0, 1 - s * s)) if not stretch else -ry * .97
    wall(ring(rx, ry, stretch), h, gap=lambda q, z: abs(q.x - dx) < .56 and q.y < 0 and z < 1.45)
    door(dx, y, .82, 1.4, math.asin(s) * .8 if not stretch else 0)
    thatch(rx + stretch + .62, ry + .62, h - .12, h + rise, courses, colors, ridge=stretch * 1.25, cap=cap)
    foot_stones(rx + stretch + .25, ry + .25, skip=lambda q: abs(q[0] - dx) < .7)


def hut_a():
    hut(2.35, 2.2, 1.75, 2.75, .35)


def hut_b():     # an older, longer house, its door to the west
    hut(1.85, 1.9, 1.6, 2.1, -1.1, OLD_THATCH, 3, .8, False)
    for i in range(24):      # the ridge, bundled and darker with age
        block((-1.0 + i * .087, 0, 3.74), (.13, .42, .13), (rng.uniform(-.1, .1), 0, 0), quant(rng.choice(OLD_THATCH), .1), .2)


def hut_c():     # a small house with a lean-to of poles and straw over its work place
    hut(1.95, 1.9, 1.65, 2.45, .8, THATCH[1:] + OLD_THATCH[:2], 4)
    for x in (-3.05, -2.0):
        pole((x, -2.3, 0), (x + .04, -2.25, 1.2), .07, WOOD[1])
    for i in range(14):
        straw(Vector((-3.2 + i * .1, -.85, 1.7)), Vector((0, -1.6, -.5)), .15, 1.65, quant(rng.choice(OLD_THATCH), .1))
    basket((-2.3, -2.5, 0), .26, .3, hexc("c9b27c"))
    jar((-2.9, -2.45, 0), .22)


def chief():     # the largest house, with the walled forecourt of the northwest's castro houses
    r = 2.9
    wall(ring(r, r * .94, n=60), 1.95, thick=.5, gap=lambda q, z: abs(q.x) < .66 and q.y < 0 and z < 1.65)
    door(0, -r * .94, .98, 1.6)
    thatch(r + .7, r * .94 + .7, 1.85, 5.0, 5, THATCH)
    for s, e in ((-1, 1.5), (1, 1.2)):
        wall([(s * 1.95, -2.5, 0), (s * 2.05, -3.4, 0), (s * e, -4.2, 0)], .62, thick=.42, course=.3)
    block((-1.28, -4.3, .55), (.42, .34, 1.1), (0, 0, .1), hexc("a89a86"), .16)
    block((1.0, -4.27, .48), (.4, .32, .96), (0, .05, -.1), hexc("9b8f7e"), .18)
    block((1.5, -3.2, .3), (.95, .36, .12), (0, 0, -.25), WOOD[2], .06)       # a bench
    for x in (1.2, 1.8):
        block((x, -3.2, .13), (.12, .3, .26), (0, 0, -.25), WOOD[3], 0)
    jar((-1.55, -3.2, 0), .27)
    foot_stones(r + .3, r * .94 + .3, n=11, skip=lambda q: abs(q[0]) < 2.2)


def hut_burnt():
    wall(ring(2.3, 2.15), 1.6, colors=SOOT_STONE, ragged=.55, gap=lambda q, z: abs(q.x - .35) < .55 and q.y < 0)
    lathe([(2.1, 0), (2.1, .06)], (0, 0, 0), (.12, .11, .1), 24)
    for i in range(9):       # charred rafters fallen in from the ring
        a = math.tau * i / 9 + rng.uniform(-.2, .2)
        e = rng.uniform(.0, .9)
        pole((2.15 * math.cos(a), 2.0 * math.sin(a), 1.1), (e * math.cos(a + 2), e * math.sin(a + 2) + .2, rng.uniform(.7, 2.0)), .085, rng.choice(CHAR))
    for i in range(12):
        a, d = rng.random() * 6.28, rng.uniform(.2, 1.5)
        straw(Vector((d * math.cos(a), d * math.sin(a), .3)), Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), -.1)), .3, rng.uniform(.5, 1.0), rng.choice(CHAR + [hexc("5a4a38")]))
    for i in range(9):
        a = math.pi * rng.uniform(1.05, 1.95)
        boulder((2.75 * math.cos(a), 2.6 * math.sin(a), .08), rng.uniform(.13, .32), quant(rng.choice(SOOT_STONE), .08))


# ───────────────────────── the forge ─────────────────────────

def forge(state):
    """An open-fronted smithy: a horseshoe of dry stone, straw over its back half, hearth, anvil, tools, charcoal."""
    burnt = state == "burnt"
    st = SOOT_STONE if burnt else STONE
    wall([(-2.95, -1.3, 0), (-3.05, -.2, 0), (-2.75, .95, 0), (-1.8, 1.6, 0), (0, 1.75, 0), (1.8, 1.6, 0), (2.7, .95, 0), (2.95, .1, 0)],
         1.75, thick=.48, colors=st, ragged=.35 if burnt else 0)
    hx, hy = -1.35, -.35        # the hearth: breast high, soot-black, left of the opening
    wall([(hx - .8, hy + .6, 0), (hx - .8, hy - .5, 0), (hx + .8, hy - .5, 0), (hx + .8, hy + .6, 0)], .8, thick=.38, course=.27, colors=SOOT_STONE)
    block((hx, hy + .1, .64), (1.4, 1.1, .12), (0, 0, 0), (.1, .09, .09), 0)
    for i in range(44):
        x, y = hx + rng.uniform(-.6, .6), hy + rng.uniform(-.3, .55)
        hot = state == "lit" and rng.random() < .95 - abs(x - hx) * 1.3
        c = rng.choice([hexc("d8571c"), hexc("ef8a2c"), hexc("a8300f"), hexc("c4431a")]) if hot else rng.choice(CHAR)
        block((x, y, .76 + rng.random() * .14), (.2, .2, .17), (rng.random(), rng.random(), rng.random()), c, .3, .55 if hot else 0)
    if state == "lit":
        light = bpy.data.lights.new("fire", "POINT")
        light.energy, light.color, light.shadow_soft_size = 45, (1, .42, .12), .3
        o = bpy.data.objects.new("fire", light)
        o.location = (hx, hy, 1.45)
        bpy.context.collection.objects.link(o)
    if not burnt:
        for x in (-2.8, .15, 2.85):
            pole((x, .1, 0 if abs(x) < 1 else 1.4), (x, .1, 2.62), .11, WOOD[1])
        pole((-3.2, .08, 2.6), (3.2, .1, 2.63), .1, WOOD[2])
        before = set(bpy.context.collection.objects)
        thatch(3.75, 1.75, 2.62, 4.0, 4, OLD_THATCH + THATCH[:2], ridge=2.5, cap=False)
        for i in range(37):
            block((-2.55 + i * .14, 0, 4.12), (.15, .46, .13), (rng.uniform(-.1, .1), 0, 0), quant(rng.choice(OLD_THATCH), .1), .2)
        for o in set(bpy.context.collection.objects) - before:
            o.location.y += 1.2
    else:
        pole((.15, .45, 0), (.2, .5, 1.5), .11, CHAR[1])
        pole((-2.85, .4, 1.2), (-2.8, .5, 2.3), .1, CHAR[0])
        for i in range(6):
            x = -2.4 + i * .95
            pole((x, 1.5, 1.4), (x + rng.uniform(-.7, .7), -.6 + rng.random() * .8, rng.uniform(.15, 1.5)), .075, rng.choice(CHAR))
    ax, ay = 1.0, -1.55         # the anvil on its stump, front and centre
    iron = (.33, .36, .40)
    lathe([(.36, 0), (.33, .5)], (ax, ay, 0), WOOD[2], 10)
    block((ax, ay, .6), (.3, .24, .2), (0, 0, 0), iron, .05)
    block((ax, ay, .79), (.8, .36, .18), (0, 0, .04), (.5, .54, .58), .05)
    lathe([(.13, 0), (.02, .36)], (ax + .38, ay, .79), (.45, .49, .53), 8, (0, math.pi / 2, 0))
    if not burnt:
        pole((ax - .3, ay - .05, .95), (ax + .24, ay + .02, .95), .04, WOOD[0])
        block((ax - .3, ay - .05, .97), (.17, .26, .15), (0, 0, .1), (.38, .41, .46), .05)
        pole((.9, 1.45, 1.75), (2.4, 1.2, 1.75), .05, WOOD[3])       # tools on a rail across the right of the opening
        for i, (length, c) in enumerate(((.62, .5), (.8, .42), (.5, .55), (.72, .45))):
            x = 1.05 + i * .36
            pole((x, 1.33 - i * .07, 1.74), (x, 1.28 - i * .07, 1.74 - length), .045, WOOD[2])
            block((x, 1.24 - i * .07, 1.74 - length), (.24, .1, .15), (0, 0, 0), (c, c + .03, c + .07), .1)
    block((2.25, -.65, .24), (.95, .5, .48), (0, 0, -.12), WOOD[1], .06)     # quenching trough
    block((2.25, -.65, .49), (.76, .32, .04), (0, 0, -.12), (.2, .32, .38), 0)
    for i in range(46):                                                     # charcoal
        a, d = rng.random() * 6.28, rng.random() ** .6 * .7
        boulder((-2.75 + d * math.cos(a), -2.0 + d * .7 * math.sin(a), .1 + (.7 - d) * .6), rng.uniform(.09, .17), rng.choice(CHAR))
    for i in range(6 if not burnt else 2):
        x, z = -1.7 + (i % 3) * .21 + (i // 3) * .1, .11 + .19 * (i // 3)
        pole((x, -2.35, z), (x + .12, -1.7, z), .1, quant(WOOD[i % 4], .1))
    foot_stones(3.25, 1.6, -.5, 5, st, .95, 1.15)
    foot_stones(3.25, 1.6, -.5, 4, st, 1.85, 2.05)


# ───────────────────────── the granary ─────────────────────────

def granary(state):
    """A raised store: stone piers with rat-slabs, plank walls, a deep straw roof, granite steps to an open door."""
    burnt = state == "burnt"
    wood = CHAR if burnt else WOOD
    st = SOOT_STONE if burnt else STONE
    hx, hy, fz = 2.75, 1.35, .85
    block((0, .2, .3), (5.0, 1.9, .6), (0, 0, 0), (.09, .08, .08), 0)
    for x in (-2.45, -1.25, 0, 1.25, 2.45):
        for y in (-1.2, 1.1):
            block((x, y, .3), (.42, .42, .6), (0, 0, rng.uniform(-.1, .1)), quant(rng.choice(st), .06), .14)
            block((x, y, .66), (.68, .6, .14), (0, 0, rng.uniform(-.1, .1)), quant(rng.choice(st), .05), .1)
    block((0, 0, fz), (hx * 2 + .3, hy * 2 + .25, .16), (0, 0, 0), wood[1], .02)
    planks = CHAR if burnt else [hexc("9b7148"), hexc("8a6340"), hexc("a77d51"), hexc("7d5838")]
    for i in range(25):
        x = -hx + .1 + i * (hx * 2 - .2) / 24
        j = rng.uniform(.25, .75)
        if abs(x - .55) < .52:
            continue
        h = 1.45 * (j if burnt and noise.noise(Vector((x * .8, 2, 5))) > -.05 else 1)
        block((x, -hy, fz + h / 2 + .05), (.235, .12, h), (0, rng.uniform(-.015, .015), 0), quant(planks[i % 4], .1), .04)
    for x in (-hx, -1.0, -.05, 1.15, hx):
        pole((x, -hy - .1, fz), (x, -hy - .1, fz + 1.55), .1, wood[3])
    for s in (-1, 1):
        block((s * hx, 0, fz + .75), (.14, hy * 2, 1.45), (0, 0, 0), wood[1], .02)
    block((0, hy, fz + .75), (hx * 2, .14, 1.45), (0, 0, 0), wood[1], .02)
    block((.55, .1, fz + .6), (1.15, .1, 1.2), (0, 0, 0), (.09, .075, .06), 0)
    if state == "full":
        sack((.3, -1.1, fz + .08), .3)
        sack((.84, -1.05, fz + .08), .29)
        sack((.56, -.85, fz + .5), .28)
    elif state == "half":
        sack((.82, -.95, fz + .08), .28)
    for i, z in enumerate((.2, .42, .66)):      # three slabs of granite
        block((.55, -2.3 + i * .32, z - .1), (1.25 - i * .06, .42, .22), (0, 0, rng.uniform(-.04, .04)), quant(st[2 - i], .05), .1)
    if burnt:
        for i in range(9):
            if i not in (3, 6):
                x = -2.7 + i * .68
                pole((x, -hy - .2, fz + 1.2), (x + rng.uniform(-.1, .1), .1, fz + rng.uniform(2.0, 2.7)), .07, rng.choice(CHAR))
        pole((-2.6, .1, fz + 2.6), (.6, .05, fz + 2.3), .09, CHAR[0])
        thatch(hx + .5, hy + .7, fz + 1.45, fz + 3.0, 4, [hexc("5a4a38"), hexc("4a3d30"), hexc("6b5840"), hexc("2b2522")],
               lambda a, t: math.cos(a) > -.5 + .5 * noise.noise(Vector((t * 5, a * 3, 1))), 1.6, False)
        for i in range(10):
            straw(Vector((rng.uniform(-3, 3), rng.uniform(-2.5, -1.8), .06)), Vector((rng.uniform(-1, 1), rng.uniform(-.4, .4), 0)), .2, rng.uniform(.4, .9), rng.choice(CHAR))
    else:
        rail = fz + .73
        pole((-hx - .15, -hy - .12, rail), (-.1, -hy - .13, rail), .05, WOOD[2])
        for i in range(4):       # the door leaf, open against the wall
            block((1.32 + i * .21, -hy - .24 - i * .02, fz + .62), (.2, .07, 1.1), (0, 0, -.06), quant(hexc("6f4a2c"), .1), .04)
        for z in (.35, .9):
            block((1.63, -hy - .3, fz + z), (.86, .05, .1), (0, 0, -.06), WOOD[3], .02)
        thatch(hx + .55, hy + .72, fz + 1.5, fz + 3.1, 4, THATCH + OLD_THATCH[:2], ridge=1.7, cap=False)
        for i in range(27):
            block((-1.75 + i * .137, 0, fz + 3.2), (.15, .5, .13), (rng.uniform(-.1, .1), 0, 0), quant(rng.choice(THATCH), .1), .2)
        for x in (-1.3, -.2, .95):
            pole((x - .25, -.5, fz + 2.95), (x + .05, .1, fz + 3.4), .035, WOOD[3])
    grain = hexc("d8b566")
    if state == "full":
        for x, y, r in ((-2.35, -2.0, .38), (-1.55, -2.15, .33), (-2.0, -2.65, .3), (-1.0, -2.5, .27)):
            basket((x, y, 0), r, .4, grain)
        jar((2.2, -2.0, 0), .36)
        jar((2.85, -1.95, 0), .3)
        sack((1.75, -2.5, 0), .3)
    elif state == "half":
        basket((-2.3, -2.05, 0), .34, .38, grain)
        basket((-1.6, -2.3, 0), .28, .34)
        jar((2.4, -2.0, 0), .34)
    elif state == "low":
        basket((-2.2, -2.1, 0), .32, .36)
        basket((-1.35, -2.3, .27), .28, .4, rot=(math.pi / 2 - .2, 0, .7))
        jar((2.3, -2.2, .3), .3, (math.pi / 2, 0, -1.0))
    foot_stones(3.1, 1.75, -.2, 9, st, skip=lambda q: abs(q[0] - .55) < .9)


# ───────────────────────── yard pieces ─────────────────────────

def quern():
    lathe([(.52, 0), (.55, .2), (.5, .26)], (0, 0, 0), hexc("948978"))
    lathe([(.4, 0), (.42, .16), (.3, .24), (.1, .2)], (0, 0, .27), hexc("a99d89"))
    pole((.28, -.1, .45), (.3, -.1, .8), .05, WOOD[2])
    basket((.9, -.15, 0), .27, .28, hexc("dcc489"))
    grass([(-.6, -.2)], 3)


def chopping():
    lathe([(.42, 0), (.38, .5)], (0, 0, 0), WOOD[1], 10)
    lathe([(.36, 0), (.36, .02)], (0, 0, .5), hexc("c79a62"), 10)
    pole((.02, 0, .55), (.6, -.1, 1.1), .045, WOOD[2])
    block((.02, 0, .6), (.12, .3, .22), (0, .7, 0), (.5, .54, .58), .06)
    for i in range(6):
        x, z = -1.0 + (i % 3) * .2, .09 + .16 * (i // 3)
        pole((x, -.35, z), (x + .1, .25, z), .09, quant(WOOD[i % 4], .1))
    for i in range(5):
        block((rng.uniform(-.2, .7), rng.uniform(-.6, -.35), .03), (.16, .07, .04), (0, 0, rng.random() * 3), hexc("d2a56c"), .2)


def rack():      # hides and cloth drying on a pole
    for x in (-1.05, 1.05):
        pole((x - .16, .1, 0), (x + .05, 0, 1.5), .055, WOOD[1])
        pole((x + .2, -.1, 0), (x - .03, 0, 1.5), .055, WOOD[3])
    pole((-1.3, 0, 1.4), (1.3, 0, 1.44), .05, WOOD[2])
    for x, w, length, c in ((-.62, .55, .85, "a08560"), (.02, .5, .7, "c9bb98"), (.62, .6, .95, "7c5638")):
        for i in range(5):
            block((x - w / 2 + (i + .5) * w / 5, -.05 - .02 * (i % 2), 1.4 - length * rng.uniform(.46, .52)), (w / 5 * 1.08, .05, length), (.03, 0, 0), quant(hexc(c), .07), .05)


def trough():
    block((0, 0, .24), (1.7, .56, .46), (0, 0, .05), WOOD[1], .07)
    block((0, 0, .47), (1.45, .34, .05), (0, 0, .05), hexc("5d7a78"), 0)
    grass([(-.9, -.2), (.9, -.1), (.2, -.35)], 3)


def fence(seed):
    """Split rails between leaning stakes; each seed is a differently mended length."""
    xs = [-1.0 + i * .66 + rng.uniform(-.07, .07) for i in range(4)]
    for x in xs:
        pole((x, 0, 0), (x + rng.uniform(-.09, .09), rng.uniform(-.05, .05), rng.uniform(.62, .92)), .065, quant(WOOD[seed], .1))
    for z in (.3, .58):
        if seed == 2 and z > .5:
            pole((-1.15, -.05, z), (.1, -.05, z - .02), .048, WOOD[2])
            pole((0, -.06, .1), (1.1, -.06, z - .1), .048, WOOD[0])
        else:
            pole((-1.18, -.05, z + rng.uniform(-.06, .06)), (1.18, -.05, z + rng.uniform(-.06, .06)), .05, quant(WOOD[2], .1))
    grass([(xs[0], -.1), (xs[2], -.1)], 2)


def fence_side():        # the same rails, running away from the viewer
    ys = [-1.1 + i * .75 for i in range(4)]
    for y in ys:
        pole((rng.uniform(-.04, .04), y, 0), (rng.uniform(-.09, .09), y, rng.uniform(.62, .9)), .065, quant(WOOD[1], .1))
    for z in (.3, .58):
        pole((-.05, -1.2, z), (-.05, 1.25, z + rng.uniform(-.05, .05)), .05, quant(WOOD[2], .1))
    grass([(0, -1.1), (0, .4)], 2)


def bench(seed):         # a split log to sit on, bark side down
    a = (.12, -.3)[seed]
    d = Vector((math.cos(a), math.sin(a), 0))
    pole(d * -.85 + Vector((0, 0, .2)), d * .85 + Vector((0, 0, .2)), .2, WOOD[1], 9)
    block((0, 0, .36), (1.6, .3, .06), (0, 0, a), hexc("a97c4d"), .06)
    grass([(-.8, -.2), (.7, -.2)], 2)


def hearth_cold():
    for i in range(11):
        a = math.tau * i / 11 + rng.uniform(-.1, .1)
        boulder((.62 * math.cos(a), .55 * math.sin(a), .08), rng.uniform(.13, .19), quant(rng.choice(SOOT_STONE + STONE[:2]), .08))
    lathe([(.5, 0), (.4, .05)], (0, 0, 0), (.30, .28, .26), 12)
    for i in range(5):
        a = rng.random() * 6.28
        pole((.3 * math.cos(a), .3 * math.sin(a), .08), (-.2 * math.cos(a), -.2 * math.sin(a), .14), .05, rng.choice(CHAR))


def spears():            # weapons brought out: spears leaning on a rail, two round shields
    for x in (-.8, .8):
        pole((x, 0, 0), (x, 0, 1.05), .07, WOOD[1])
    pole((-.95, 0, .98), (.95, 0, 1.0), .05, WOOD[2])
    for i in range(6):
        x = -.62 + i * .25
        pole((x, -.4, 0), (x + rng.uniform(-.06, .06), .1, 2.1), .035, quant(WOOD[2], .1))
        lathe([(.02, 0), (.09, .12), (.0, .42)], (x, .1, 2.08), (.62, .67, .70), 6)
    for x, c in ((-.5, "3f5a50"), (.35, "7c4a30")):
        lathe([(.0, .12), (.12, .11), (.13, .04), (.36, .03), (.42, 0)], (x, -.5, .42), hexc(c), 16, (math.pi / 2 - .3, 0, 0))
        lathe([(.13, .05), (.1, .15), (0, .17)], (x, -.5, .42), hexc("b98f4a"), 10, (math.pi / 2 - .3, 0, 0))


def haystack():
    hay = [hexc(h) for h in ("c8a552", "b89548", "d4b464", "a5853f")]
    pole((0, 0, 0), (.03, 0, 2.3), .06, WOOD[1])
    thatch(1.0, .92, .35, 2.05, 5, hay, cap=False)
    for i in range(26):
        a = math.tau * i / 26
        straw(Vector((.7 * math.cos(a), .65 * math.sin(a), .48)), Vector((math.cos(a), math.sin(a), -1.3)), .17, .52, quant(hay[i % 4], .1))


def field_wall(n):       # knee-high dry-stone run between the plots; n breaks the crest differently
    wall([(-1.32, 0), (0, .04 * n), (1.32, 0)], .62, .5, .24, ragged=.16)
    for i in range(3):
        boulder((rng.uniform(-1.2, 1.2), -.36, .06), rng.uniform(.09, .16), quant(rng.choice(STONE), .08))
    grass([(-1.1, -.34), (-.2, -.36), (.8, -.34)], 2)


def field_wall_side():   # the same wall running away from us
    wall([(0, -.62), (.03, .62)], .62, .5, .24, ragged=.12)
    grass([(-.34, -.5), (.34, -.2)], 2)


PIECES = {
    "v_hut_a": hut_a, "v_hut_b": hut_b, "v_hut_c": hut_c, "v_chief": chief, "v_hut_burnt": hut_burnt,
    "v_forge_lit": lambda: forge("lit"), "v_forge_cold": lambda: forge("cold"), "v_forge_burnt": lambda: forge("burnt"),
    "v_granary_full": lambda: granary("full"), "v_granary_half": lambda: granary("half"),
    "v_granary_low": lambda: granary("low"), "v_granary_burnt": lambda: granary("burnt"),
    "v_quern": quern, "v_chopping": chopping, "v_rack": rack, "v_trough": trough, "v_haystack": haystack,
    "v_fence_side": fence_side, "v_bench_a": lambda: bench(0), "v_bench_b": lambda: bench(1),
    "v_wall_a": lambda: field_wall(0), "v_wall_b": lambda: field_wall(2), "v_wall_side": field_wall_side,
    "v_hearth_cold": hearth_cold, "v_spears": spears,
    "v_fence_a": lambda: fence(0), "v_fence_b": lambda: fence(1), "v_fence_c": lambda: fence(2),
}


def stage():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (.55, .66, .9, 1)
    bg.inputs[1].default_value = .55
    s = bpy.data.lights.new("sun", "SUN")
    s.energy, s.color, s.angle = 3.5, (1, .9, .74), .04
    so = bpy.data.objects.new("sun", s)
    so.rotation_euler = Vector((.55, .62, -.85)).to_track_quat("-Z", "Y").to_euler()     # from the upper left, before the house
    sc.collection.objects.link(so)
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", 12.0
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    el = math.radians(28)
    co.location = (0, -30 * math.cos(el), 30 * math.sin(el) + 1.6)
    co.rotation_euler = (math.pi / 2 - el, 0, 0)
    sc.render.resolution_x = sc.render.resolution_y = int(12 * PX_PER_UNIT * SS)
    sc.render.image_settings.color_mode = "RGBA"
    return sc


for name, make in PIECES.items():
    if ONLY and name not in ONLY:
        continue
    scene = stage()
    rng.seed("_".join(name.split("_")[:2]) if name.startswith(("v_granary", "v_forge")) else name)   # one building in every state
    make()
    scene.render.filepath = "%s/%s.png" % (OUT, name)
    bpy.ops.render.render(write_still=True)
    print("rendered", name)
