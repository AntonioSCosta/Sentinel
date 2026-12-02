"""Stage 2 — tunic and mail cut on the body."""

import os, sys, math, bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from lib import io as BIO
from lib import body as BB
from lib import tailor as T
from lib import mats
from lib import render as R

OUT = os.environ.get("LEGIONARY_OUT", "/tmp/legionary")

BIO.load(os.path.join(OUT, "01_body.blend"))
body = bpy.data.objects["GEO-body_male_realistic"]
# cut and collide on the torso only: hanging arms must not shape the clothes
cut = BB.armless_copy(body)
bvh = BB.evaluated_bvh(cut)
print("CUT_VERTS", len(cut.data.vertices))

n = 96
# --- tunic: armpit to mid-thigh, hem ellipse clears both legs -----------------
tunic = T.garment("Tunic_Linen", cut, bvh,
                  top_z=1.395, waist_z=1.02, hem_z=0.615,
                  hem_rx=0.235, hem_ry=0.160, n_theta=n,
                  offset=0.016, front=0.006, back=0.002,
                  rows_up=30, rows_down=30, flare=0.022, folds=0.008)
tunic.data.materials.append(mats.linen("Linen", (0.70, 0.66, 0.56)))
T.pin_rows(tunic, 60, n, 2)

# --- mail: armpit to upper thigh over the tunic -------------------------------
mail = T.garment("Lorica_Hamata", cut, bvh,
                 top_z=1.385, waist_z=1.01, hem_z=0.675,
                 hem_rx=0.258, hem_ry=0.180, n_theta=n,
                 offset=0.040, front=0.008, back=0.002,
                 rows_up=30, rows_down=20, flare=0.016, folds=0.014)
mail.data.materials.append(mats.mail())
T.pin_rows(mail, 50, n, 3)

R.studio()
R.floor_and_wall()
R.configure(res_x=620, res_y=880, samples=24, exposure=-0.15)
cam = R.camera("cam", 70)
R.aim(cam, (0.0, -4.9, 1.02), (0.0, 0.0, 0.94))
R.shot(cam, os.path.join(OUT, "stage2_front.png"))
R.aim(cam, (-3.4, -3.6, 1.2), (0.0, 0.0, 0.92))
R.shot(cam, os.path.join(OUT, "stage2_threeq.png"))

BIO.save(os.path.join(OUT, "02_garments.blend"))
print("STAGE2_OK")
