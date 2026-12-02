"""Stage 3 — Montefortino, scutum, gladius, caligae, belt and sleeves.

All positions come from the measured body: the head is 0.16 m wide with its
crown at 1.690 m, the left hand rests at x≈0.33 m, the feet span y −0.16..+0.10 m.
"""

import os
import sys
import math
import bpy
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from lib import io as BIO
from lib import body as BB
from lib import tailor as T
from lib import mats
from lib import gear as G
from lib import render as R

OUT = os.environ.get("LEGIONARY_OUT", "/tmp/legionary")
BIO.load(os.path.join(OUT, "02_garments.blend"))
body = bpy.data.objects["GEO-body_male_realistic"]
cut = BB.armless_copy(body)
bvh = BB.evaluated_bvh(cut)

# Bronze with aged patina, not modern gold
bronze = mats.bronze()
iron = mats.iron()
mail_m = mats.mail()
leather = mats.leather()
wood = mats.wood()
paint = mats.paint()

CROWN_Z = 1.690
HEAD_R = 0.080

# ---------------------------------------------------------------------------
# Montefortino helmet: bowl, rim, neck guard, cheek pieces, feathers
# ---------------------------------------------------------------------------
bowl_profile = [
    (1.576, 0.100),
    (1.580, 0.106),
    (1.590, 0.107),
    (1.606, 0.106),
    (1.624, 0.103),
    (1.641, 0.098),
    (1.656, 0.090),
    (1.668, 0.079),
    (1.677, 0.064),
    (1.686, 0.045),
    (1.694, 0.026),
    (1.700, 0.010),
]
helm = G.lathe("Helmet_Bowl", bowl_profile, n=64, close_bottom=False,
               close_top=True, material=bronze)
# rim reinforcement
G.lathe("Helmet_Rim", [(1.570, 0.101), (1.574, 0.108), (1.586, 0.110),
                       (1.590, 0.104)], n=64, material=bronze)
# crown knob
G.lathe("Helmet_Knob", [(1.697, 0.017), (1.703, 0.024), (1.712, 0.022),
                        (1.719, 0.012), (1.723, 0.003)], n=24,
        close_top=True, material=bronze)
# neck guard at the back (+Y), flaring down and out
G.flared_arc("Helmet_NeckGuard", 0.0, 0.0,
             math.radians(48), math.radians(132),
             0.101, 0.152, 1.572, 1.487, 4, 24, material=bronze,
             thickness=0.004)
# cheek pieces on both sides
for s in (1.0, -1.0):
    a0 = math.radians(-52) if s > 0 else math.radians(128)
    a1 = math.radians(52) if s > 0 else math.radians(232)
    G.flared_arc("Helmet_Cheek", 0.0, 0.0, a0, a1,
                 0.101, 0.090, 1.572, 1.466, 4, 18, material=bronze,
                 thickness=0.003)
# three feathers on the crown, leaning back
for k in (-1, 0, 1):
    X = 0.019 * k
    h = 0.265 if k == 0 else 0.230
    verts, faces = [], []
    rows = 10
    for j in range(rows + 1):
        t = j / rows
        z = 1.698 + h * t
        wid = 0.034 * (1.0 - 0.62 * t) + 0.004
        yy = 0.006 + 0.105 * t * t + 0.042 * abs(k) * t
        xx = X * (1.0 + 2.2 * t) + 0.030 * t * t
        verts.append((xx - wid, yy, z))
        verts.append((xx + wid, yy, z))
    for j in range(rows):
        a = 2 * j
        faces.append((a, a + 1, a + 3, a + 2))
    ob = G.obj_from("Feather_%d" % k, verts, faces, material=None)
    fm = bpy.data.materials.new("Feather")
    fm.use_nodes = True
    fb = fm.node_tree.nodes.get("Principled BSDF")
    fb.inputs["Base Color"].default_value = (0.042, 0.036, 0.040, 1.0)
    fb.inputs["Roughness"].default_value = 0.93
    ob.data.materials.append(fm)
    bpy.context.view_layer.objects.active = ob
    sol = ob.modifiers.new("solid", 'SOLIDIFY')
    sol.thickness = 0.003

# ---------------------------------------------------------------------------
# Scutum: curved face (concave side towards the body), umbo, rim, grip
# ---------------------------------------------------------------------------
# Built in local space: face plane at x=0, arc in Y, then turned to face
# front-left and moved to the legionary's left hand.
SHIELD_R, SHIELD_ARC = 0.470, math.radians(92.0)
SHIELD_H = 1.130
pieces = []
pieces.append(G.curved_panel("Scutum", (SHIELD_R, 0.0), SHIELD_R, SHIELD_ARC,
                             0.0, SHIELD_H, 26, 30, material=wood,
                             thickness=0.010))
pieces.append(G.curved_panel("Scutum_Face", (SHIELD_R + 0.007, 0.0),
                             SHIELD_R + 0.007, SHIELD_ARC, 0.004,
                             SHIELD_H - 0.004, 22, 26, material=leather,
                             thickness=0.004))
