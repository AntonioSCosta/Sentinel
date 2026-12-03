"""Constrói a biblioteca modular de granito de Tribola: seis rochas, três formações e quatro detalhes.

  python art/environment/src/rocks_build.py art/environment/rocks.blend
  (ou: blender -b --factory-startup -P art/environment/src/rocks_build.py -- art/environment/rocks.blend)

Cada peça é construída uma vez com detalhe alto e o LOD1 e o LOD2 saem da mesma malha por decimação, por isso
os três LODs têm o mesmo contorno (sem popping evidente). O LOD2 (44–180 triângulos) é o das pedras distantes,
para a vista tática e para o nevoeiro: não é para ver de perto. Pivot no centro da base (y = 0 no glTF) e um único material
«granito» que lê as texturas de pedra que já estão no repositório (assets/textures/terrain_rock, Poly Haven,
CC0): o grão e o normal map dão a pedra, a geometria dá as faces e as arestas.

O granito do Gerês, do Alvão e da Estrela: blocos arredondados (corestones) soltos no mato, blocos angulares
partidos pelas diáclases, lajes baixas, e em maior escala os tórulos empilhados, os campos de blocos e as
cristas em lajes inclinadas. A escala é real (metros); o jogo escala cada peça ao plantá-la.

As peças ficam na coleção «export» com os nomes «mapa_<id>_a_LOD0», «mapa_<id>_a_LOD1» e «mapa_<id>_a_LOD2»,
com as rotações e escalas aplicadas na malha (o nó do GLB fica só com a posição), porque a posição no .blend é só
para as ver lado a lado: tools/blender/export_kit.py exporta cada uma na origem. Duas corridas com a mesma versão
do Blender dão a mesma geometria: semente fixa e ruído de Perlin determinista.
"""
import math
import os
import sys
import random

import bpy   # must come before bmesh: with the bpy module bmesh only exists once bpy is loaded
import bmesh
from mathutils import Vector, noise

SEED = 147   # 147 a.C.
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
ROCK_TEX = os.path.join(REPO, 'assets', 'textures', 'terrain_rock')
TILE = 2.2   # m: de quanto em quanto a textura de pedra repete (o grão do granito, não a forma)

# (id, tamanho x y z em metros, triângulos máximos LOD0/LOD1/LOD2, como se constrói)
PIECES = [
    dict(id='rocha_01', size=(1.15, 1.00, 0.85), tris=(400, 140, 52), build=('corestone',)),
    dict(id='rocha_02', size=(1.45, 1.15, 1.05), tris=(420, 140, 52), build=('block',)),
    dict(id='rocha_03', size=(1.90, 1.30, 0.55), tris=(340, 110, 44), build=('block', 0.62)),
    dict(id='rocha_04', size=(2.20, 1.30, 1.35), tris=(620, 200, 64), build=('twin',)),
    dict(id='rocha_05', size=(1.50, 1.10, 0.95), tris=(400, 130, 50), build=('wedge',)),
    dict(id='rocha_06', size=(1.60, 1.20, 0.45), tris=(560, 180, 60), build=('scree',)),
    dict(id='formacao_tor', size=(3.40, 2.60, 3.40), tris=(1400, 460, 120), build=('tor',)),
    dict(id='formacao_blocos', size=(5.20, 3.00, 1.50), tris=(1800, 600, 180), build=('field',)),
    dict(id='formacao_crista', size=(4.60, 2.20, 2.20), tris=(1300, 420, 120), build=('crest',)),
    dict(id='detalhe_pedra_01', size=(0.30, 0.26, 0.22), tris=(140, 60, 32), build=('corestone',)),
    dict(id='detalhe_pedra_02', size=(0.42, 0.34, 0.16), tris=(160, 70, 34), build=('block', 0.55)),
    dict(id='detalhe_cascalho', size=(0.75, 0.60, 0.10), tris=(300, 120, 40), build=('gravel',)),
    dict(id='detalhe_laje', size=(0.85, 0.65, 0.14), tris=(220, 90, 38), build=('flagstone',)),
]

BLOCKY = ('block', 'wedge', 'crest', 'flagstone', 'tor')


def fbm(p, octaves):
    """Perlin em camadas, em [-1, 1]: o mesmo p dá sempre o mesmo valor."""
    total, amp, norm = 0.0, 1.0, 0.0
    for i in range(octaves):
        total += amp * noise.noise(p * (1.0 + i) + Vector((i * 11.3, i * 7.7, i * 5.1)))
        norm += amp
        amp *= 0.5
    return total / norm


def grain(rng):
    return Vector((rng.uniform(-40, 40), rng.uniform(-40, 40), rng.uniform(-40, 40)))


