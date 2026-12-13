"""Lusitanian Heavy V1.5 review media: Godot captures (validate.gd --capture) of V1.4 and V1.5 with the bronze helmet
and no cuirass: GIFs of every armed clip of V1.5, V1.4 | V1.5 side-by-side GIFs of the clips where the shorter arms
and the leaner body show, and a side-by-side turntable of the two bodies at rest.

usage: python review_v15.py <v14 glb> <v15 glb> <helmet glb> <out dir>  (env GODOT; needs xvfb-run)"""
import glob
import os
import sys

from review_v11 import frame_name, gif
from review_v14 import CLIPS, TURN, capture, frames, side_by_side

PAIRS = ["LH_idle_spear:front", "LH_idle_spear:left", "LH_guard:three", "LH_attack:threeleft", "LH_attack_over:threeleft",
         "LH_guard_high:three", "LH_walk_armed:left", "LH_run_armed:left", "LH_block:three"]


def main():
    v14, v15, helm, out = [os.path.abspath(a) for a in sys.argv[1:5]]
    raw = os.path.join(out, "frames")
    for d in ("gif", "compare", "body"):
        os.makedirs(os.path.join(out, d), exist_ok=True)
    capture(v14, helm, os.path.join(raw, "v14"), PAIRS + TURN)
    capture(v15, helm, os.path.join(raw, "v15"), sorted(set(CLIPS + PAIRS)) + TURN)
    for job in CLIPS:
        gif(frames(raw, "v15", job), os.path.join(out, "gif", "v15_%s.gif" % job.replace(":", "_")))
    for job in PAIRS:
        side_by_side(frames(raw, "v14", job), frames(raw, "v15", job),
                     os.path.join(out, "compare", "%s.gif" % job.replace(":", "_")), ("V1.4", "V1.5"))
    turn = [[os.path.join(raw, v, frame_name(j)) for j in TURN] for v in ("v14", "v15")]
    side_by_side(turn[0], turn[1], os.path.join(out, "body", "turntable_v14_v15.gif"), ("V1.4", "V1.5"), px=360, fps=3)
    print("REVIEW", out, len(glob.glob(os.path.join(out, "*", "*.gif"))), "gifs")


if __name__ == "__main__":
    main()
