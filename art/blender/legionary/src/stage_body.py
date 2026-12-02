"""Stage 1 — body prepared on the origin, lit neutrally."""

import os
import sys
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from lib import io as BIO
from lib import mats
from lib import pose
from lib import render as R
from lib import body as BB

OUT = os.environ.get("LEGIONARY_OUT", "/tmp/legionary")
os.makedirs(OUT, exist_ok=True)

body, eyes = BIO.load_bundle()
BIO.ground_centre([body] + eyes)
pose.pose_arms(body, degrees=17.0)
BIO.set_multires(body, 2)

skin = mats.skin()
body.data.materials.append(skin)
eye_mat = mats.eye()
for e in eyes:
    e.data.materials.clear()
    e.data.materials.append(eye_mat)

R.studio()
R.floor_and_wall()
R.configure(res_x=620, res_y=880, samples=36, exposure=-0.35)
cam = R.camera("cam", 70)
R.aim(cam, (0.0, -4.9, 1.02), (0.0, 0.0, 0.94))
R.shot(cam, os.path.join(OUT, "stage1_front.png"))
R.aim(cam, (-4.4, -2.4, 1.05), (0.0, 0.0, 0.94))
R.shot(cam, os.path.join(OUT, "stage1_side.png"))

BIO.save(os.path.join(OUT, "01_body.blend"))
print("STAGE1_OK")
