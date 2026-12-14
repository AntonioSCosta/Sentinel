"""Close-up review renders of the Viriato body at rest (Cycles CPU, headless bpy).

usage: python closeups.py <in.glb> <out_prefix> [--shots belt,dagger,...] [--px 600] [--frame N --action NAME]
Writes <out_prefix>_<shot>.jpg. Character faces -Y, left at +X (Blender axes)."""
import argparse
import math
import sys

import bpy
from mathutils import Vector

SHOTS = {  # name: (camera, target, lens)
    "full_front": ((0, -5.2, 0.95), (0, 0, 0.9), 50), "full_back": ((0, 5.2, 0.95), (0, 0, 0.9), 50),
    "full_34": ((3.4, -3.9, 1.2), (0, 0, 0.9), 50), "full_side": ((5.2, 0, 0.95), (0, 0, 0.9), 50),
    "belt": ((0.05, -0.95, 1.0), (0.04, -0.1, 0.93), 50), "dagger": ((0.55, -0.75, 1.0), (0.12, -0.08, 0.93), 50),
    "back": ((0.0, 1.55, 1.42), (0, 0.1, 1.3), 50), "hair34": ((0.75, 1.0, 1.62), (0, 0.05, 1.5), 50),
    "face": ((0, -0.62, 1.63), (0, -0.05, 1.61), 50), "face34": ((0.42, -0.46, 1.64), (0, -0.03, 1.61), 50),
    "rwrist": ((-0.62, -0.55, 1.38), (-0.63, 0.0, 1.36), 50), "lwrist": ((0.62, -0.55, 1.38), (0.63, 0.0, 1.36), 50),
    "goat": ((0.55, -0.9, 1.6), (0.2, 0.0, 1.38), 50),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("glb")
    ap.add_argument("prefix")
    ap.add_argument("--shots", default=",".join(SHOTS))
    ap.add_argument("--px", type=int, default=600)
    ap.add_argument("--action", default="")
    ap.add_argument("--frame", type=int, default=0)
    ap.add_argument("--shape", action="append", default=[], help="shape key value, e.g. Grip_Left=1")
    a = ap.parse_args(argv)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=a.glb)
    sc = bpy.context.scene
    for kv in a.shape:
        k, v = kv.split("=")
        for o in sc.objects:
            if o.type == "MESH" and o.data.shape_keys and k in o.data.shape_keys.key_blocks:
                o.data.shape_keys.key_blocks[k].value = float(v)
    arm = next((o for o in sc.objects if o.type == "ARMATURE"), None)
    if arm and arm.animation_data:
        arm.animation_data.action = bpy.data.actions[a.action] if a.action else None
    if a.action:
        sc.frame_set(a.frame)
    elif arm:  # rest pose: no clip applied
        arm.data.pose_position = "REST"
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 32
    sc.cycles.device = "CPU"
    sc.render.image_settings.file_format = "JPEG"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.37, 0.38, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(48), 0, math.radians(28))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name in a.shots.split(","):
        pos, at, lens = SHOTS[name]
        full = name.startswith("full")
        sc.render.resolution_x = a.px if not full else int(a.px * 0.62)
        sc.render.resolution_y = a.px
        cam.data.lens = lens
        cam.location = Vector(pos)
        cam.rotation_euler = (Vector(at) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{a.prefix}_{name}.jpg"
        bpy.ops.render.render(write_still=True)


main()
