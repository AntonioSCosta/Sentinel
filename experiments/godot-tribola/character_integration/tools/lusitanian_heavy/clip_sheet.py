"""Contact sheet of a rigged GLB's clips: N evenly spaced frames per clip, 3/4 front view (Cycles CPU, headless bpy).

usage: python clip_sheet.py <in.glb> <out.jpg> [--clips A,B] [--n 5] [--px 320] [--view front|side|three]
One row per clip; prints the clip names and frame ranges. Also usable for single poses (--n 1)."""
import argparse
import math
import os
import tempfile

import bpy
from mathutils import Vector
from PIL import Image, ImageDraw

ap = argparse.ArgumentParser()
ap.add_argument("glb")
ap.add_argument("out")
ap.add_argument("--clips", default="")
ap.add_argument("--n", type=int, default=5)
ap.add_argument("--px", type=int, default=320)
ap.add_argument("--view", default="three")
ap.add_argument("--zoom", type=float, default=2.3)
ap.add_argument("--zc", type=float, default=0.95, help="camera height")
ap.add_argument("--follow", action="store_true", help="keep the hips centred (root motion clips)")
a = ap.parse_args()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a.glb)
sc = bpy.context.scene
arm = next(o for o in sc.objects if o.type == "ARMATURE")
acts = {x.name: x for x in bpy.data.actions}
names = [c for c in a.clips.split(",") if c] or sorted(acts)
print("CLIPS", {n: tuple(acts[n].frame_range) for n in sorted(acts)})

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 12
sc.cycles.use_denoising = True
sc.render.resolution_x = sc.render.resolution_y = a.px
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sc.view_settings.view_transform = "Standard"
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
sc.collection.objects.link(sun)
bpy.ops.mesh.primitive_plane_add(size=6)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = a.zoom
sc.collection.objects.link(cam)
sc.camera = cam
yaw = {"front": 0, "side": 90, "three": 35, "back": 180}[a.view]
tmp = tempfile.mkdtemp()
rows = []
for spec in names:
    n, _, fixed = spec.partition("@")
    act = acts[n]
    arm.animation_data_create()
    arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_suggested_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    f0, f1 = act.frame_range
    frames = [int(fixed)] if fixed else \
        [round(f0 + (f1 - f0) * i / max(1, a.n - 1)) for i in range(a.n)] if a.n > 1 else [round(f0)]
    row = []
    for f in frames:
        sc.frame_set(int(f))
        hips = arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head
        c = Vector((hips.x, hips.y, a.zc)) if a.follow else Vector((0, 0, a.zc))
        r = math.radians(yaw)
        cam.location = c + Vector((math.sin(r) * 6, -math.cos(r) * 6, 0.1))
        cam.rotation_euler = (math.radians(90), 0, r)
        p = os.path.join(tmp, f"{n}_{f}.png")
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        im = Image.open(p).convert("RGB")
        ImageDraw.Draw(im).text((6, 6), f"{n} f{int(f)}", fill=(0, 0, 0))
        row.append(im)
    rows.append(row)
if all(len(r) == 1 for r in rows):  # single poses: lay them out in one row
    rows = [[r[0] for r in rows]]
W = max(len(r) for r in rows) * a.px
sheet = Image.new("RGB", (W, len(rows) * a.px), "white")
for j, r in enumerate(rows):
    for i, im in enumerate(r):
        sheet.paste(im, (i * a.px, j * a.px))
sheet.save(a.out, quality=85)
print("WROTE", a.out)
