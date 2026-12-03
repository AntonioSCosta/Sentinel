"""Constrói a biblioteca de vegetação de Tribola: três carvalhos, quatro arbustos, três tufos de erva, um feto
e dois elementos de sub-bosque.

  python art/environment/src/vegetation_build.py art/environment/vegetation.blend
  (ou: blender -b --factory-startup -P art/environment/src/vegetation_build.py -- art/environment/vegetation.blend)

Cada peça é construída duas vezes, com detalhe alto (LOD0) e com menos ramos, anéis e cartões (LOD1), e as duas
são escaladas para o mesmo tamanho exacto: o contorno não muda, por isso não há popping evidente. Pivot no centro
da base (y = 0 no glTF).

O carvalho do Gerês e do Alvão (Quercus pyrenaica, carvalho-negral) tem tronco curto e forquilhado, ramos
tortos e copa larga e densa. A copa não é um cartão cruzado: são muitos cartões pequenos distribuídos por um
volume elipsoidal (com lóbulos), uns virados para fora e outros para dentro, por isso de qualquer ângulo se lê
uma massa com profundidade. O tronco e os ramos são tubos de anéis ao longo de uma polilinha, com a casca a
repetir a cada metro e uma base que alarga onde encontra o chão.

Materiais partilhados: «casca» (bark_oak) e um de folhagem por espécie, com as texturas de folha que o jogo já
usa (assets/textures/foliage, CC0) e as cores derivadas em tools/environment/prepare-foliage.mjs. A folhagem é
MASK (alpha cutout) a 0,5: a silhueta vem da folha, não de um plano opaco.

As peças ficam na coleção «export», «mapa_<id>_a_LOD0» e «mapa_<id>_a_LOD1», com as transformações aplicadas
na malha: tools/blender/export_kit.py exporta cada uma na origem. Duas corridas com a mesma versão do Blender dão
a mesma geometria (semente fixa e ruído de Perlin determinista).
"""
import math
import os
import random
import sys

import bpy   # must come before bmesh: with the bpy module bmesh only exists once bpy is loaded
import bmesh
from mathutils import Matrix, Vector, noise

SEED = 147   # 147 a.C.
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
FOLIAGE = os.path.join(REPO, 'assets', 'textures', 'foliage')
TEXTURAS = os.path.join(REPO, 'art', 'environment', 'texturas')
BARK = os.path.join(REPO, 'assets', 'textures', 'bark_oak')
TILE_BARK = 1.15   # m: de quanto em quanto a casca repete (o grão, não a forma)

