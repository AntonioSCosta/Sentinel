"""Lusitanian Heavy V1.2 (spearman) review media: Godot captures of the V1.2 GLB with its kit and helmet (validate.gd
--capture, review_v11.py's cameras) turned into per-clip GIFs and close-ups of both shoulders and hands at the key
moments of every armed clip, for the phone review page and the report.

usage: python review_v12.py <V1.2 glb> <helmet glb> <out dir>   (env GODOT = Godot 4 binary; needs xvfb-run)
Writes <out>/gif/v12_<clip>_<view>.gif and <out>/closeups/v12_<clip>_<view>_<t>.png."""
import glob
import os
import sys

from PIL import Image

from review_v11 import KIT, GODOT, HERE, frame_name, gif, label
import subprocess

# clip:view[:dist[:height[:time]]] jobs (validate.gd --plan); no time = the whole clip at 20 fps
CLIPS = ["LH_idle_spear:three", "LH_walk_armed:three", "LH_run_armed:side", "LH_defrun:three", "LH_guard:three",
         "LH_block:three", "LH_attack:three", "LH_attack:threeleft", "LH_attack_high:three", "LH_attack_high:threeleft"]
# key moments: rest, carries, guard, block, each thrust's windup, strike and recovery (attack_phases in clips_v12.json)
MOMENTS = {"LH_idle_spear": [1.0], "LH_walk_armed": [0.3], "LH_run_armed": [0.2], "LH_defrun": [0.2], "LH_guard": [0.0],
           "LH_block": [0.3], "LH_attack": [0.18, 0.40, 0.6], "LH_attack_high": [0.24, 0.5, 0.7]}
# 35 = the caetra side (character's left), -35 = the spear side
CLOSE = ["%s:%s:1.8:1.2:%s" % (clip, view, t) for clip, ts in MOMENTS.items() for t in ts for view in ("35", "-35")]


def capture(glb, helmet, out, jobs):
    os.makedirs(out, exist_ok=True)
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x1024x24", GODOT, "--rendering-driver", "opengl3", "--path",
           os.path.join(HERE, "godot"), "-s", "validate.gd", "--", "--glb", glb, "--kit", KIT, "--helmet", helmet,
           "--capture", out, "--plan", ",".join(jobs)]
    log = subprocess.run(cmd, capture_output=True, text=True).stdout
    assert "CAPTURED" in log, log[-2000:]


def main():
    glb, helmet, out = [os.path.abspath(a) for a in sys.argv[1:4]]
    raw = os.path.join(out, "frames")
    capture(glb, helmet, os.path.join(raw, "v12"), CLIPS)
    os.makedirs(os.path.join(out, "gif"), exist_ok=True)
    for job in CLIPS:
        clip, view = job.split(":")[:2]
        frames = sorted(glob.glob(os.path.join(raw, "v12", "%s_%s_[0-9][0-9][0-9].png" % (clip, view))))
        gif(frames, os.path.join(out, "gif", "v12_%s_%s.gif" % (clip, view)))
    capture(glb, helmet, os.path.join(raw, "v12_close"), CLOSE)
    os.makedirs(os.path.join(out, "closeups"), exist_ok=True)
    for job in CLOSE:
        p = job.split(":")
        side = "caetra side" if p[1] == "35" else "spear side"
        im = label(Image.open(os.path.join(raw, "v12_close", frame_name(job))).convert("RGB"), "V1.2  %s t=%s  %s" % (p[0], p[4], side))
        im.save(os.path.join(out, "closeups", "v12_%s.png" % frame_name(job)[:-4]))
    print("REVIEW", out, len(glob.glob(os.path.join(out, "gif", "*.gif"))), "gifs",
          len(glob.glob(os.path.join(out, "closeups", "*.png"))), "close-ups")


if __name__ == "__main__":
    main()
