"""Assembles the approved cart, the yoke and two oxen, then renders the review and tactical views.

  blender -b art/blender/roman_logistics/roman_logistics.blend -P render_team.py -- <out dir> <ox.glb> [soldier.glb] [samples]

The ox is imported from the exported GLB, so these renders check the shipped asset rather than the .blend.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT = ARGS[0]
OX_GLB = ARGS[1]
SOLDIER = ARGS[2] if len(ARGS) > 2 and ARGS[2].endswith('.glb') else None
SAMPLES = int(ARGS[3]) if len(ARGS) > 3 else (int(ARGS[2]) if len(ARGS) > 2 and ARGS[2].isdigit() else 32)
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = 1400
scene.render.resolution_y = 900
scene.render.image_settings.file_format = 'PNG'

# --- hide the standalone export pieces; keep the loaded cart
for ob in bpy.data.objects:
    if ob.name.startswith('log_'):
        ob.hide_render = ob.name != 'log_cart_LOD0'

cart = bpy.data.objects['log_cart_LOD0']

# --- the yoke sits on the drawbar tip
YOKE = Vector((0.0, -2.975, 0.897))
yoke = bpy.data.objects.get('log_yoke_LOD0')
if yoke:
    yoke.hide_render = False
    yoke.location = YOKE

# --- two oxen, imported twice from the shipped GLB so the render checks what the pack delivers
def import_ox(x):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OX_GLB)
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    for o in new:
        if o.type == 'MESH' and o.name.endswith('LOD1'):
            o.hide_render = True
    for r in roots:
        r.location = (x, -2.325, 0.0)
    return new

import_ox(-0.52)
import_ox(0.52)

# --- a Sentinel legionary for scale: 1.725 m Quaternius body, neutral clay so the silhouette reads
if SOLDIER:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=SOLDIER)
    new = [o for o in bpy.data.objects if o not in before]
    mat = bpy.data.materials.new('M_scale_soldier')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (0.40, 0.36, 0.31, 1)
    bsdf.inputs['Roughness'].default_value = 0.9
    for o in new:
        if o.type == 'MESH':
            o.data.materials.clear()
            o.data.materials.append(mat)
        if o.parent is None:
            o.location = (1.75, -0.55, 0.0)
    # relax the reference body out of its T-pose so the scale comparison reads like a standing man: rotate each upper
    # arm about the world's forward axis (through the shoulder), which is independent of the bone's local roll
    from mathutils import Matrix
    for o in new:
        if o.type != 'ARMATURE':
            continue
        forward = o.matrix_world.to_3x3().inverted() @ Vector((0.0, 1.0, 0.0))
        for side, sign in (('l', 1), ('r', -1)):
            pb = o.pose.bones.get(f'upperarm_{side}')
            if not pb:
                continue
            head = pb.matrix.translation.copy()
            swing = (Matrix.Translation(head) @ Matrix.Rotation(math.radians(sign * 78), 4, forward)
                     @ Matrix.Translation(-head))
            pb.matrix = swing @ pb.matrix
            bpy.context.view_layer.update()

# --- bench lighting, same recipe as the cart bench
if 'bench_ground' not in bpy.data.objects:
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = 'bench_ground'
    mat = bpy.data.materials.new('M_bench_ground_team')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (0.30, 0.29, 0.22, 1)
    bsdf.inputs['Roughness'].default_value = 0.95
    ground.data.materials.append(mat)

world = bpy.data.worlds.new('team_world')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.56, 0.62, 0.70, 1)
world.node_tree.nodes['Background'].inputs['Strength'].default_value = 1.0
scene.world = world

sun = bpy.data.lights.new('team_sun', 'SUN')
sun.energy = 3.0
sun.angle = math.radians(2.5)
sun.color = (1.0, 0.96, 0.90)
so = bpy.data.objects.new('team_sun', sun)
so.rotation_euler = Vector((0.55, 0.45, -0.70)).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(so)

fill = bpy.data.lights.new('team_fill', 'AREA')
fill.energy = 900
fill.size = 9.0
fo = bpy.data.objects.new('team_fill', fill)
fo.location = (-7.0, 6.0, 8.0)
fo.rotation_euler = Euler((math.radians(46), 0, math.radians(52)))
scene.collection.objects.link(fo)

VIEWS = {
    'team-distant': ((-11.0, -13.5, 6.4), 55, (0.0, -1.6, 1.0)),
    'team-medium': ((-6.7, -8.2, 4.0), 58, (0.0, -1.7, 1.05)),
    'team-close': ((-4.4, -5.4, 2.7), 55, (0.0, -1.9, 1.15)),
    'team-front': ((-1.0, -8.6, 2.2), 60, (0.0, -1.9, 1.1)),
}
if SOLDIER:
    VIEWS['scale-soldier'] = ((-2.6, -6.4, 2.1), 62, (0.4, -1.5, 1.0))

# optional fifth argument: a comma-separated list of views to render (a quick check while posing the reference body)
ONLY = [v for v in (ARGS[4].split(',') if len(ARGS) > 4 and not ARGS[4].isdigit() else []) if v]
if ONLY:
    VIEWS = {k: v for k, v in VIEWS.items() if k in ONLY}

for name, (loc, lens, look) in VIEWS.items():
    cam_data = bpy.data.cameras.new(name)
    cam_data.lens = lens
    cam = bpy.data.objects.new(name, cam_data)
    cam.location = loc
    cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', scene.render.filepath)

# --- tactical frame: the tactical prototype camera (38° fov, 110 m, 54° pitch), which is the framing O Vau uses
cam_data = bpy.data.cameras.new('cam_tactical')
cam_data.lens = 50
cam_data.angle = math.radians(38)
cam = bpy.data.objects.new('cam_tactical', cam_data)
pitch, dist = 0.95, 110.0
target = Vector((0.0, -1.8, 0.0))
cam.location = target + Vector((0.0, math.sin(pitch) * dist, math.cos(pitch) * dist))
cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x = 1600
scene.render.resolution_y = 900
scene.render.filepath = os.path.join(OUT, 'team-tactical-ovau.png')
bpy.ops.render.render(write_still=True)
print('rendered', scene.render.filepath)