for zc in (0.0, SHIELD_H):
    pieces.append(G.curved_panel("Scutum_Edge_%d" % int(zc * 1000),
                                 (SHIELD_R + 0.004, 0.0), SHIELD_R + 0.004,
                                 SHIELD_ARC, zc - 0.011, zc + 0.011, 1, 26,
                                 material=bronze, thickness=0.006))
# iron boss, pointing out of the shield face (local -X)
umbo = G.lathe("Scutum_Umbo",
               [(0.0, 0.062), (0.008, 0.076), (0.018, 0.073), (0.028, 0.058),
                (0.036, 0.034), (0.041, 0.010)],
               n=40, close_top=True, material=iron)
umbo.rotation_euler = (0.0, math.radians(-90.0), 0.0)
umbo.location = (-0.006, 0.0, SHIELD_H * 0.5)
pieces.append(umbo)
for i in range(12):
    a = 2.0 * math.pi * i / 12.0
    pieces.append(G.box("Scutum_Stud", (0.012, 0.012, 0.012),
                        (-0.008, 0.088 * math.cos(a),
                         SHIELD_H * 0.5 + 0.088 * math.sin(a)),
                        material=bronze, bevel=0.003))
# Place the board so it clears the hand and forearm, with the grip bar in the
# palm.  Both come from the measured body vertices, not from guessed numbers:
# pushing the grip out of the hand also pushes the board away, so the loop
# grows the grip mount until the closest arm vertex is 12 mm behind the face.
body_pts = np.array([tuple(body.matrix_world @ v.co) for v in body.data.vertices])
arm = body_pts[(body_pts[:, 0] > 0.255) &
               (body_pts[:, 2] > 0.72) & (body_pts[:, 2] < 1.24)]
palm = body_pts[(body_pts[:, 0] > 0.300) &
                (body_pts[:, 2] > 0.780) &
                (body_pts[:, 2] < 0.930)].mean(axis=0)
rot = Matrix.Rotation(math.radians(130.0), 4, 'Z')
rot_inv = rot.to_3x3().inverted()
half_h = SHIELD_H * 0.5

def shield_matrix(gx):
    t = Vector((palm[0], palm[1], palm[2] - half_h)) - (rot @ Vector((gx, 0.0, 0.0)))
    return Matrix.Translation(t) @ rot

gx = 0.055
clear = -1.0
for _ in range(10):
    M = shield_matrix(gx)
    clear = min((rot_inv @ (Vector(p) - M.translation)).x for p in arm)
    if clear >= 0.012:
        break
    gx += 0.012 - clear
print("SHIELD_CLEARANCE %.4f GRIP_X %.3f" % (clear, gx))

pieces.append(G.box("Scutum_GripMount", (max(gx - 0.006, 0.010), 0.150, 0.032),
                    ((gx - 0.006) * 0.5, 0.0, half_h),
                    material=wood, bevel=0.003))
pieces.append(G.box("Scutum_Grip", (0.030, 0.150, 0.016),
                    (gx, 0.0, half_h), material=leather, bevel=0.003))
for ob in pieces:
    ob.matrix_world = M @ ob.matrix_world

# ---------------------------------------------------------------------------
# Gladius in its scabbard at the right hip
# ---------------------------------------------------------------------------
SX, SY = -0.205, 0.030
sections = [
    (1.000, 0.052, 0.030, 0.000),
    (0.930, 0.050, 0.030, 0.000),
    (0.700, 0.046, 0.027, 0.004),
    (0.500, 0.040, 0.024, 0.009),
    (0.430, 0.028, 0.020, 0.013),
    (0.415, 0.010, 0.012, 0.015),
]
verts, faces = [], []
for z, w, d, xo in sections:
    for k in (-1.0, 1.0):
        for j in (-1.0, 1.0):
            verts.append((SX + xo + k * w * 0.5, SY + j * d * 0.5, z))
for si in range(len(sections) - 1):
    a = 4 * si
    b = a + 4
    faces += [(a, a + 1, b + 1, b), (a + 2, b + 2, b + 3, a + 3),
              (a, b, b + 2, a + 2), (a + 1, a + 3, b + 3, b + 1)]
faces.append((0, 1, 3, 2))
last = 4 * (len(sections) - 1)
faces.append((last, last + 1, last + 3, last + 2))
G.obj_from("Gladius_Scabbard", verts, faces, smooth=False, material=leather)
# hilt above the scabbard
hilt_v, hilt_f = [], []
for z, r in ((0.995, 0.028), (1.020, 0.020), (1.070, 0.019), (1.105, 0.024),
             (1.120, 0.028)):
    for i in range(14):
        a = 2.0 * math.pi * i / 14
        hilt_v.append((SX + r * math.cos(a), SY + r * math.sin(a) * 0.75, z))
for j in range(4):
    for i in range(14):
        a = j * 14 + i
        b = j * 14 + (i + 1) % 14
        c = (j + 1) * 14 + (i + 1) % 14
        d = (j + 1) * 14 + i
        hilt_f.append((a, b, c, d))
