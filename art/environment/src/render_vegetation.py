"""Renderiza as capturas de aprovação da vegetação a partir de art/environment/vegetation.blend.

  python art/environment/src/render_vegetation.py art/environment/vegetation.blend art/environment/renders [captura]
  (ou: blender -b art/environment/vegetation.blend -P art/environment/src/render_vegetation.py -- <renders>)

Luz e ambiente como em Tribola e como nas rochas: sol baixo e quente (0xffdcae), céu de nevoeiro azul-cinza
(0xb7c2bf) e o chão de erva da serra. Cycles na CPU: não precisa de GPU. Uma barra de 1,70 m marca a escala.
As capturas julgam a silhueta e o volume da copa, não o gosto: a aprovação é do utilizador.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

SUN_DIR = Vector((-0.55, 0.62, 0.56)).normalized()   # como em src/game.js: a luz vem daqui
FOG = 0xb7c2bf
SUN = 0xffdcae
GRASS_TINT = 0xcadf96
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
GRASS = os.path.join(REPO, 'assets', 'textures', 'terrain_grass', 'color_1k.jpg')
SCALE_BAR = 1.70

# o que cada captura mostra: linhas de peças no chão (ids), a câmara e o LOD
SHOTS = [
    dict(name='carvalhos', rows=[['carvalho_01', 'carvalho_02', 'carvalho_03']],
         lod=0, fov=50.0, yaw=16.0, pitch=6.0, gap=2.6),
    dict(name='matos_e_erva', rows=[['mato_giesta', 'mato_carqueja', 'mato_urze', 'mato_folha_larga'],
                                   ['erva_alta', 'erva_baixa', 'erva_agua']],
         lod=0, fov=42.0, yaw=24.0, pitch=20.0, gap=0.9),
    dict(name='sub_bosque', rows=[['feto_01', 'sub_bosque_01', 'sub_bosque_02']],
         lod=0, fov=40.0, yaw=30.0, pitch=24.0, gap=0.6),
    dict(name='lod-vegetacao', rows=[['carvalho_02', 'mato_giesta'], ['carvalho_01', 'mato_folha_larga']],
         lod=None, fov=42.0, yaw=22.0, pitch=12.0, gap=1.2),
    dict(name='copa', rows=[['carvalho_03']],
         lod=0, fov=48.0, yaw=36.0, pitch=11.0, gap=0.0, zoom=0.34, aim=0.74),
]
RES = (1280, 800)


def srgb_to_linear(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


def linear(hexcode):
    return srgb_to_linear(tuple(v / 255.0 for v in ((hexcode >> 16) & 255, (hexcode >> 8) & 255, hexcode & 0xFF)))


def scene_objects():
    return {o.name: o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith('mapa_')}


def bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for ob in objs:
        for corner in ob.bound_box:
            p = ob.matrix_world @ Vector(corner)
            for i in range(3):
                lo[i] = min(lo[i], p[i])
                hi[i] = max(hi[i], p[i])
    return lo, hi


def clear_stage():
    for ob in list(bpy.data.objects):
        if ob.name.startswith('captura_'):
            bpy.data.objects.remove(ob, do_unlink=True)


def grass_material():
    mat = bpy.data.materials.new('captura_erva')
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 0.95
    bsdf.inputs['Metallic'].default_value = 0.0
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(GRASS, check_existing=True)
    tex.image.colorspace_settings.name = 'sRGB'
    tex.extension = 'REPEAT'
    coord = nt.nodes.new('ShaderNodeTexCoord')
    mapping = nt.nodes.new('ShaderNodeMapping')
    mapping.inputs['Scale'].default_value = (34.0, 34.0, 34.0)   # a relva repete a cada metro e meio, como no jogo
    nt.links.new(coord.outputs['Generated'], mapping.inputs['Vector'])
    nt.links.new(mapping.outputs['Vector'], tex.inputs['Vector'])
    mix = nt.nodes.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    mix.blend_type = 'MULTIPLY'
    mix.inputs['Factor'].default_value = 1.0
    mix.inputs[6].default_value = (*linear(GRASS_TINT), 1.0)
    nt.links.new(tex.outputs['Color'], mix.inputs[7])
    nt.links.new(mix.outputs[2], bsdf.inputs['Base Color'])
    bump = nt.nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.3
    nt.links.new(tex.outputs['Color'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def two_sided():
    """A folha vê-se dos dois lados (MASK, cull off): a normal vira na face de trás, como em three.js e Godot.

    Só para a captura: o GLB não leva esta corrente de nós, fica o Principled simples.
    """
    for mat in bpy.data.materials:
        if not mat.name.startswith('folhagem') or not mat.use_nodes:
            continue
        nt = mat.node_tree
        if nt.nodes.get('captura_geometria'):
            continue
        bsdf = nt.nodes['Principled BSDF']
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        geo.name = 'captura_geometria'
        mul = nt.nodes.new('ShaderNodeMath')
        mul.name = 'captura_lado'
        mul.operation = 'MULTIPLY'
        mul.inputs[1].default_value = 2.0   # voltado para a câmara: 0 → 1; de costas: 1 → -1
        sub = nt.nodes.new('ShaderNodeMath')
        sub.name = 'captura_lado_sinal'
        sub.operation = 'SUBTRACT'
        sub.inputs[0].default_value = 1.0
        vec = nt.nodes.new('ShaderNodeVectorMath')
        vec.name = 'captura_normal'
        vec.operation = 'SCALE'
        nt.links.new(geo.outputs['Backfacing'], mul.inputs[0])
        nt.links.new(mul.outputs[0], sub.inputs[1])
        nt.links.new(geo.outputs['Normal'], vec.inputs[0])
        nt.links.new(sub.outputs[0], vec.inputs['Scale'])
        nt.links.new(vec.outputs['Vector'], bsdf.inputs['Normal'])


def set_world():
    world = bpy.data.worlds.get('captura_ceu') or bpy.data.worlds.new('captura_ceu')
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputWorld')
    bg = nt.nodes.new('ShaderNodeBackground')
    bg.inputs['Strength'].default_value = 1.35
    coord = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    stops = ramp.color_ramp.elements
    stops[0].position = 0.0
    stops[0].color = (*linear(0x8f9a86), 1.0)
    stops[1].position = 0.55
    stops[1].color = (*linear(FOG), 1.0)
    top = stops.new(0.95)
    top.color = (*linear(0x7f9bb5), 1.0)
    nt.links.new(coord.outputs['Generated'], sep.inputs['Vector'])
    nt.links.new(sep.outputs['Z'], ramp.inputs['Fac'])
    nt.links.new(ramp.outputs['Color'], bg.inputs['Color'])
    nt.links.new(bg.outputs['Background'], out.inputs['Surface'])


def set_light():
    lamp = bpy.data.objects.get('captura_sol')
    if lamp is None:
        lamp = bpy.data.objects.new('captura_sol', bpy.data.lights.new('captura_sol', 'SUN'))
        bpy.context.scene.collection.objects.link(lamp)
    data = lamp.data
    data.energy = 6.0
    data.color = linear(SUN)
    data.angle = math.radians(1.6)
    lamp.rotation_euler = Vector((0, 0, -1)).rotation_difference(SUN_DIR).to_euler()


def scale_bar(x):
    mat = bpy.data.materials.get('captura_escala')
    if mat is None:
        mat = bpy.data.materials.new('captura_escala')
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes['Principled BSDF']
        bsdf.inputs['Base Color'].default_value = (0.42, 0.41, 0.38, 1.0)
        bsdf.inputs['Roughness'].default_value = 0.75
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, 0.0, SCALE_BAR / 2))
    bar = bpy.context.object
    bar.name = 'captura_barra'
    bar.scale = (0.05, 0.05, SCALE_BAR / 2)
    bar.data.materials.append(mat)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, 0.0, SCALE_BAR * 0.91))
    arm = bpy.context.object
    arm.name = 'captura_barra_haste'
    arm.scale = (0.26, 0.05, 0.022)
    arm.data.materials.append(mat)


def camera(lo, hi, shot, aim=0.45):
    cam = bpy.data.objects.get('captura_camara')
    if cam is None:
        cam = bpy.data.objects.new('captura_camara', bpy.data.cameras.new('captura_camara'))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.lens_unit = 'FOV'
    cam.data.angle = math.radians(shot['fov'])
    cam.data.sensor_fit = 'HORIZONTAL'
    center = lo + (hi - lo) * Vector((0.5, aim, 0.5))
    size = hi - lo
    tan_h = math.tan(math.radians(shot['fov']) / 2)
    tan_v = tan_h * RES[1] / RES[0]
    dist = max(size.x * 0.5 / tan_h, size.z * 0.5 / tan_v) * 1.28 + size.y * 0.5
    dist *= shot.get('zoom', 1.0)
    yaw, pitch = math.radians(shot['yaw']), math.radians(shot['pitch'])
    pos = center + Vector((math.sin(yaw) * math.cos(pitch), -math.cos(yaw) * math.cos(pitch),
                           math.sin(pitch))) * dist
    pos.z += 1.30   # a câmara acima do chão, não deitada na relva
    cam.location = pos
    cam.rotation_euler = (center - pos).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = cam


def render_shot(shot, out, objects):
    clear_stage()
    placed, y = [], 0.0
    for row in shot['rows']:
        x, depth = 0.0, 0.0
        for pid in row:
            lods = (0, 1) if shot['lod'] is None else (shot['lod'],)
            for lod in lods:
                ob = objects[f'mapa_{pid}_a_LOD{lod}']
                ob.hide_render = False
                ob.location = (0.0, 0.0, 0.0)
                w = max(ob.dimensions.x, 0.2)
                d = max(ob.dimensions.y, 0.2)
                ob.location = (x + w / 2, y, 0.0)
                placed.append(ob)
                x += w + shot['gap']
                depth = max(depth, d)
            if shot['lod'] is None:
                x += 0.9   # um espaço entre pares, para o LOD0 e o LOD1 se lerem como par
        y -= depth + 1.5
    for ob in objects.values():
        if ob not in placed:
            ob.hide_render = True

    bpy.context.view_layer.update()   # os limites vêem as posições novas, não as do .blend
    lo, hi = bounds(placed)
    radius = max((hi - lo).x, (hi - lo).y) / 2
    bpy.ops.mesh.primitive_plane_add(size=radius * 22, location=((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, -0.004))
    plane = bpy.context.object
    plane.name = 'captura_chao'
    plane.data.materials.append(grass_material())
    scale_bar(lo.x - 0.5)
    camera(lo, hi, shot, shot.get('aim', 0.45))

    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 40
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.015
    try:
        sc.cycles.use_denoising = True
    except AttributeError:
        pass
    sc.render.resolution_x, sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.filepath = os.path.join(out, shot['name'] + '.png')
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.compression = 60
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.view_settings.exposure = 0.85
    bpy.ops.render.render(write_still=True)
    print('render_vegetation:', sc.render.filepath)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    if len(argv) not in (2, 3):
        raise SystemExit('uso: python art/environment/src/render_vegetation.py <vegetation.blend> <renders/> [captura]')
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(argv[0]))
    out = os.path.abspath(argv[1])
    os.makedirs(out, exist_ok=True)
    two_sided()
    set_world()
    set_light()
    only = argv[2] if len(argv) == 3 else None
    objects = scene_objects()
    for shot in SHOTS:
        if only is None or shot['name'] == only:
            render_shot(shot, out, objects)


main()
