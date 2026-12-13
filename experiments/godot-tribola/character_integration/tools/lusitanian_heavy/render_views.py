"""Orthographic front / side / back review renders of a GLB (Cycles CPU, headless bpy).

usage: python render_views.py <in.glb> <out_prefix> [--frame N] [--action NAME] [--px 1024]
Writes <out_prefix>_front.png, _side.png, _back.png and prints triangle count and bounding box."""
import argparse
import math

import bpy
from mathutils import Vector

ap = argparse.ArgumentParser()
ap.add_argument("glb")
ap.add_argument("out")
ap.add_argument("--frame", type=int, default=None)
ap.add_argument("--action", default=None)
ap.add_argument("--px", type=int, default=1024)
ap.add_argument("--views", default="front,side,back")
a = ap.parse_args()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a.glb)
sc = bpy.context.scene
meshes = [o for o in sc.objects if o.type == "MESH" and not o.hide_render and o.users_collection and o.name != "Icosphere"]
arms = [o for o in sc.objects if o.type == "ARMATURE"]
if arms and not a.action:  # importer assigns the first clip: show the rest pose
    arms[0].animation_data_clear()
    for pb in arms[0].pose.bones:
        pb.matrix_basis.identity()
if a.action and arms:
    arms[0].animation_data_create()
    arms[0].animation_data.action = bpy.data.actions[a.action]
if a.frame is not None:
    sc.frame_set(a.frame)
dg = bpy.context.evaluated_depsgraph_get()
tris, lo, hi = 0, Vector((1e9,) * 3), Vector((-1e9,) * 3)
for o in meshes:
    e = o.evaluated_get(dg)
    m = e.to_mesh()
    m.calc_loop_triangles()
    tris += len(m.loop_triangles)
    for v in m.vertices:
        p = o.matrix_world @ v.co
        lo, hi = Vector(map(min, lo, p)), Vector(map(max, hi, p))
    e.to_mesh_clear()
print(f"TRIANGLES {tris}")
print(f"BBOX min {tuple(round(x, 4) for x in lo)} max {tuple(round(x, 4) for x in hi)} size {tuple(round(x, 4) for x in hi - lo)}")

c = (lo + hi) / 2
size = hi - lo
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 24
sc.cycles.use_denoising = True
sc.render.resolution_x = sc.render.resolution_y = a.px
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sc.view_settings.view_transform = "Standard"
for rot, en in (((50, 0, 30), 3.0), ((60, 0, 200), 1.5)):
    l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    l.data.energy = en
    l.rotation_euler = [math.radians(x) for x in rot]
    sc.collection.objects.link(l)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = max(size.x, size.y, size.z) * 1.08
sc.collection.objects.link(cam)
sc.camera = cam
d = max(size) * 3
# glTF import: +Y up becomes +Z; model faces -Y in Blender (glTF +Z forward)
views = {"front": (Vector((0, -d, 0)), (90, 0, 0)), "side": (Vector((d, 0, 0)), (90, 0, 90)),
         "back": (Vector((0, d, 0)), (90, 0, 180))}
for name in a.views.split(","):
    off, rot = views[name]
    cam.location = c + off
    cam.rotation_euler = [math.radians(x) for x in rot]
    sc.render.filepath = f"{a.out}_{name}.png"
    bpy.ops.render.render(write_still=True)
