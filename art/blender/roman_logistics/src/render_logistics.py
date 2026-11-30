"""Renders the three review views (distant, medium, close) of the logistics set from the saved .blend.

  blender -b art/blender/roman_logistics/roman_logistics.blend -P render_logistics.py -- <output dir> [samples]

The cameras and the bench lighting live in the .blend (collection «bench»), so a render can be reproduced without
touching the export meshes.
"""
import os
import sys

import bpy

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT = ARGS[0]
SAMPLES = int(ARGS[1]) if len(ARGS) > 1 else 48
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = 1200
scene.render.resolution_y = 800
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'

# The .blend keeps every reusable piece at the origin for export; for the cart views only the cart is shown, or
# the standalone wheel, sack, amphora, crate and rope would sit inside it.
for ob in bpy.data.objects:
    if ob.name.startswith('log_'):
        ob.hide_render = ob.name != 'log_cart_LOD0'

for cam, name in (('cam_distant', 'logistics-distant'), ('cam_medium', 'logistics-medium'),
                  ('cam_close', 'logistics-close')):
    for ob in bpy.data.objects:
        if ob.name.startswith('log_'):
            ob.hide_render = ob.name != 'log_cart_LOD0'
    scene.camera = bpy.data.objects[cam]
    scene.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', scene.render.filepath)
