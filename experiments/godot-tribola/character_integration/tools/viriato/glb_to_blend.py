"""Import a GLB into an empty scene, save it as .blend and write its images as PNG (headless bpy).

usage: python glb_to_blend.py <in.glb> <out.blend> [<textures dir>]"""
import os
import sys

import bpy

src, out = sys.argv[sys.argv.index("--") + 1:][:2] if "--" in sys.argv else sys.argv[1:3]
tex = (sys.argv[sys.argv.index("--") + 3:] if "--" in sys.argv else sys.argv[3:])[:1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
if tex:
    os.makedirs(tex[0], exist_ok=True)
    for im in bpy.data.images:
        if im.size[0]:
            im.filepath_raw = os.path.join(os.path.abspath(tex[0]), bpy.path.clean_name(im.name) + ".png")
            im.file_format = "PNG"
            im.save()
            print("IMAGE", im.name, tuple(im.size))
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
print("WROTE", out)
