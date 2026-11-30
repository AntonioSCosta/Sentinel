"""Exports the draft ox (both LODs, one skeleton, Idle and Walk clips) from draft_team.blend.

  blender -b art/blender/roman_logistics/draft_team.blend -P export_draft.py -- <output dir>

The two LOD meshes share the skeleton, so a game can swap LOD0/LOD1 on the same animated rig. glTF 2.0 binary,
Y up, front +Z. Texture compression and measurement happen afterwards in tools/logistics-assets.mjs.
"""
import os
import sys

import bpy

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT_DIR = ARGS[0]
os.makedirs(OUT_DIR, exist_ok=True)

arm = bpy.data.objects.get('ox_rig')
if arm is None:
    sys.exit('export_draft: ox_rig not found')

for ob in bpy.context.view_layer.objects:
    ob.select_set(False)
arm.select_set(True)
for ob in arm.children_recursive:
    ob.select_set(True)
bpy.context.view_layer.objects.active = arm

for act in bpy.data.actions:
    act.use_fake_user = True

path = os.path.join(OUT_DIR, 'ox.glb')
kwargs = dict(
    filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_apply=False,
    export_texcoords=True, export_normals=True, export_tangents=False, export_vertex_color='NONE',
    export_materials='EXPORT', export_image_format='AUTO', export_cameras=False, export_lights=False,
    export_animations=True, export_nla_strips=False, export_frame_range=False, export_skins=True,
    export_def_bones=False, export_extras=False)
try:
    bpy.ops.export_scene.gltf(export_animation_mode='ACTIONS', **kwargs)
except TypeError:
    bpy.ops.export_scene.gltf(**kwargs)
print('exported', path, 'actions', [a.name for a in bpy.data.actions])
