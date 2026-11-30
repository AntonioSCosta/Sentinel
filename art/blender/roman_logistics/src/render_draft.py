"""Review renders for the draft ox: profile, three-quarter and close head.

  blender -b art/blender/roman_logistics/draft_team.blend -P render_draft.py -- <out dir> [samples]
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT = ARGS[0]
SAMPLES = int(ARGS[1]) if len(ARGS) > 1 else 32
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = 1200
scene.render.resolution_y = 800
scene.render.image_settings.file_format = 'PNG'

# bench: ground, sky, key/fill/rim — same recipe as the cart bench so the two read as one set
if 'bench_ground' not in bpy.data.objects:
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = 'bench_ground'
    mat = bpy.data.materials.new('M_bench_ground')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (0.21, 0.19, 0.155, 1)
    bsdf.inputs['Roughness'].default_value = 0.92
    ground.data.materials.append(mat)

world = bpy.data.worlds.new('bench_world')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.58, 0.64, 0.72, 1)
world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.95
scene.world = world

sun = bpy.data.lights.new('bench_sun', 'SUN')
sun.energy = 2.9
sun.angle = math.radians(2.0)
sun.color = (1.0, 0.965, 0.92)
so = bpy.data.objects.new('bench_sun', sun)
so.rotation_euler = Vector((0.52, 0.52, -0.68)).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(so)

fill = bpy.data.lights.new('bench_fill', 'AREA')
fill.energy = 420
fill.size = 5.0
fo = bpy.data.objects.new('bench_fill', fill)
fo.location = (-3.2, 2.6, 3.4)
fo.rotation_euler = Euler((math.radians(52), 0, math.radians(52)))
scene.collection.objects.link(fo)

rim = bpy.data.lights.new('bench_rim', 'AREA')
rim.energy = 170
rim.size = 3.0
rim.color = (0.80, 0.88, 1.0)
ro = bpy.data.objects.new('bench_rim', rim)
ro.location = (2.6, -1.4, 3.2)
ro.rotation_euler = Euler((math.radians(48), 0, math.radians(-128)))
scene.collection.objects.link(ro)

# only LOD0 is shown, and only the ox
for ob in bpy.data.objects:
    if ob.name.startswith('log_ox'):
        ob.hide_render = ob.name != 'log_ox_LOD0'
    # the build leaves the Walk action on the rig: clear it so the reference renders show the rest pose
    if ob.type == 'ARMATURE' and ob.animation_data:
        ob.animation_data.action = None
        for pb in ob.pose.bones:
            pb.matrix_basis.identity()
scene.frame_set(1)

VIEWS = {
    'ox-profile': ((-4.6, 0.0, 1.15), 62, (0, 0, 0.92)),
    'ox-three': ((-3.4, -3.0, 1.75), 58, (0, -0.1, 0.95)),
    'ox-close': ((-1.9, -2.6, 1.6), 70, (0, -0.85, 1.30)),
}
for name, (loc, lens, look) in VIEWS.items():
    cam_data = bpy.data.cameras.new(name)
    cam_data.lens = lens
    cam = bpy.data.objects.new(name, cam_data)
    cam.location = loc
    direction = Vector(look) - Vector(loc)
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', scene.render.filepath)
