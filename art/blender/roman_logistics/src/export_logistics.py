"""Exports each logistics piece (both LODs) from the saved .blend to its own GLB.

  blender -b art/blender/roman_logistics/roman_logistics.blend -P export_logistics.py -- <output dir>

Each GLB contains the two LOD nodes of one piece (`log_<id>_LOD0`, `log_<id>_LOD1`) at the origin, so a consumer can
hide one and show the other. glTF 2.0 binary, Y up, meshes + materials + vertex colours only. Texture compression and
the measurements are done afterwards by tools/logistics-assets.mjs (no game-side dependencies in the .blend).
"""
import os
import sys

import bpy

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT_DIR = ARGS[0]
os.makedirs(OUT_DIR, exist_ok=True)

PIECES = ('cart', 'wheel', 'sack_grain', 'amphora_dressel1', 'crate', 'rope_coil', 'yoke')

for piece in PIECES:
    names = [f'log_{piece}_LOD0', f'log_{piece}_LOD1']
    roots = [bpy.data.objects[n] for n in names if n in bpy.data.objects]
    if not roots:
        sys.exit(f'export_logistics: missing {names}')
    # the cart keeps its wheels and cargo as child nodes; they must travel with it
    objs = roots + [c for r in roots for c in r.children_recursive]
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    for ob in objs:
        ob.hide_render = False
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, f'{piece}.glb')
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_apply=True,
        export_texcoords=True, export_normals=True, export_tangents=False, export_vertex_color='NONE',
        export_materials='EXPORT', export_image_format='AUTO', export_cameras=False, export_lights=False,
        export_animations=False, export_extras=False)
    print('exported', path, names)