G.obj_from("Gladius_Hilt", hilt_v, hilt_f, material=bronze)
G.lathe("Gladius_Pommel", [(1.112, 0.018), (1.122, 0.030), (1.136, 0.028),
                           (1.146, 0.012)],
        n=18, close_top=True, material=wood, offset=(SX, SY, 0.0))

# ---------------------------------------------------------------------------
# Caligae: sole, cross straps on the instep, ankle straps
# ---------------------------------------------------------------------------
# Foot measurements from the posed body: the sole spans x 0.148..0.274 at the
# ground and y -0.113..0.124; the ankle narrows to x 0.140..0.209, y 0.012..0.116.
for side in (1.0, -1.0):
    fx = 0.211 * side
    G.box("Caliga_Sole", (0.122, 0.246, 0.012), (fx, 0.004, 0.007),
          material=leather, bevel=0.003)
    # Straps across the instep: each sits on the foot's top surface at its own
    # height, so none of them floats in front of the toes.  The z values come
    # from slicing the posed foot (top at 0.115 near the ankle, 0.060 at the toes).
    for y, zc, tilt in ((0.055, 0.112, 10.0),
                        (-0.005, 0.086, 24.0),
                        (-0.065, 0.060, 34.0)):
        G.box("Caliga_Strap", (0.134, 0.018, 0.011), (fx, y, zc),
              rot=(math.radians(tilt), 0.0, 0.0), material=leather,
              bevel=0.002)
    # ankle bands centred on the measured ankle section, squashed to its oval
    for zc in (0.100, 0.150):
        band = G.lathe("Caliga_Ankle", [(zc - 0.007, 0.045),
                                        (zc + 0.007, 0.045)],
                       n=24, material=leather)
        band.scale = (1.0, 1.24, 1.0)
        band.location = (0.172 * side, 0.062, 0.0)
    # lacing up the front of the ankle
    for k in (-1.0, 1.0):
        G.box("Caliga_Lace", (0.009, 0.009, 0.062),
              (0.172 * side + k * 0.011, 0.012, 0.128),
              rot=(0.0, math.radians(9.0) * k, 0.0), material=leather,
              bevel=0.002)

# ---------------------------------------------------------------------------
# Belt over the mail: follows the measured waist silhouette
# ---------------------------------------------------------------------------
waist_ring = T.torso_rings(cut, bvh, [0.985], 96, 0.052)[0]
G.band("Cingulum", waist_ring, 0.962, 0.998, material=leather)
belt_r = np.linalg.norm(waist_ring, axis=1)
for k in range(12):
    i = int(k * len(waist_ring) / 12)
    a = 2.0 * math.pi * i / len(waist_ring)
    px, py = waist_ring[i][0] * 1.01, waist_ring[i][1] * 1.01
    G.box("Cingulum_Plate", (0.042, 0.014, 0.044), (px, py, 0.978),
          rot=(0.0, 0.0, a + math.pi / 2.0), material=bronze, bevel=0.003)
# pteruges hang from the belt, over the tunic's skirt
for k in range(14):
    i = int(k * len(waist_ring) / 14)
    px, py = waist_ring[i]
    r = 1.03
    top = (px * r, py * r, 0.995)
    bot = (px * r * 1.16, py * r * 1.16, 0.435)
    G.strap("Pteruges", top, bot, width=0.072, thick=0.007, material=leather)

# ---------------------------------------------------------------------------
# Mail sleeves over the deltoids
# ---------------------------------------------------------------------------
for side in (1.0, -1.0):
    shoulder = Vector((0.176 * side, 0.004, 1.360))
    elbow = Vector((0.272 * side, 0.000, 1.120))
    axis = (elbow - shoulder).normalized()
    length = (elbow - shoulder).length * 0.58
    sleeve = G.lathe("Mail_Sleeve",
                     [(0.0, 0.078), (0.030, 0.080), (0.080, 0.076),
                      (0.140, 0.068), (length, 0.058)],
                     n=30, close_bottom=False, material=mail_m)
    rot = axis.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    sleeve.matrix_world = Matrix.Translation(shoulder) @ rot

# ---------------------------------------------------------------------------
# Render previews
# ---------------------------------------------------------------------------
R.studio()
R.floor_and_wall()
R.configure(res_x=620, res_y=880, samples=28, exposure=-0.62)
cam = R.camera("cam", 70)
R.aim(cam, (0.0, -5.2, 1.02), (0.0, 0.0, 0.96))
R.shot(cam, os.path.join(OUT, "stage3_front.png"))
R.aim(cam, (-3.8, -3.8, 1.35), (0.0, 0.0, 0.95))
R.shot(cam, os.path.join(OUT, "stage3_threeq.png"))
R.configure(res_x=640, res_y=640, samples=28, exposure=-0.62)
R.aim(cam, (0.0, -2.4, 1.60), (0.0, 0.0, 1.50))
R.shot(cam, os.path.join(OUT, "stage3_head.png"))

BIO.save(os.path.join(OUT, "03_gear.blend"))
print("STAGE3_OK")