def to_object(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def select(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_modifiers(ob):
    select(ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def rounded_box(bevel, segments, levels, taper):
    """Um bloco de granito: arestas gastas (bevel) e as faces ainda planas, como as diáclases as deixaram."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    ob = to_object(bm, 'bloco')
    bev = ob.modifiers.new('bevel', 'BEVEL')
    bev.width = bevel
    bev.segments = segments
    bev.limit_method = 'NONE'
    sub = ob.modifiers.new('sub', 'SUBSURF')
    sub.subdivision_type = 'SIMPLE'
    sub.levels = sub.render_levels = levels
    apply_modifiers(ob)
    if taper != 1.0:   # a base é mais larga do que a coroa: o bloco assentou e a cabeça gastou-se
        for v in ob.data.vertices:
            k = 1.0 + (taper - 1.0) * (v.co.z + 1.0) / 2.0
            v.co.x *= k
            v.co.y *= k
    return ob


def seam(ob, rng, tilt=0.35, step=0.014):
    """Uma diáclase: corta o bloco num plano e desloca um dos lados, como a fractura aberta."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(-tilt, tilt))).normalized()
    co = n * rng.uniform(-0.25, 0.25)
    bmesh.ops.bisect_plane(
        bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4,
        plane_co=co, plane_no=n, clear_outer=False, clear_inner=False)
    for v in bm.verts:
        if (v.co - co).dot(n) > 0.004:
            v.co += n * step
    bm.to_mesh(ob.data)
    bm.free()


def displace(ob, amp, freq, rng, octaves=3):
    """Empurra cada vértice ao longo da normal: as faces ficam planas e o ruído come as arestas."""
    off = grain(rng)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * amp * fbm(v.co * freq + off, octaves)
    bm.to_mesh(ob.data)
    bm.free()


def corestone(rng):
    """Bloco arredondado (corestone): o canto do granito que a meteorização esculpiu, coroa gasta e base enterrada."""
    ob = rounded_box(rng.uniform(0.34, 0.46), 3, 2, rng.uniform(0.82, 0.94))
    squash = Vector((rng.uniform(0.86, 1.0), rng.uniform(0.80, 0.96), rng.uniform(0.62, 0.84)))
    for v in ob.data.vertices:
        v.co.x *= squash.x
        v.co.y *= squash.y
        v.co.z *= squash.z
        v.co.z -= 0.06 * max(0.0, v.co.z) ** 2
    displace(ob, 0.04, 0.9, rng, 2)
    seam(ob, rng, tilt=0.5, step=0.016)
    return ob


def block(rng, height=1.0):
    """Bloco angular: o cubo que as diáclases cortaram, de arestas vivas e faces inclinadas."""
    ob = rounded_box(rng.uniform(0.08, 0.13), 2, 2, rng.uniform(0.90, 0.97))
    squash = Vector((rng.uniform(0.80, 1.0), rng.uniform(0.70, 0.94), 1.0))
    for v in ob.data.vertices:
        v.co.x *= squash.x
        v.co.y *= squash.y
        v.co.z *= height
    displace(ob, 0.05, 0.55, rng, 2)   # a coroa arredonda-se antes de partir: não é um cubo serrado
    displace(ob, 0.018, 1.4, rng, 2)
    for v in ob.data.vertices:   # inclina-se como o bloco que se soltou do tórulo
        v.co.x += 0.12 * v.co.z
    seam(ob, rng, tilt=0.18, step=0.012)
    return ob


def place(ob, x=0.0, y=0.0, z=0.0, scale=1.0, rot_z=0.0, rot_x=0.0):
    ob.location = (x, y, z)
    ob.scale = (scale, scale, scale)
    ob.rotation_euler = (rot_x, 0.0, rot_z)
    return ob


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
    """Escala a peça para o tamanho exato e põe o pivot no centro da base: min z = 0, x e y centrados."""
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


def unwrap(ob, size):
    """Smart UV project e as UVs escaladas para o grão não esticar nem encolher com o tamanho da peça."""
    select(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02, correct_aspect=True)
    bpy.ops.object.mode_set(mode='OBJECT')
    k = max(size) / TILE
    for layer in ob.data.uv_layers:
        for d in layer.data:
            d.uv = (d.uv[0] * k, d.uv[1] * k)


def shade(ob, angle):
    select(ob)
    bpy.ops.object.shade_smooth()
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    except (AttributeError, RuntimeError):
        pass   # builds without Smooth by Angle keep the smooth shading only


def tinted_granite_color():
    """Deriva a cor do granito da foto de pedra que já cá está: cinzenta, com o feldspato pálido e o musgo escuro."""
    import numpy as np

    dst = os.path.join(REPO, 'art', 'environment', 'texturas', 'granito_cor.jpg')
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    img = bpy.data.images.load(os.path.join(ROCK_TEX, 'color.jpg'))   # 1024: as pedras veem-se de perto
    w, h = img.size
    lin = np.array(img.pixels[:], dtype='f4').reshape(-1, 4)[:, :3]
    srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.clip(lin, 0.0, 1.0), 1 / 2.4) - 0.055)
    srgb = np.clip((srgb - 0.5) * 1.14 + 0.5, 0.0, 1.0) * np.array([0.70, 0.71, 0.69], dtype='f4')
    luma = (srgb * np.array([0.2126, 0.7152, 0.0722], dtype='f4')).sum(axis=1, keepdims=True)
    srgb = np.clip(srgb * 0.80 + luma * 0.20, 0.0, 1.0)
    lin = np.where(srgb <= 0.04045, srgb / 12.92, np.power((srgb + 0.055) / 1.055, 2.4))
    out = bpy.data.images.new('granito_cor', w, h, alpha=False)
    out.colorspace_settings.name = 'sRGB'
    out.pixels = np.concatenate([lin, np.ones((lin.shape[0], 1), dtype='f4')], axis=1).ravel().tolist()
    out.filepath_raw = dst
    out.file_format = 'JPEG'
    out.save()
    return dst


def granite_material():
    """Um material para toda a biblioteca: cor, normal e rugosidade de uma pedra só, partilhada."""
    color_path = tinted_granite_color()
    mat = bpy.data.materials.new('granito')
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Metallic'].default_value = 0.0
    uv = nt.nodes.new('ShaderNodeUVMap')
    uv.uv_map = 'UVMap'
    mapping = nt.nodes.new('ShaderNodeMapping')
    nt.links.new(uv.outputs['UV'], mapping.inputs['Vector'])

    color = nt.nodes.new('ShaderNodeTexImage')
    color.image = bpy.data.images.load(color_path)
    color.image.colorspace_settings.name = 'sRGB'
    nt.links.new(mapping.outputs['Vector'], color.inputs['Vector'])
    nt.links.new(color.outputs['Color'], bsdf.inputs['Base Color'])

    rough = nt.nodes.new('ShaderNodeTexImage')
    rough.image = bpy.data.images.load(os.path.join(ROCK_TEX, 'rough_1k.jpg'))
    rough.image.colorspace_settings.name = 'Non-Color'
    nt.links.new(mapping.outputs['Vector'], rough.inputs['Vector'])
    nt.links.new(rough.outputs['Color'], bsdf.inputs['Roughness'])

    normal = nt.nodes.new('ShaderNodeTexImage')
    normal.image = bpy.data.images.load(os.path.join(ROCK_TEX, 'normal_1k.jpg'))
    normal.image.colorspace_settings.name = 'Non-Color'
    nmap = nt.nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 0.9
    nt.links.new(mapping.outputs['Vector'], normal.inputs['Vector'])
    nt.links.new(normal.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def build(kind, height, rng):
    """Constrói uma peça com detalhe alto; o LOD1 sai desta por decimação."""
    if kind == 'corestone':
        return join([place(corestone(rng), rot_z=rng.uniform(0, math.tau), rot_x=rng.uniform(-0.16, 0.16))])
    if kind == 'block':
        return join([place(block(rng, height), rot_z=rng.uniform(0, math.tau), rot_x=rng.uniform(-0.16, 0.16))])
    if kind == 'twin':   # dois blocos que se soltaram da mesma diáclase, um maior que o outro
        a = place(corestone(rng), -0.55, 0.0, 0.0, 1.0, rng.uniform(0, math.tau))
        b = place(corestone(rng), 0.62, 0.22, 0.0, 0.72, rng.uniform(0, math.tau))
        return join([a, b])
    if kind == 'wedge':   # um bloco tombado ao longo de uma diáclase, com um canto enterrado
        return join([place(block(rng), scale=1.0, rot_z=rng.uniform(0, math.tau), rot_x=0.13)])
    if kind == 'scree':   # o cascalho grande que se junta abaixo de um tórulo
        stones = []
        for i in range(5):
            a = i / 5 * math.tau + rng.uniform(-0.4, 0.4)
            d = rng.uniform(0.15, 0.95)
            stones.append(place(corestone(rng), math.cos(a) * d, math.sin(a) * d, 0.0,
                                rng.uniform(0.34, 0.62), rng.uniform(0, math.tau)))
        return join(stones)
    if kind == 'tor':   # um tórulo: um bloco largo meio enterrado, outro deslocado em cima e a coroa arredondada
        base = corestone(rng)          # o bloco grande que ficou: largo, baixo e enterrado
        base.scale = (1.32, 1.02, 0.66)
        base.location = (0.0, 0.0, 0.0)
        mid = block(rng, 0.62)          # o bloco médio, encostado e por cima do primeiro
        mid.scale = (0.86, 0.76, 0.80)
        mid.location = (rng.uniform(0.20, 0.32), rng.uniform(-0.06, 0.16), 0.46)
        mid.rotation_euler = (rng.uniform(-0.10, 0.10), rng.uniform(-0.14, -0.02), rng.uniform(0, math.tau))
        cap = corestone(rng)            # a coroa arredondada que ainda assenta em cima
        cap.scale = (0.40, 0.36, 0.26)
        cap.location = (-0.16, -0.04, 0.86)
        return join([base, mid, cap])
    if kind == 'field':   # um campo de blocos: os blocos que o tórulo acima largou pelo chão
        stones = []
        for i in range(6):
            a = i / 6 * math.tau + rng.uniform(-0.35, 0.35)
            d = rng.uniform(0.35, 1.0)
            s = rng.uniform(0.34, 0.78)
            ob = corestone(rng) if i % 3 else block(rng, 0.55)
            stones.append(place(ob, math.cos(a) * d, math.sin(a) * d, -0.05 * s, s, rng.uniform(0, math.tau)))
        return join(stones)
    if kind == 'crest':   # lajes de exfoliação em pé, encostadas umas às outras: a crista da serra
        sheets = []
        for i, (s, lean) in enumerate([(1.0, 0.28), (0.80, 0.40), (0.58, 0.50)]):
            ob = block(rng, 0.30)               # uma laje: larga, espessa e encostada à seguinte
            ob.scale = (s * 1.16, s * 0.58, s * 0.92)
            ob.location = (i * 0.52 - 0.52, rng.uniform(-0.08, 0.08), i * 0.08)
            ob.rotation_euler = (rng.uniform(-0.08, 0.08), -lean, rng.uniform(-0.24, 0.24))
            sheets.append(ob)
        return join(sheets)
    if kind == 'gravel':   # um empedrado fino: as pedras pequenas que fazem o chão ler-se como granito
        stones = []
        for i in range(7):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0.0, 0.9)
            stones.append(place(corestone(rng), math.cos(a) * d, math.sin(a) * d, 0.0,
                                rng.uniform(0.12, 0.26), rng.uniform(0, math.tau)))
        return join(stones)
    if kind == 'flagstone':   # duas lajes levantadas de uma diáclase horizontal
        a = place(block(rng, 0.22), -0.42, -0.05, 0.0, 0.9, rng.uniform(0, math.tau))
        b = place(block(rng, 0.18), 0.46, 0.10, 0.0, 0.66, rng.uniform(0, math.tau))
        return join([a, b])
    raise SystemExit(f'rocks_build: tipo desconhecido {kind}')


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    if len(argv) != 1:
        raise SystemExit('uso: python art/environment/src/rocks_build.py <art/environment/rocks.blend>')
    out = os.path.abspath(argv[0])

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = 'METERS'

    col = bpy.data.collections.new('export')
    scene.collection.children.link(col)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children['export']

    mat = granite_material()
    x, rows = 0.0, []
    for index, piece in enumerate(PIECES):
        kind = piece['build'][0]
        height = piece['build'][1] if len(piece['build']) > 1 else 1.0
        rng = random.Random(SEED + index * 17)
        base = build(kind, height, rng)
        for lod in (0, 1, 2):
            ob = base if lod == 0 else base.copy()
            if lod:
                ob.data = base.data.copy()
                col.objects.link(ob)
            ob.name = ob.data.name = f"mapa_{piece['id']}_a_LOD{lod}"
            fit(ob, piece['size'])
            tris = decimate_to(ob, piece['tris'][lod])
            fit(ob, piece['size'])   # a decimação encurta o contorno: volta-se ao tamanho exato, sem popping
            triangulate(ob)
            unwrap(ob, piece['size'])
            ob.data.materials.clear()
            ob.data.materials.append(mat)
            shade(ob, 34 if kind in BLOCKY else 52)
            # lado a lado no .blend apenas: o exportador escreve cada peça na origem
            ob.location = (x, -lod * (piece['size'][1] + 1.6), 0.0)
            rows.append((ob.name, tris, piece['size']))
        x += piece['size'][0] + 0.6

    bpy.ops.wm.save_as_mainfile(filepath=out)
    print('rocks_build:', out)
    for name, tris, size in rows:
        print(f'  {name:34s} {tris:5d} tri  {size[0]:.2f} x {size[1]:.2f} x {size[2]:.2f} m')


main()
