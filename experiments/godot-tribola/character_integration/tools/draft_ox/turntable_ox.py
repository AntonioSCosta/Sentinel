"""Draft ox: render an action as a frame sequence from one view (Cycles, for review videos).
    python turntable_ox.py -- <in.blend> <out_dir> <action> <view: side|34|front|low> [step]
"""
import bpy, sys, math, os
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, out, action, view = a[0], a[1], a[2], a[3]
step = int(a[4]) if len(a) > 4 else 1
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene
for o in sc.objects:
    if o.type == 'MESH':
        o.hide_render = o.name != "OX_LOD0"
arm = bpy.data.objects["OxRig"]
act = bpy.data.actions[action]
arm.animation_data.action = act
n = int(act.frame_range[1])
sc.render.engine = 'CYCLES'; sc.cycles.samples = 10; sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = 640, 400
sc.render.image_settings.file_format = 'JPEG'
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.44, 0.47, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); sc.collection.objects.link(sun)
sun.data.energy = 3.5; sun.rotation_euler = (math.radians(50), 0, math.radians(35))
bpy.ops.mesh.primitive_plane_add(size=14)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
views = {"side": (Vector((4.4, 0, 0.8)), Vector((0, 0, 0.7))), "34": (Vector((2.9, -3.2, 1.3)), Vector((0, 0, 0.7))),
         "front": (Vector((0.4, -4.4, 0.9)), Vector((0, 0, 0.8))), "low": (Vector((2.2, -2.0, 0.35)), Vector((0, 0.2, 0.55)))}
pos, at = views[view]
cam.location = pos
cam.rotation_euler = (at - pos).to_track_quat('-Z', 'Y').to_euler()
os.makedirs(out, exist_ok=True)
for i, f in enumerate(range(1, n, step)):
    sc.frame_set(f)
    sc.render.filepath = os.path.join(out, f"f{i:04d}.jpg")
    bpy.ops.render.render(write_still=True)
