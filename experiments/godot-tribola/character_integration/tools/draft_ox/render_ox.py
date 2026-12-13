"""Draft ox: Cycles previews (side, three-quarter, front) of a .blend, optionally at a frame of an action.
    python render_ox.py -- <in.blend> <out_prefix> [object] [action] [frame,...]
"""
import bpy, sys, math
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, prefix = args[0], args[1]
obj = args[2] if len(args) > 2 else "OX_LOD0"
action = args[3] if len(args) > 3 else ""
frames = [int(f) for f in args[4].split(",")] if len(args) > 4 else [1]
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene
for o in sc.objects:
    if o.type == 'MESH':
        o.hide_render = o.name != obj
arm = next((o for o in sc.objects if o.type == 'ARMATURE'), None)
if arm and action:
    arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions[action]
    if hasattr(arm.animation_data, "action_slot") and bpy.data.actions[action].slots:
        arm.animation_data.action_slot = bpy.data.actions[action].slots[0]
sc.render.engine = 'CYCLES'
sc.cycles.samples = 24
sc.cycles.device = 'CPU'
sc.render.resolution_x, sc.render.resolution_y = 720, 450
sc.render.image_settings.file_format = 'JPEG'
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.44, 0.47, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); sc.collection.objects.link(sun)
sun.data.energy = 3.5; sun.rotation_euler = (math.radians(50), 0, math.radians(35))
bpy.ops.mesh.primitive_plane_add(size=12); bpy.context.object.name = "ground"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 50
views = {"side": (Vector((4.6, 0, 0.9)), Vector((0, 0, 0.75))), "34": (Vector((3.0, -3.4, 1.5)), Vector((0, 0, 0.75))),
         "front": (Vector((0, -4.6, 1.0)), Vector((0, 0, 0.8)))}
for f in frames:
    sc.frame_set(f)
    for name, (pos, at) in views.items():
        cam.location = pos
        cam.rotation_euler = (at - pos).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = f"{prefix}_{name}_{f:03d}.jpg"
        bpy.ops.render.render(write_still=True)