# (id, tamanho x y z em metros, triângulos máximos LOD0/LOD1, como se constrói)
PIECES = [
    dict(id='carvalho_01', size=(2.60, 2.40, 5.60), tris=(1700, 600), leaf='folhagem_carvalho',
         build=('oak', dict(crown=(0.20, 0.19, 0.26), centre=0.70, lean=0.05, card=0.16, cards=140))),
    dict(id='carvalho_02', size=(9.40, 8.60, 9.80), tris=(2600, 900), leaf='folhagem_carvalho',
         build=('oak', dict(crown=(0.42, 0.38, 0.29), centre=0.65, lean=0.03, card=0.17, cards=300))),
    dict(id='carvalho_03', size=(11.00, 9.80, 9.60), tris=(2300, 820), leaf='folhagem_carvalho',
         build=('oak', dict(crown=(0.50, 0.45, 0.31), centre=0.60, lean=0.12, card=0.18, cards=280))),
    dict(id='mato_giesta', size=(1.50, 1.40, 1.70), tris=(900, 260), leaf='folhagem_giesta',
         build=('shrub', dict(crown=(0.26, 0.24, 0.34), centre=0.52, card=0.17, cards=40, stems=5, arch=0.55))),
    dict(id='mato_carqueja', size=(1.30, 1.20, 1.10), tris=(760, 230), leaf='folhagem_carqueja',
         build=('shrub', dict(crown=(0.30, 0.28, 0.30), centre=0.56, card=0.17, cards=34, stems=4, arch=0.30))),
    dict(id='mato_urze', size=(1.60, 1.50, 0.80), tris=(720, 210), leaf='folhagem_urze',
         build=('shrub', dict(crown=(0.36, 0.34, 0.22), centre=0.55, card=0.18, cards=36, stems=0, arch=0.0))),
    dict(id='mato_folha_larga', size=(1.80, 1.70, 1.50), tris=(960, 290), leaf='folhagem_folha_larga',
         build=('shrub', dict(crown=(0.30, 0.28, 0.31), centre=0.54, card=0.20, cards=42, stems=4, arch=0.45))),
    dict(id='erva_alta', size=(0.90, 0.85, 0.85), tris=(280, 90), leaf='folhagem_erva_alta',
         build=('grass', dict(blades=13, width=0.075, lean=0.30))),
    dict(id='erva_baixa', size=(0.70, 0.65, 0.35), tris=(220, 70), leaf='folhagem_erva_baixa',
         build=('grass', dict(blades=11, width=0.085, lean=0.55))),
    dict(id='erva_agua', size=(1.10, 1.00, 1.20), tris=(300, 100), leaf='folhagem_erva_agua',
         build=('grass', dict(blades=12, width=0.07, lean=0.20))),
    dict(id='feto_01', size=(1.30, 1.20, 0.95), tris=(320, 110), leaf='folhagem_feto',
         build=('fern', dict(fronds=8, width=0.10))),
    dict(id='sub_bosque_01', size=(1.10, 1.00, 0.45), tris=(300, 100), leaf='folhagem_musgo',
         build=('moss', dict(cards=9))),
    dict(id='sub_bosque_02', size=(0.90, 0.80, 0.55), tris=(320, 110), leaf='folhagem_musgo',
         build=('roots', dict(roots=3, cards=4))),
]

MATS = {}


def fbm(p, octaves):
    """Perlin em camadas, em [-1, 1]: o mesmo p dá sempre o mesmo valor."""
    total, amp, norm = 0.0, 1.0, 0.0
    for i in range(octaves):
        total += amp * noise.noise(p * (1.0 + i) + Vector((i * 11.3, i * 7.7, i * 5.1)))
        norm += amp
        amp *= 0.5
    return total / norm


def rand_dir(rng):
    d = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0)))
    return d.normalized() if d.length > 1e-6 else Vector((0.0, 0.0, 1.0))


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.uv.verify()


