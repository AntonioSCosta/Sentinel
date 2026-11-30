"""Exports the six environment pieces (both LODs) from the saved .blend to individual GLBs.

  blender -b lusitanian_environment.blend -P export_environment.py -- <output dir>

Each GLB holds env_<id>_LOD0 and env_<id>_LOD1 at the ground pivot, with PBR materials and embedded textures. Texture
compression and the measurements are done afterwards by tools/lusitanian-assets.mjs.
"""
import os
import sys

import bpy

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT_DIR = ARGS[0]
os.makedirs(OUT_DIR, exist_ok=True)

PIECES = ('cork_oak', 'iberian_oak', 'heather', 'fern', 'granite_boulder', 'granite_outcrop')

for piece in PIECES:
    names = [f'env_{piece}_LOD0', f'env_{piece}_LOD1']
    roots = [bpy.data.objects[n] for n in names if n in bpy.data.objects]
    if not roots:
        sys.exit(f'export_environment: missing {names}')
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    for ob in roots:
        ob.hide_render = False
        ob.select_set(True)
    bpy.context.view_layer.objects.active = roots[0]
    path = os.path.join(OUT_DIR, f'{piece}.glb')
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_apply=True,
        export_texcoords=True, export_normals=True, export_tangents=False, export_vertex_color='NONE',
        export_materials='EXPORT', export_image_format='AUTO', export_cameras=False, export_lights=False,
        export_animations=False, export_extras=False)
    print('exported', path, names)
