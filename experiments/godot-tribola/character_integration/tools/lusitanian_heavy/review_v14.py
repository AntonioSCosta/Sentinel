"""Lusitanian Heavy V1.4 review media: Godot captures (validate.gd --capture) of V1.3 and V1.4 with the bronze helmet,
turned into GIFs of the new clips (high guard, overhead thrust) and the stronger thrusts, V1.3 | V1.4 side-by-side
GIFs of what the V1.4 brief names (thrusts, shoulders, the caetra arm in the walk), a turntable and stills of the
optional disc cuirass, and a sheet of it in every armed clip.

usage: python review_v14.py <v13 glb> <v14 glb> <helmet glb> <armour glb> <out dir>  (env GODOT; needs xvfb-run)"""
import glob
import os
import subprocess
import sys

from PIL import Image

from review_v11 import GODOT, HERE, KIT, frame_name, gif, label
from review_v13 import sheet

CLIPS = ["LH_guard_high:three", "LH_guard_high:threeleft", "LH_attack_over:three", "LH_attack_over:threeleft",
         "LH_attack_over:side", "LH_attack:threeleft", "LH_attack:side", "LH_attack_high:threeleft",
         "LH_attack_high:side", "LH_guard:three", "LH_block:three", "LH_walk_armed:three", "LH_idle_spear:three"]
# V1.3 | V1.4: the thrusts, the shoulders (guard and rest from the front) and the caetra arm in the walk
PAIRS = ["LH_attack:threeleft", "LH_attack:side", "LH_attack_high:threeleft", "LH_guard:front",
         "LH_idle_spear:front", "LH_walk_armed:three", "LH_walk_armed:left", "LH_run_armed:left"]
YAWS = list(range(0, 360, 30))
TURN = ["LH_idle_spear:%d:2.0:1.3:1.0" % y for y in YAWS]
WORN = ["%s:%s:2.6:1.25:%s" % j for j in [("LH_idle_spear", "front", 1.0), ("LH_idle_spear", "back", 1.0),
                                          ("LH_walk_armed", "three", 0.3), ("LH_guard", "-35", 0.0),
                                          ("LH_guard_high", "-35", 0.0), ("LH_attack", "-35", 0.40),
                                          ("LH_attack_over", "-35", 0.44), ("LH_block", "-35", 0.3)]]


def capture(glb, helmet, out, jobs, armor=None):
    """validate.gd --capture of [jobs] (clip:view[:dist[:height[:time]]]) into [out], with the cuirass if [armor]."""
    os.makedirs(out, exist_ok=True)
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x1024x24", GODOT, "--rendering-driver", "opengl3", "--path",
           os.path.join(HERE, "godot"), "-s", "validate.gd", "--", "--glb", glb, "--kit", KIT, "--helmet", helmet,
           "--capture", out, "--plan", ",".join(jobs)] + (["--armor", armor] if armor else [])
    log = subprocess.run(cmd, capture_output=True, text=True).stdout
    assert "CAPTURED" in log, log[-2000:]


def side_by_side(a, b, out, tags, px=300, fps=20):
    """GIF with [a] frames on the left and [b] on the right; the shorter sequence holds its last frame."""
    fr = []
    for i in range(max(len(a), len(b))):
        im = Image.new("RGB", (px * 2, px), "white")
        for k, seq in enumerate((a, b)):
            im.paste(label(Image.open(seq[min(i, len(seq) - 1)]).convert("RGB").resize((px, px), Image.LANCZOS), tags[k]),
                     (k * px, 0))
        fr.append(im)
    pal = [f.quantize(colors=160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE) for f in fr]
    pal[0].save(out, save_all=True, append_images=pal[1:], duration=int(1000 / fps), loop=0, optimize=True)


def frames(raw, tag, job):
    clip, view = job.split(":")[:2]
    return sorted(glob.glob(os.path.join(raw, tag, "%s_%s_[0-9][0-9][0-9].png" % (clip, view))))


def main():
    v13, v14, helm, armor, out = [os.path.abspath(a) for a in sys.argv[1:6]]
    raw = os.path.join(out, "frames")
    for d in ("gif", "compare", "armor"):
        os.makedirs(os.path.join(out, d), exist_ok=True)
    capture(v13, helm, os.path.join(raw, "v13"), PAIRS)
    capture(v14, helm, os.path.join(raw, "v14"), sorted(set(CLIPS + PAIRS)))
    capture(v14, helm, os.path.join(raw, "v14_armor"), TURN + WORN + ["LH_attack_over:-35", "LH_walk_armed:three"], armor)
    for job in CLIPS:
        gif(frames(raw, "v14", job), os.path.join(out, "gif", "v14_%s.gif" % job.replace(":", "_")))
    for job in PAIRS:
        side_by_side(frames(raw, "v13", job), frames(raw, "v14", job),
                     os.path.join(out, "compare", "%s.gif" % job.replace(":", "_")), ("V1.3", "V1.4"))
    for job in ["LH_attack_over:-35", "LH_walk_armed:three"]:
        gif(frames(raw, "v14_armor", job), os.path.join(out, "armor", "armor_%s.gif" % job.replace(":", "_")))
    turn = [os.path.join(raw, "v14_armor", frame_name(j)) for j in TURN]
    gif(turn, os.path.join(out, "armor", "armor_turntable.gif"), px=420, fps=3)
    sheet([os.path.join(raw, "v14_armor", frame_name(j)) for j in WORN], os.path.join(out, "armor", "armor_in_clips.jpg"),
          4, labels=[j.split(":")[0][3:] + " t=" + j.split(":")[4] for j in WORN])
    print("REVIEW", out, len(glob.glob(os.path.join(out, "*", "*.gif"))), "gifs")


if __name__ == "__main__":
    main()