def obj_from(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(mat)
    return ob


def face(bm, uv, verts, coords):
    f = bm.faces.new(verts)
    for loop, c in zip(f.loops, coords):
        loop[uv].uv = c
    return f


def select(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_modifiers(ob):
    select(ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def join(objs):
    """Junta em malha só, com as transformações aplicadas: o nó do GLB não leva rotação nem escala."""
    if len(objs) == 1:
        ob = objs[0]
    else:
        select(objs[0])
        for o in objs:
            o.select_set(True)
        bpy.ops.object.join()
        ob = bpy.context.object
    select(ob)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return ob


def fit(ob, size):
    """Escala a peça para o tamanho exacto e põe o pivot no centro da base: min z = 0, x e y centrados."""
    co = [v.co for v in ob.data.vertices]
    lo = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
    hi = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
    span = hi - lo
    k = Vector((size[0] / max(span.x, 1e-6), size[1] / max(span.y, 1e-6), size[2] / max(span.z, 1e-6)))
    cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
    for v in ob.data.vertices:
        v.co.x = (v.co.x - cx) * k.x
        v.co.y = (v.co.y - cy) * k.y
        v.co.z = (v.co.z - lo.z) * k.z
    return ob


def triangles(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def decimate_to(ob, target):
    tris = triangles(ob)
    if tris <= target:
        return tris
    m = ob.modifiers.new('dec', 'DECIMATE')
    m.decimate_type = 'COLLAPSE'
    m.ratio = target / tris
    apply_modifiers(ob)
    return triangles(ob)


def triangulate(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.to_mesh(ob.data)
    bm.free()


def shade(ob, angle):
    select(ob)
    bpy.ops.object.shade_smooth()
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    except (AttributeError, RuntimeError):
        pass   # builds without Smooth by Angle keep the smooth shading only


def tube(bm, uv, points, radii, ring):
    """Um ramo: anéis ao longo da polilinha, v ao longo e u à volta, com a casca a repetir a cada TILE_BARK."""
    frames, dist = [], 0.0
    for i, p in enumerate(points):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, len(points) - 1)]
        d = (b - a)
        if d.length < 1e-9:
            d = Vector((0.0, 0.0, 1.0))
        d.normalize()
        ref = Vector((0.0, 0.0, 1.0)) if abs(d.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        x = d.cross(ref).normalized()
        y = x.cross(d).normalized()
        if i:
            dist += (p - points[i - 1]).length
        frames.append((p, radii[i], x, y, dist))
    rings = []
    for p, r, x, y, dist in frames:
        verts = []
        for j in range(ring):
            ang = j / ring * math.tau
            verts.append(bm.verts.new(p + (x * math.cos(ang) + y * math.sin(ang)) * r))
        rings.append((verts, r, dist))
    for i in range(len(rings) - 1):
        (va, ra, da), (vb, rb, db) = rings[i], rings[i + 1]
        for j in range(ring):
            k = (j + 1) % ring
            sa = math.tau * ra / TILE_BARK / ring
            sb = math.tau * rb / TILE_BARK / ring
            face(bm, uv, [va[j], va[k], vb[k], vb[j]],
                 [(j * sa, da / TILE_BARK), ((j + 1) * sa, da / TILE_BARK),
                  ((j + 1) * sb, db / TILE_BARK), (j * sb, db / TILE_BARK)])
    # as tampas fecham o tubo no chão (centro da base) e na ponta do ramo
    for cap, rb_, db_, tip in ((rings[0][0], rings[0][1], rings[0][2], None),
                               (rings[-1][0], rings[-1][1], rings[-1][2], points[-1])):
        center = sum((v.co for v in cap), Vector()) / len(cap) if tip is None else tip.copy()
        middle = bm.verts.new(center)
        for j in range(ring):
            k = (j + 1) % ring
            s = math.tau * rb_ / TILE_BARK / ring
            face(bm, uv, [middle, cap[j], cap[k]],
                 [((j + 0.5) * s, db_ / TILE_BARK), (j * s, db_ / TILE_BARK), ((j + 1) * s, db_ / TILE_BARK)])


def card(bm, uv, centre, normal, width, height, bend, rot, cols=3, u0=0.0, u1=1.0, uv_rot=0):
    """Um cartão de folha: uma tira de cols colunas, dobrada ao meio, virada para a normal."""
    n = normal.normalized()
    cols = max(2, cols)   # um cartão plano do LOD1 tem 2 colunas; o do LOD0 tem 3 e dobra-se
    ref = Vector((0.0, 0.0, 1.0)) if abs(n.z) < 0.92 else Vector((1.0, 0.0, 0.0))
    right = ref.cross(n).normalized()
    up = n.cross(right).normalized()
    ca, sa = math.cos(rot), math.sin(rot)
    rr = right * ca + up * sa
    uu = -right * sa + up * ca
    grid = []
    for v in (-0.5, 0.5):
        row = []
        for i in range(cols):
            x = -0.5 + i / (cols - 1)
            bow = bend * (1.0 - (2.0 * x) ** 2)
            row.append(bm.verts.new(centre + rr * (x * width) + uu * (v * height) + n * bow))
        grid.append(row)
    for i in range(cols - 1):
        corners = [(i, 0), (i + 1, 0), (i + 1, 1), (i, 1)]
        coords = []
        for ci, cj in corners:
            a = ci / (cols - 1)
            b = cj
            for _ in range(uv_rot % 4 if u1 - u0 == 1.0 else 0):   # rodar a folha inteira em 90°
                a, b = b, 1.0 - a
            coords.append((u0 + a * (u1 - u0), b))
        face(bm, uv, [grid[cj][ci] for ci, cj in corners], coords)


def strip(bm, uv, points, half_widths, side, u0, u1):
    """Uma folha comprida (frondo, erva): uma tira ao longo de uma polilinha, com UV de janela."""
    rows = []
    for p, hw in zip(points, half_widths):
        rows.append((bm.verts.new(p - side * hw), bm.verts.new(p + side * hw)))
    for i in range(len(rows) - 1):
        (a, b), (c, d) = rows[i], rows[i + 1]
        va = i / (len(rows) - 1)
        vb = (i + 1) / (len(rows) - 1)
        face(bm, uv, [a, b, d, c], [(u0, va), (u1, va), (u1, vb), (u0, vb)])


def grow(bm, uv, start, direction, length, radius, depth, rng, level, tips, spread, arch):
    """Cresce um ramo e os filhos: o tronco (level 0) é mais grosso e tem mais anéis que os ramos."""
    n = 7 if level == 0 else 3
    ring = 7 if level == 0 else 4
    pts = [start.copy()]
    d = direction.normalized()
    for i in range(n):
        wob = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(-0.35, 0.40)))
        d = (d + wob * 0.17 + Vector((0.0, 0.0, arch))).normalized()
        pts.append(pts[-1] + d * (length / n))
    radii = [radius * (1.0 - 0.62 * (i / n)) for i in range(n + 1)]
    if level == 0:
        radii[0] *= 1.22   # a base alarga onde o tronco encontra o chão
    tube(bm, uv, pts, radii, ring)
    tips.append((pts[-1].copy(), d.copy(), radius * 0.45))
    if depth <= 0:
        return
    for _ in range(2 if level == 0 else 1):
        i = int(rng.uniform(0.55, 0.95) * n)
        axis = rand_dir(rng)
        ang = rng.uniform(0.55, 1.10)
        cd = Matrix.Rotation(ang, 3, axis) @ d
        cd = Vector((cd.x * spread, cd.y * spread, cd.z + arch * 0.35))   # o velho carvalho abre os ramos
        cd.z = max(-0.30, min(0.85, cd.z))
        grow(bm, uv, pts[i], cd.normalized(), length * rng.uniform(0.52, 0.70),
             radius * rng.uniform(0.46, 0.60), depth - 1, rng, level + 1, tips, spread, arch * 0.6)


def curve(bm, uv, a, b, bow, r0, r1, n, ring, rng, jitter=0.0):
    """Um ramo entre a e b: a curva sai do bow (a madeira não cresce a direito) e afina da base para a ponta."""
    pts = []
    for i in range(n + 1):
        t = i / n
        p = a.lerp(b, t) + bow * math.sin(math.pi * t)
        if jitter:
            p += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * jitter * math.sin(math.pi * t)
        pts.append(p)
    radii = [r0 + (r1 - r0) * (i / n) for i in range(n + 1)]
    tube(bm, uv, pts, radii, ring)
    return pts


def oak(spec, level, rng):
    """Um carvalho: o tronco forquilha, os ramos vão aos lóbulos da copa e as folhas são cartões em volta deles."""
    crown = Vector(spec['crown'])
    centre = spec['centre']
    lobes = []
    count = 4 if level == 0 else 2
    for i in range(count):
        a = i / count * math.tau + rng.uniform(-0.35, 0.35)
        if i:   # os lóbulos afastam-se do eixo: a copa é larga e irregular, não é uma esfera
            d = Vector((math.cos(a) * 0.55 * crown.x, math.sin(a) * 0.55 * crown.y,
                        rng.uniform(-0.26, 0.14) * crown.z))
            r = Vector((crown.x * rng.uniform(0.50, 0.60), crown.y * rng.uniform(0.50, 0.60),
                        crown.z * rng.uniform(0.54, 0.68)))
        else:   # o lóbulo do meio é o mais alto e fecha a copa por cima
            d = Vector((0.0, 0.0, crown.z * 0.22))
            r = Vector((crown.x * 0.56, crown.y * 0.54, crown.z * 0.66))
        lobes.append((Vector((0.0, 0.0, centre)) + d, r))

    bm, uv = new_bm()
    fork = Vector((spec['lean'] * 0.5, 0.0, centre - crown.z * 0.95))   # a forquilha fica abaixo da copa: os ramos vêem-se
    n, ring = (8, 7) if level == 0 else (4, 5)
    trunk = curve(bm, uv, Vector((0.0, 0.0, 0.0)), fork, Vector((spec['lean'] * 0.5, 0.0, 0.0)),
                  0.046, 0.034, n, ring, rng, 0.004)
    if level == 0:   # dois ramos baixos saem do tronco: o carvalho não é um poste com uma bola em cima
        for t, lobe in ((0.52, lobes[1 % len(lobes)]), (0.74, lobes[2 % len(lobes)])):
            start = trunk[int(t * (len(trunk) - 1))]
            c, r = lobe
            end = c - Vector((0.0, 0.0, r.z * 0.55))
            curve(bm, uv, start, end, Vector((0.0, 0.0, -0.012)), 0.020, 0.006, 4, 4, rng, 0.008)
    for i, (c, r) in enumerate(lobes):   # um ramo por lóbulo, a atravessar a folhagem
        end = c - Vector((0.0, 0.0, r.z * 0.20))
        bow = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), -0.015))
        pts = curve(bm, uv, fork, end, bow, 0.028, 0.008, 6 if level == 0 else 3, 5 if level == 0 else 4,
                    rng, 0.010)
        if level == 0:
            for _ in range(2):   # os ramos pequenos que se vêem nas falhas da copa
                j = int(rng.uniform(0.35, 0.85) * (len(pts) - 1))
                tip = c + Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(-0.7, 0.7))) * r * 0.62
                curve(bm, uv, pts[j], tip, Vector((0.0, 0.0, rng.uniform(-0.02, 0.02))), 0.013, 0.004, 3, 4, rng, 0.006)
    parts = [obj_from('tronco', bm, MATS['casca'])]

    bm, uv = new_bm()
    cards = int(spec['cards'] * (1.0 if level == 0 else 0.42))
    for li, (c, r) in enumerate(lobes):
        for _ in range(cards // len(lobes)):
            d = rand_dir(rng)
            if level == 0 and fbm(d * 2.6 + Vector((li * 4.1, 1.7, 3.3)), 2) < -0.16:
                continue   # uma falha na copa: por ali vê-se o ramo e o céu
            shell = 0.70 + 0.32 * rng.random() ** 0.4
            if rng.random() < 0.09:   # um cartão pendurado na base da copa: a copa não fica cortada a direito
                d = Vector((d.x, d.y, -abs(d.z) * 0.9 - 0.1)).normalized()
                shell = 1.02
            ctr = c + Vector((d.x * r.x, d.y * r.y, d.z * r.z)) * shell
            nrm = d if rng.random() < 0.82 else rand_dir(rng)
            w = spec['card'] * rng.uniform(0.80, 1.15) * (1.0 if level == 0 else 1.30)
            card(bm, uv, ctr, nrm, w, w * rng.uniform(0.74, 0.92), 0.06 * w if level == 0 else 0.0,
                 rng.uniform(0.0, math.tau), cols=3 if level == 0 else 1,
                 uv_rot=rng.randrange(4) if level == 0 else 0)
    parts.append(obj_from('copa', bm, MATS[spec['leaf']]))
    return parts


def shrub(spec, level, rng):
    parts = []
    stems = spec['stems']
    if stems:
        bm, uv = new_bm()
        for i in range(stems if level == 0 else max(2, stems // 2)):
            a = i / max(stems, 1) * math.tau + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(a) * spec['arch'], math.sin(a) * spec['arch'], 1.0)).normalized()
            # os caules nascem dentro da folhagem: só se vê um ou outro entre as folhas
            grow(bm, uv, Vector((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.10)), d, 0.30,
                 0.011, 0, rng, 1, [], 1.0, 0.0)
        parts.append(obj_from('caules', bm, MATS['casca']))

    bm, uv = new_bm()
    crown, centre = spec['crown'], spec['centre']
    count = int(spec['cards'] * (1.0 if level == 0 else 0.42))
    cols = 3 if level == 0 else 1
    for _ in range(count):
        d = rand_dir(rng)
        lobe = 1.0 + 0.22 * fbm(d * 2.6 + Vector((1.7, 3.3, 5.9)), 2)
        r = Vector((crown[0] * d.x, crown[1] * d.y, crown[2] * d.z))
        r *= (0.50 + 0.50 * rng.random() ** 0.4) * lobe
        nrm = d if rng.random() < 0.72 else rand_dir(rng)
        w = spec['card'] * rng.uniform(0.80, 1.20) * (1.0 if level == 0 else 1.30)
        card(bm, uv, Vector((0.0, 0.0, centre)) + r, nrm, w, w * rng.uniform(0.70, 0.92),
             0.05 * w if level == 0 else 0.0, rng.uniform(0.0, math.tau), cols=cols,
             uv_rot=rng.randrange(4) if cols == 3 else 0)
    parts.append(obj_from('folhagem', bm, MATS[spec['leaf']]))
    return parts


def grass(spec, level, rng):
    bm, uv = new_bm()
    blades = spec['blades'] if level == 0 else max(4, spec['blades'] // 2)
    segs = 3 if level == 0 else 2
    for _ in range(blades):
        a = rng.uniform(0.0, math.tau)
        lean = spec['lean'] * rng.uniform(0.6, 1.4)
        height = rng.uniform(0.55, 1.0)
        out = Vector((math.cos(a), math.sin(a), 0.0))
        side = Vector((-math.sin(a), math.cos(a), 0.0))
        pts = []
        for i in range(segs + 1):
            t = i / segs
            pts.append(Vector((0.0, 0.0, 0.0)) + out * (lean * t * t * height * 0.55)
                       + Vector((0.0, 0.0, t * height)))
        w = spec['width'] * rng.uniform(0.7, 1.3)
        half = [w * 0.5 * (1.0 - 0.85 * (i / segs) ** 1.4) for i in range(segs + 1)]
        u0 = rng.uniform(0.0, 0.84)
        strip(bm, uv, pts, half, side, u0, u0 + 0.16)
    return [obj_from('erva', bm, MATS[spec['leaf']])]


def fern(spec, level, rng):
    """Um feto: cada frondo é um cartão com a folha inteira (a silhueta vem da imagem), deitado para fora."""
    bm, uv = new_bm()
    fronds = spec['fronds'] if level == 0 else max(3, spec['fronds'] // 2)
    for i in range(fronds):
        a = i / fronds * math.tau + rng.uniform(-0.35, 0.35)
        out = Vector((math.cos(a), math.sin(a), 0.0))
        rise = rng.uniform(0.70, 0.98)
        centre = out * (rise * rng.uniform(0.18, 0.30)) + Vector((0.0, 0.0, rise * 0.48))
        normal = (out * rng.uniform(0.14, 0.30) + Vector((0.0, 0.0, 1.0))).normalized()
        card(bm, uv, centre, normal, rise * rng.uniform(0.66, 0.76), rise, 0.09 * rise if level == 0 else 0.0,
             a + math.pi * 0.5, cols=3 if level == 0 else 1, uv_rot=0)
    return [obj_from('feto', bm, MATS[spec['leaf']])]


def moss(spec, level, rng):
    """Um monte de musgo: cartões grandes e deitados no chão, com outros pequenos por baixo a fechar as falhas."""
    bm, uv = new_bm()
    cards = spec['cards'] if level == 0 else max(4, spec['cards'] // 2)
    for _ in range(cards):
        a = rng.uniform(0.0, math.tau)
        d = rng.uniform(0.0, 0.40)
        c = Vector((math.cos(a) * d, math.sin(a) * d, rng.uniform(0.02, 0.12)))
        nrm = Vector((rng.uniform(-0.30, 0.30), rng.uniform(-0.30, 0.30), 1.0)).normalized()
        w = rng.uniform(0.30, 0.48)
        card(bm, uv, c, nrm, w, w * rng.uniform(0.75, 1.0), 0.02, rng.uniform(0.0, math.tau),
             cols=3 if level == 0 else 1, uv_rot=rng.randrange(4))
        if level == 0 and rng.random() < 0.55:   # um cartão pequeno mais atrás: não se vê o chão pelo meio
            card(bm, uv, c + Vector((0.0, 0.0, -0.06)), nrm, w * 0.55, w * 0.45, 0.01,
                 rng.uniform(0.0, math.tau), cols=3, uv_rot=rng.randrange(4))
    return [obj_from('musgo', bm, MATS[spec['leaf']])]


def roots(spec, level, rng):
    """Raízes e paus: deitam-se no chão e curvam-se, não são um tripé de pé."""
    bm, uv = new_bm()
    for i in range(spec['roots'] if level == 0 else 2):
        a = i / spec['roots'] * math.tau + rng.uniform(-0.5, 0.5)
        out = Vector((math.cos(a), math.sin(a), 0.0))
        pts = []
        for s in range(4 if level == 0 else 3):
            t = s / 3
            pts.append(out * (0.30 * t) + Vector((0.0, 0.0, 0.13 * t - 0.10 * t * t)))
        radii = [0.032 * (1.0 - 0.55 * (s / (len(pts) - 1))) for s in range(len(pts))]
        tube(bm, uv, pts, radii, 5 if level == 0 else 4)
    parts = [obj_from('raizes', bm, MATS['casca'])]

    bm, uv = new_bm()
    for _ in range(spec['cards'] if level == 0 else 2):
        a = rng.uniform(0.0, math.tau)
        d = rng.uniform(0.02, 0.26)
        nrm = Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 1.0)).normalized()
        w = rng.uniform(0.18, 0.28)
        card(bm, uv, Vector((math.cos(a) * d, math.sin(a) * d, rng.uniform(0.02, 0.08))), nrm, w, w * 0.8,
             0.02, rng.uniform(0.0, math.tau), cols=3 if level == 0 else 1, uv_rot=rng.randrange(4))
    parts.append(obj_from('musgo', bm, MATS[spec['leaf']]))
    return parts


def leaf_material(name, path):
    """Folhagem: a cor e o alpha da folha, MASK a 0,5, dos dois lados (o cartão vê-se de trás)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Metallic'].default_value = 0.0
    bsdf.inputs['Roughness'].default_value = 0.88
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(path, check_existing=True)
    tex.image.colorspace_settings.name = 'sRGB'
    tex.extension = 'REPEAT'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    nt.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    mat.use_backface_culling = False
    try:
        mat.surface_render_method = 'DITHERED'   # o glTF exporta MASK; a folha corta a 0,5, não mistura
    except AttributeError:
        pass
    return mat


def bark_material():
    """Casca: cor, normal e rugosidade de bark_oak, uma só para todos os troncos e ramos."""
    mat = bpy.data.materials.new('casca')
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Metallic'].default_value = 0.0
    uv = nt.nodes.new('ShaderNodeUVMap')
    uv.uv_map = 'UVMap'
    color = nt.nodes.new('ShaderNodeTexImage')
    color.image = bpy.data.images.load(os.path.join(BARK, 'color_1k.jpg'), check_existing=True)
    color.image.colorspace_settings.name = 'sRGB'
    nt.links.new(uv.outputs['UV'], color.inputs['Vector'])
    nt.links.new(color.outputs['Color'], bsdf.inputs['Base Color'])
    rough = nt.nodes.new('ShaderNodeTexImage')
    rough.image = bpy.data.images.load(os.path.join(BARK, 'rough_1k.jpg'), check_existing=True)
    rough.image.colorspace_settings.name = 'Non-Color'
    nt.links.new(uv.outputs['UV'], rough.inputs['Vector'])
    nt.links.new(rough.outputs['Color'], bsdf.inputs['Roughness'])
    normal = nt.nodes.new('ShaderNodeTexImage')
    normal.image = bpy.data.images.load(os.path.join(BARK, 'normal_1k.jpg'), check_existing=True)
    normal.image.colorspace_settings.name = 'Non-Color'
    nmap = nt.nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 0.85
    nt.links.new(uv.outputs['UV'], normal.inputs['Vector'])
    nt.links.new(normal.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def materials():
    MATS['casca'] = bark_material()
    images = {
        'folhagem_carvalho': os.path.join(FOLIAGE, 'oak_leaves.png'),
        'folhagem_giesta': os.path.join(TEXTURAS, 'folhagem_giesta.png'),
        'folhagem_carqueja': os.path.join(TEXTURAS, 'folhagem_carqueja.png'),
        'folhagem_urze': os.path.join(TEXTURAS, 'folhagem_urze.png'),
        'folhagem_folha_larga': os.path.join(TEXTURAS, 'folhagem_folha_larga.png'),
        'folhagem_erva_alta': os.path.join(TEXTURAS, 'folhagem_erva_alta.png'),
        'folhagem_erva_baixa': os.path.join(TEXTURAS, 'folhagem_erva_baixa.png'),
        'folhagem_erva_agua': os.path.join(TEXTURAS, 'folhagem_erva_agua.png'),
        'folhagem_feto': os.path.join(FOLIAGE, 'fern_leaves.png'),
        'folhagem_musgo': os.path.join(FOLIAGE, 'moss_clump.png'),
    }
    for name, path in images.items():
        if not os.path.exists(path):
            raise SystemExit(f'vegetation_build: falta {path} (corre tools/environment/prepare-foliage.mjs)')
        MATS[name] = leaf_material(name, path)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    if len(argv) != 1:
        raise SystemExit('uso: python art/environment/src/vegetation_build.py <art/environment/vegetation.blend>')
    out = os.path.abspath(argv[0])

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = 'METERS'

    col = bpy.data.collections.new('export')
    scene.collection.children.link(col)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children['export']

    materials()
    x, rows = 0.0, []
    for index, piece in enumerate(PIECES):
        kind = piece['build'][0]
        spec = dict(piece['build'][1], leaf=piece['leaf'])
        build = {'oak': oak, 'shrub': shrub, 'grass': grass, 'fern': fern, 'moss': moss, 'roots': roots}[kind]
        for lod in (0, 1):
            rng = random.Random(SEED + index * 23 + lod * 101)
            parts = build(spec, lod, rng)
            ob = join(parts)
            fit(ob, piece['size'])
            tris = decimate_to(ob, piece['tris'][lod])
            fit(ob, piece['size'])   # a decimação encurta o contorno: volta-se ao tamanho exacto, sem popping
            triangulate(ob)
            ob.name = ob.data.name = f"mapa_{piece['id']}_a_LOD{lod}"
            shade(ob, 34 if kind in ('oak', 'shrub', 'roots') else 55)
            # lado a lado no .blend apenas: o exportador escreve cada peça na origem
            ob.location = (x, -lod * (piece['size'][1] + 1.6), 0.0)
            rows.append((ob.name, tris, piece['size']))
        x += piece['size'][0] + 0.6

    bpy.ops.wm.save_as_mainfile(filepath=out)
    print('vegetation_build:', out)
    for name, tris, size in rows:
        print(f'  {name:34s} {tris:5d} tri  {size[0]:.2f} x {size[1]:.2f} x {size[2]:.2f} m')


main()
