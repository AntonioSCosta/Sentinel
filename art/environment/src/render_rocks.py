"""Renderiza as capturas de aprovação da biblioteca de granito a partir de art/environment/rocks.blend.

  python art/environment/src/render_rocks.py art/environment/rocks.blend art/environment/renders [captura]
  (ou: blender -b art/environment/rocks.blend -P art/environment/src/render_rocks.py -- <renders>)

Luz e ambiente como em Tribola: sol baixo e quente (0xffdcae), céu de nevoeiro azul-cinza (0xb7c2bf) e o chão
de erva da serra (a textura terrain_grass que o jogo usa, com o tom do jogo). Cycles na CPU: não precisa de GPU.
Uma barra de 1,70 m marca a escala em todas as capturas.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

SUN_DIR = Vector((-0.55, 0.62, 0.56)).normalized()   # como em src/game.js: a luz vem daqui
FOG = 0xb7c2bf                                         # o nevoeiro da Beira
SUN = 0xffdcae
GRASS_TINT = 0xcadf96                                   # o tom do terreno em src/materials.js, aberto para a luz do sol
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
GRASS = os.path.join(REPO, 'assets', 'textures', 'terrain_grass', 'color_1k.jpg')
SCALE_BAR = 1.70   # m: a altura de um homem, para ler o tamanho das pedras

# o que cada captura mostra: linhas de peças no chão (ids), a câmara e o LOD
SHOTS = [
    dict(name='rochas', rows=[['rocha_01', 'rocha_02', 'rocha_03'], ['rocha_04', 'rocha_05', 'rocha_06']],
         lod=0, fov=44.0, yaw=26.0, pitch=13.0, gap=0.55),
    dict(name='detalhes', rows=[['detalhe_pedra_01', 'detalhe_pedra_02', 'detalhe_cascalho', 'detalhe_laje']],
         lod=0, fov=38.0, yaw=28.0, pitch=15.0, gap=0.30),
    dict(name='formacoes', rows=[['formacao_tor', 'formacao_blocos', 'formacao_crista']],
         lod=0, fov=44.0, yaw=34.0, pitch=13.0, gap=0.9),
    dict(name='lod0-lod1', rows=[['rocha_01', 'rocha_04'], ['rocha_02', 'formacao_tor']],
         lod=None, fov=42.0, yaw=26.0, pitch=15.0, gap=0.45),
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
    tex.image = bpy.data.images.load(GRASS)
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


def set_world():
    """O ceu da Beira: nevoeiro no horizonte, azul-cinza em cima, como o domo do céu em src/game.js."""
    world = bpy.data.worlds.get('captura_ceu') or bpy.data.worlds.new('captura_ceu')
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputWorld')
    bg = nt.nodes.new('ShaderNodeBackground')
    bg.inputs['Strength'].default_value = 1.35   # the haze lifts the shadows without flattening the forms
    coord = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    stops = ramp.color_ramp.elements
    stops[0].position = 0.0
    stops[0].color = (*linear(0x8f9a86), 1.0)    # the ground the sky meets below the horizon
    stops[1].position = 0.55
    stops[1].color = (*linear(FOG), 1.0)         # the mist at the horizon
    top = stops.new(0.95)
    top.color = (*linear(0x7f9bb5), 1.0)          # the blue-grey above the mist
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
    data.angle = math.radians(1.6)   # a low sun through haze: a short, soft shadow
    lamp.rotation_euler = Vector((0, 0, -1)).rotation_difference(SUN_DIR).to_euler()


def scale_bar(x):
    """Barra de 1,70 m: dá a escala sem precisar de texto."""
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


def camera(lo, hi, fov_deg, yaw_deg, pitch_deg):
    cam = bpy.data.objects.get('captura_camara')
    if cam is None:
        cam = bpy.data.objects.new('captura_camara', bpy.data.cameras.new('captura_camara'))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.lens_unit = 'FOV'
    cam.data.angle = math.radians(fov_deg)
    cam.data.sensor_fit = 'HORIZONTAL'
    center = (lo + hi) / 2
    size = hi - lo
    tan_h = math.tan(math.radians(fov_deg) / 2)
    tan_v = tan_h * RES[1] / RES[0]
    dist = max(size.x * 0.5 / tan_h, size.z * 0.5 / tan_v) * 1.28 + size.y * 0.5
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    pos = center + Vector((math.sin(yaw) * math.cos(pitch), -math.cos(yaw) * math.cos(pitch),
                           math.sin(pitch))) * dist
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
                ob.location = (0.0, 0.0, 0.0)   # width from the object's own dimensions, measured at the origin
                w = max(ob.dimensions.x, 0.2)
                d = max(ob.dimensions.y, 0.2)
                ob.location = (x + w / 2, y, 0.0)
                placed.append(ob)
                x += w + shot['gap']
                depth = max(depth, d)
            if shot['lod'] is None:
                x += 0.9   # a gap between pairs, so LOD0 and LOD1 read as a pair
        y -= depth + 1.5   # the next row sits just behind, so the pieces read bigger in frame
    for ob in objects.values():
        if ob not in placed:
            ob.hide_render = True

    bpy.context.view_layer.update()   # the bounds must see the new positions, not the ones in the .blend
    lo, hi = bounds(placed)
    radius = max((hi - lo).x, (hi - lo).y) / 2
    bpy.ops.mesh.primitive_plane_add(size=radius * 22, location=((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, -0.004))
    plane = bpy.context.object
    plane.name = 'captura_chao'
    plane.data.materials.append(grass_material())
    scale_bar(lo.x - 0.5)
    camera(lo, hi, shot['fov'], shot['yaw'], shot['pitch'])

    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 48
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
    print('render_rocks:', sc.render.filepath)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    if len(argv) not in (2, 3):
        raise SystemExit('uso: python art/environment/src/render_rocks.py <rocks.blend> <renders/> [captura]')
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(argv[0]))
    out = os.path.abspath(argv[1])
    os.makedirs(out, exist_ok=True)
    set_world()
    set_light()
    only = argv[2] if len(argv) == 3 else None
    objects = scene_objects()
    for shot in SHOTS:
        if only is None or shot['name'] == only:
            render_shot(shot, out, objects)


main()
