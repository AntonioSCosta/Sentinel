"""Stylized Republican legionary — one self-contained low-poly build.

Deliberately simple forms: lofted elliptical tubes, smooth shading, distinct
materials and a chainmail normal map instead of ring geometry.  No CC0 base
mesh, no sculpting, no cloth simulation.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from lib import chainmail as CM
from lib import gear as G
from lib import mats
from lib import render as R

OUT = os.environ.get("LEGIONARY_OUT", os.path.join(os.path.dirname(HERE), "build"))
TEX = os.path.join(os.path.dirname(HERE), "textures")
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def loft(name, profile, n=24, y_scale=0.7, material=None, cap_top=False,
         cap_bottom=False, uv=False):
    cols = n + 1
    verts, faces = [], []
    for z, rx in profile:
        for i in range(cols):
            a = 2.0 * math.pi * i / n
            verts.append((rx * math.cos(a), rx * math.sin(a) * y_scale, z))
    for j in range(len(profile) - 1):
        for i in range(n):
            a = j * cols + i
            faces.append((a, a + 1, a + cols + 1, a + cols))
    if cap_bottom:
        faces.append(tuple(range(n - 1, -1, -1)))
    if cap_top:
        base = (len(profile) - 1) * cols
        faces.append(tuple(base + i for i in range(n)))
    ob = G.obj_from(name, verts, faces, material=material)
    if uv:
        layer = ob.data.uv_layers.new(name="UVMap")
        zs = [p[0] for p in profile]
        z0, z1 = min(zs), max(zs)
        for poly in ob.data.polygons:
            for li in poly.loop_indices:
                vi = ob.data.loops[li].vertex_index
                layer.data[li].uv = (vi % cols) / float(n), (verts[vi][2] - z0) / (z1 - z0)
    return ob


def capsule(name, a, b, r0, r1, n=16, material=None, y_scale=1.0,
            cap=True):
    a, b = Vector(a), Vector(b)
    d = b - a
    length = d.length
    profile = [(0.0, r0), (0.12 * length, r0), (length * 0.55, (r0 + r1) * 0.5),
               (length * 0.94, r1), (length, r1 * 0.90)]
    ob = loft(name, profile, n=n, y_scale=y_scale, material=material,
              cap_top=cap, cap_bottom=cap)
    rot = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    ob.matrix_world = Matrix.Translation(a) @ rot
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def ball(name, loc, radius, scale, material, seg=20, ring=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=ring,
                                         radius=radius, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.scale = scale
    ob.data.materials.append(material)
    return smooth(ob)


# --------------------------------------------------------------------------- #
CM.ensure(TEX)

skin = mats.skin()
linen = mats.linen()
iron = mats.mail()
bronze = mats.bronze()
leather = mats.leather()
wood = mats.wood()
paint = mats.paint("ShieldPaint", (0.40, 0.115, 0.09))
cream = mats.paint("ShieldCream", (0.78, 0.72, 0.58))
dark = mats.paint("EyeDark", (0.10, 0.075, 0.06))

Z_SHOULDER, Z_HIP, Z_KNEE, Z_ANKLE = 1.40, 0.92, 0.48, 0.09
HAND = Vector((0.268, -0.030, 0.815))

# --------------------------------------------------------------------------- #
# body — one rounded torso, limbs that overlap their parent so there are no gaps
# --------------------------------------------------------------------------- #
torso = loft("Body_Torso", [
    (0.87, 0.146), (0.94, 0.156), (1.01, 0.150), (1.08, 0.152),
    (1.16, 0.170), (1.24, 0.188), (1.31, 0.204), (1.35, 0.206),
    (1.385, 0.188), (1.410, 0.145), (1.432, 0.078)], n=28, y_scale=0.66,
    material=skin, cap_bottom=True)
smooth(torso)

loft("Body_Neck", [(1.40, 0.058), (1.48, 0.052), (1.535, 0.056)], n=18,
     y_scale=0.94, material=skin)

ball("Body_Head", (0.0, -0.004, 1.600), 1.0, (0.098, 0.106, 0.117), skin)
for s in (1.0, -1.0):
    ball("Body_Eye", (0.037 * s, -0.098, 1.598), 0.014, (1.0, 0.5, 0.85), dark,
         seg=12, ring=8)

for s in (1.0, -1.0):
    capsule("Body_UpperArm", (0.170 * s, 0.0, 1.372),
            (0.238 * s, 0.0, 1.115), 0.066, 0.048, material=skin)
    capsule("Body_Forearm", (0.238 * s, 0.0, 1.130),
            (HAND.x * s, HAND.y + 0.012, HAND.z + 0.06), 0.049, 0.036,
            material=skin)
    ball("Body_Shoulder", (0.176 * s, 0.0, 1.355), 0.070,
         (1.0, 0.92, 0.9), skin)
    capsule("Body_Thigh", (0.080 * s, 0.0, 0.955), (0.092 * s, 0.0, Z_KNEE),
            0.086, 0.070, material=skin)
    capsule("Body_Calf", (0.094 * s, 0.0, Z_KNEE + 0.02),
            (0.096 * s, 0.006, Z_ANKLE), 0.072, 0.040, material=skin)
    ball("Body_Knee", (0.094 * s, 0.0, Z_KNEE + 0.01), 0.070,
         (1.0, 0.95, 1.0), skin)
    h = G.box("Body_Hand", (0.058, 0.092, 0.044),
              (HAND.x * s, HAND.y, HAND.z), material=skin, bevel=0.016)
    smooth(h)
    foot = capsule("Body_Foot", (0.096 * s, 0.055, 0.045),
                   (0.096 * s, -0.125, 0.032), 0.052, 0.040, material=skin)
    foot.scale = (1.0, 1.0, 0.72)
    ball("Body_Heel", (0.096 * s, 0.055, 0.042), 0.045, (1.0, 0.9, 0.8), skin,
         seg=14, ring=10)

# --------------------------------------------------------------------------- #
# tunic, mail, belt
# --------------------------------------------------------------------------- #
# The tunic stays strictly inside the mail wherever the shirt exists, so the
# two layers never cut through each other; only the hem below 0.76 flares out.
loft("Tunic_Linen", [
    (1.462, 0.070), (1.440, 0.068), (1.420, 0.086), (1.400, 0.115),
    (1.372, 0.150), (1.345, 0.178), (1.310, 0.190), (1.250, 0.186),
    (1.170, 0.178), (1.080, 0.172), (1.010, 0.172), (0.950, 0.176),
    (0.880, 0.184), (0.820, 0.190), (0.780, 0.196), (0.750, 0.202),
    (0.680, 0.222), (0.615, 0.232)], n=32, y_scale=0.66, material=linen)

MAIL_TOP, MAIL_HEM = 1.435, 0.760
mail = loft("Lorica_Hamata", [
    (MAIL_TOP, 0.068), (1.418, 0.118), (1.400, 0.162), (1.385, 0.192),
    (1.360, 0.206), (1.330, 0.214), (1.280, 0.212), (1.200, 0.204),
    (1.100, 0.190), (1.020, 0.186), (0.950, 0.190), (0.880, 0.200),
    (0.820, 0.208), (0.780, 0.214), (MAIL_HEM, 0.218)], n=40, y_scale=0.66,
    material=iron, uv=True)
smooth(mail)

for s in (1.0, -1.0):
    ball("Mail_Shoulder", (0.170 * s, 0.0, 1.340), 0.094,
         (1.0, 0.90, 0.80), iron)
    sl = capsule("Mail_Sleeve", (0.170 * s, 0.0, 1.335),
                 (0.220 * s, 0.0, 1.175), 0.090, 0.072, n=20, material=iron)
    smooth(sl)

loft("Cingulum", [(0.995, 0.198), (1.048, 0.196)], n=40, y_scale=0.66,
     material=leather)
G.box("Cingulum_Buckle", (0.054, 0.018, 0.044), (0.0, -0.130, 1.021),
      material=bronze, bevel=0.005)

# --------------------------------------------------------------------------- #
# Montefortino helmet
# --------------------------------------------------------------------------- #
# Sits on the skull with the rim at the brow, leaving the face open.
G.lathe("Helmet_Bowl", [
    (1.628, 0.104), (1.634, 0.112), (1.648, 0.116), (1.664, 0.115),
    (1.680, 0.111), (1.696, 0.103), (1.710, 0.092), (1.722, 0.077),
    (1.732, 0.058), (1.739, 0.038), (1.744, 0.018), (1.747, 0.006)],
    n=48, close_top=True, material=bronze)
G.lathe("Helmet_Rim", [(1.620, 0.106), (1.626, 0.117), (1.638, 0.118),
                       (1.642, 0.110)], n=48, material=bronze)
G.lathe("Helmet_Knob", [(1.744, 0.015), (1.752, 0.021), (1.760, 0.017),
                        (1.766, 0.006)], n=16, close_top=True, material=bronze)
G.flared_arc("Helmet_NeckGuard", 0.0, 0.0, math.radians(52), math.radians(128),
             0.112, 0.150, 1.624, 1.556, 3, 20, material=bronze,
             thickness=0.004)
for s in (1.0, -1.0):
    a0 = math.radians(-44) if s > 0 else math.radians(136)
    a1 = math.radians(44) if s > 0 else math.radians(224)
    G.flared_arc("Helmet_Cheek", 0.0, 0.0, a0, a1, 0.112, 0.106,
                 1.622, 1.530, 3, 16, material=bronze, thickness=0.004)

# crest fan along the sagittal plane
crest, cv, cf = [], [], []
N = 10
for j in range(N + 1):
    t = j / float(N)
    y = -0.055 + 0.180 * t
    h = 0.125 * math.sin(math.pi * t) ** 0.65
    cv += [(-0.014, y, 1.744), (0.014, y, 1.744),
           (-0.007, y, 1.744 + h), (0.007, y, 1.744 + h)]
for j in range(N):
    a = 4 * j
    cf += [(a, a + 4, a + 5, a + 1), (a + 2, a + 3, a + 7, a + 6)]
cf += [(0, 2, 3, 1), (4 * N, 4 * N + 1, 4 * N + 3, 4 * N + 2)]
G.obj_from("Helmet_Crest", cv, cf,
           material=mats.paint("Crest", (0.10, 0.082, 0.078)))

# --------------------------------------------------------------------------- #
# scutum: oval, curved, painted
# --------------------------------------------------------------------------- #
SW, SHH, SRAD = 0.60, 1.08, 0.60
Z0 = -SHH * 0.5


def oval_panel(name, width, height, rows=22, cols=28, material=None, y_off=0.0):
    verts, faces = [], []
    for j in range(rows + 1):
        t = j / rows
        z = Z0 + height * t
        hw = 0.5 * width * math.sqrt(max(0.0, 1.0 - (2.0 * t - 1.0) ** 2))
        for i in range(cols + 1):
            x = -hw + 2.0 * hw * i / cols
            ang = math.asin(max(-0.999, min(0.999, x / SRAD)))
            verts.append((x, y_off - SRAD * (1.0 - math.cos(ang)), z))
    for j in range(rows):
        for i in range(cols):
            a = j * (cols + 1) + i
            faces.append((a, a + 1, a + cols + 2, a + cols + 1))
    ob = G.obj_from(name, verts, faces, material=material)
    m = ob.modifiers.new("thick", 'SOLIDIFY')
    m.thickness = 0.010
    m.offset = -1.0
    return ob


# Layering front to back: paint, bronze rim band, then the wooden back plate.
# The wood is the largest so the gameplay camera (behind) sees wood, not rim.
oval_panel("Scutum_Wood", SW + 0.032, SHH + 0.032, material=wood, y_off=0.008)
oval_panel("Scutum_Rim", SW + 0.016, SHH + 0.016, material=bronze, y_off=0.0)
smooth(oval_panel("Scutum_Face", SW, SHH, material=paint, y_off=-0.008))

ring_v, ring_f = [], []
for i in range(44):
    a = 2.0 * math.pi * i / 44
    for rr in (0.108, 0.138):
        x = rr * math.cos(a)
        z = rr * math.sin(a)
        ang = math.asin(max(-0.999, min(0.999, x / SRAD)))
        ring_v.append((x, -0.014 - SRAD * (1.0 - math.cos(ang)), z))
for i in range(44):
    a = 2 * i
    b = 2 * ((i + 1) % 44)
    ring_f.append((a, a + 1, b + 1, b))
G.obj_from("Scutum_Ring", ring_v, ring_f, material=cream)

umbo = G.lathe("Scutum_Umbo", [(0.0, 0.074), (0.010, 0.084), (0.022, 0.078),
                               (0.034, 0.060), (0.044, 0.033), (0.049, 0.008)],
               n=32, close_top=True, material=iron)
umbo.rotation_euler = (math.radians(90.0), 0.0, 0.0)
umbo.location = (0.0, -0.020, 0.0)

pieces = [o for o in bpy.data.objects if o.name.startswith("Scutum")]

rot = Matrix.Rotation(math.radians(30.0), 4, 'Z')
rinv = rot.to_3x3().inverted()
arm = []
for ob in bpy.data.objects:
    if ob.name.startswith(("Body_UpperArm", "Body_Forearm", "Mail_Sleeve")):
        arm += [ob.matrix_world @ v.co for v in ob.data.vertices]

gy = 0.030
for _ in range(12):
    T = Vector((HAND.x, HAND.y, HAND.z)) - (rot @ Vector((0.0, gy, 0.0)))
    M = Matrix.Translation(T) @ rot
    clear = min((rinv @ (v - M.translation)).y for v in arm)
    if clear >= 0.014:
        break
    gy += 0.014 - clear
print("SHIELD_CLEARANCE %.4f GRIP_Y %.3f" % (clear, gy))

pieces += [G.box("Scutum_GripMount", (0.120, max(gy, 0.012), 0.044),
                 (0.0, gy * 0.5, 0.0), material=wood, bevel=0.005),
           G.box("Scutum_Grip", (0.150, 0.028, 0.032), (0.0, gy + 0.012, 0.0),
                 material=leather, bevel=0.007)]
for ob in pieces:
    ob.matrix_world = M @ ob.matrix_world

# --------------------------------------------------------------------------- #
# gladius at the right hip
# --------------------------------------------------------------------------- #
# tucked against the right hip, angled back so it does not read as a plank
G.box("Gladius_Scabbard", (0.058, 0.028, 0.460), (-0.175, 0.020, 0.735),
      rot=(0.0, math.radians(-7.0), 0.0),
      material=mats.leather("ScabbardLeather", (0.135, 0.095, 0.065)),
      bevel=0.010)
G.box("Gladius_Hilt", (0.044, 0.026, 0.100), (-0.192, 0.030, 1.005),
      material=bronze, bevel=0.008)
G.lathe("Gladius_Pommel", [(1.050, 0.026), (1.064, 0.030), (1.078, 0.018),
                           (1.086, 0.006)], n=14, close_top=True, material=wood,
        offset=(-0.192, 0.030, 0.0))

# --------------------------------------------------------------------------- #
# caligae
# --------------------------------------------------------------------------- #
for s in (1.0, -1.0):
    G.box("Caliga_Sole", (0.100, 0.230, 0.010), (0.096 * s, -0.038, 0.006),
          material=leather, bevel=0.003)
    for y, z, tilt in ((-0.095, 0.058, 28.0), (-0.040, 0.078, 16.0),
                       (0.008, 0.092, 4.0)):
        G.box("Caliga_Strap", (0.098, 0.011, 0.006),
              (0.096 * s, y, z), rot=(math.radians(tilt), 0.0, 0.0),
              material=leather, bevel=0.002)
    band = G.lathe("Caliga_Ankle", [(0.086, 0.050), (0.100, 0.050)], n=18,
                   material=leather)
    band.scale = (1.0, 1.18, 1.0)
    band.location = (0.096 * s, 0.010, 0.0)

# --------------------------------------------------------------------------- #
# cameras and renders
# --------------------------------------------------------------------------- #
R.studio()
R.floor_and_wall()
R.configure(res_x=760, res_y=1040, samples=24, exposure=-0.30)
scene = bpy.context.scene
cams = {}


def cam(name, loc, target, lens=70):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    ob = bpy.data.objects.new(name, cd)
    ob.location = Vector(loc)
    ob.rotation_euler = (Vector(target) - ob.location).to_track_quat(
        '-Z', 'Y').to_euler()
    bpy.context.collection.objects.link(ob)
    cams[name] = ob
    return ob


cam("body", (1.15, -4.60, 1.12), (0.0, 0.0, 0.92), 70)
cam("threeq", (-3.10, -3.40, 1.20), (0.0, 0.0, 0.94), 66)
cam("game", (-0.48, 3.60, 1.66), (0.02, 0.0, 1.02), 45)

for name, camname, shield in (("01_full_no_shield", "body", False),
                              ("02_threeq_equipped", "threeq", True),
                              ("03_thirdperson_game", "game", True)):
    for ob in pieces:
        ob.hide_render = not shield
    scene.camera = cams[camname]
    scene.render.filepath = os.path.join(OUT, "renders", name + ".png")
    os.makedirs(os.path.dirname(scene.render.filepath), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name)

for ob in pieces:
    ob.hide_render = False

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "legionary_stylized.blend"))
print("STYLIZED_OK")
