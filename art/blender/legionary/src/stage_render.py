"""Stage 4 — final renders for visual approval."""

import math
import os
import sys
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from lib import io as BIO
from lib import mats
from lib import render as R

BUILD = os.environ.get("LEGIONARY_OUT", "/tmp/legionary")
OUT = os.path.join(BUILD, "renders")
os.makedirs(OUT, exist_ok=True)

BIO.load(os.path.join(BUILD, "03_gear.blend"))

# Hide helper meshes that should never appear
for name in ("BodyCut", "BodyCut.001"):
    ob = bpy.data.objects.get(name)
    if ob:
        ob.hide_render = True
        ob.hide_viewport = True

# Hide lights/floor/wall from previous stages
for ob in list(bpy.data.objects):
    if ob.type == 'LIGHT' or ob.name.startswith("studio_"):
        ob.hide_render = True
        ob.hide_viewport = True

# Ensure a visible ground and background
R.studio()
R.floor_and_wall()

# ------------------------------ cameras ----------------------------------
def make_cam(name, loc, target, lens=75):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    ob = bpy.data.objects.new(name, cd)
    ob.location = Vector(loc)
    d = Vector(target) - ob.location
    ob.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.collection.objects.link(ob)
    return ob

centre = (0.0, 0.0, 0.94)
cams = {
    "front":     make_cam("cam_front",     (0.0, -4.8, 1.02),  centre, 75),
    "profile":   make_cam("cam_profile",   (4.8,  0.0, 1.02),  centre, 75),
    "back":      make_cam("cam_back",      (0.0,  4.8, 1.02),  centre, 75),
    "threeq":    make_cam("cam_threeq",    (-3.4, -3.6, 1.18), centre, 75),
    "close":     make_cam("cam_close",     (-0.80, -1.70, 1.16), (-0.07, 0.0, 0.94), 85),
    "thirdperson": make_cam("cam_tp",      (0.0, -6.8, 1.55),  (0.0, 0.0, 0.90), 58),
}

# Shield-off variant for the requested render
shield_parts = [o for o in bpy.data.objects if o.name.startswith("Scutum")]

def set_shield(vis):
    for o in shield_parts:
        o.hide_render = not vis

# ------------------------------- light rigs -------------------------------
def clear_lights():
    for ob in list(bpy.data.objects):
        if ob.type == 'LIGHT':
            bpy.data.objects.remove(ob, do_unlink=True)

def light_neutral():
    clear_lights()
    w = bpy.context.scene.world
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.28, 0.28, 0.29, 1.0)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    R.area("key",  (2.6, -3.2, 3.4), (math.radians(50), 0, math.radians(38)),  3.2, 300, (1.0, 0.985, 0.96))
    R.area("fill", (-3.2,-2.2, 1.7), (math.radians(74), 0, math.radians(-54)), 4.0, 130, (0.97, 0.98, 1.0))
    R.area("rim",  (-0.9, 3.4, 2.9), (math.radians(108),0, math.radians(165)), 2.4, 260, (1.0, 1.0, 1.0))

def light_tribola():
    clear_lights()
    w = bpy.context.scene.world
    # warm late-afternoon Mediterranean feel, but still readable
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.34, 0.31, 1.0)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    R.area("sun",  (4.2, -2.6, 4.8), (math.radians(42), 0, math.radians(58)),  4.5, 360, (1.0, 0.93, 0.82))
    R.area("sky",  (-3.6,-1.8, 2.2), (math.radians(72), 0, math.radians(-62)), 4.8, 95,  (0.78, 0.86, 1.0))
    R.area("bounce",(0.0, 3.2, 1.4), (math.radians(110),0, math.radians(180)), 3.0, 120, (0.95, 0.90, 0.82))

# ------------------------------- rendering --------------------------------
R.configure(res_x=760, res_y=1080, samples=16, exposure=-0.35)
sc = bpy.context.scene

renders = [
    # (filename, camera, shield, light_fn)
    ("01_front_neutral.png",          "front",     True,  light_neutral),
    ("02_profile_neutral.png",        "profile",   True,  light_neutral),
    ("03_back_neutral.png",           "back",      True,  light_neutral),
    ("04_threeq_neutral.png",         "threeq",    True,  light_neutral),
    ("05_close_equipment_neutral.png","close",     True,  light_neutral),
    ("06_full_no_shield_neutral.png","front",     False, light_neutral),
    ("07_front_tribola.png",          "front",     True,  light_tribola),
    ("08_threeq_tribola.png",         "threeq",    True,  light_tribola),
    ("09_thirdperson_neutral.png",    "thirdperson",True, light_neutral),
]

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
wanted = set(int(a) for a in argv) if argv else set(range(len(renders)))

for i, (name, cam_name, shield, light_fn) in enumerate(renders):
    if i not in wanted:
        continue
    light_fn()
    set_shield(shield)
    sc.camera = cams[cam_name]
    path = os.path.join(OUT, name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name)

# restore shield for blend
set_shield(True)
light_neutral()

BIO.save(os.path.join(BUILD, "legionary_147bc.blend"))
print("STAGE4_OK")
