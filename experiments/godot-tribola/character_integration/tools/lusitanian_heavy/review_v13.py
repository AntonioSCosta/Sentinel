"""Lusitanian Heavy V1.3 review media: Godot captures (validate.gd --capture) of V1.2 and V1.3, each with its own
helmet, turned into per-clip GIFs, V1.2 | V1.3 side-by-side GIFs of the clips the V1.3 brief names (both thrusts,
armed walk, caetra carry), close-ups of both hands at each key moment, an old-vs-new helmet turntable and stills,
and a sheet of the new helmet in every armed clip.

usage: python review_v13.py <v12 glb> <v12 helmet> <v13 glb> <v13 helmet> <out dir>  (env GODOT; needs xvfb-run)"""
import glob
import os
import sys

from PIL import Image

from review_v11 import frame_name, gif, label
from review_v12 import capture

CLIPS = ["LH_idle_spear:three", "LH_walk_armed:three", "LH_walk_armed:threeleft", "LH_run_armed:side",
         "LH_defrun:three", "LH_defrun:threeleft", "LH_guard:three", "LH_block:three", "LH_attack:three",
         "LH_attack:threeleft", "LH_attack:side", "LH_attack_high:three", "LH_attack_high:threeleft",
         "LH_attack_high:side"]
# V1.2 | V1.3 pairs for the phone page
PAIRS = ["LH_attack:three", "LH_attack:threeleft", "LH_attack_high:three", "LH_attack_high:threeleft",
         "LH_walk_armed:three", "LH_walk_armed:threeleft", "LH_defrun:threeleft", "LH_run_armed:side"]
# key moments per version: windup, strike, recovery from each version's attack_phases
MOMENTS = {
    "v12": {"LH_idle_spear": [1.0], "LH_walk_armed": [0.3], "LH_run_armed": [0.2], "LH_defrun": [0.2],
            "LH_guard": [0.0], "LH_block": [0.3], "LH_attack": [0.18, 0.40, 0.6], "LH_attack_high": [0.24, 0.5, 0.7]},
    "v13": {"LH_idle_spear": [1.0], "LH_walk_armed": [0.3], "LH_run_armed": [0.2], "LH_defrun": [0.2],
            "LH_guard": [0.0], "LH_block": [0.3], "LH_attack": [0.18, 0.36, 0.6], "LH_attack_high": [0.24, 0.42, 0.7]},
}
# hands: 1.1 m from the hands, 35 = caetra side, -35 = spear side
HANDS = {v: ["%s:%s:1.1:1.05:%s" % (c, view, t) for c, ts in m.items() for t in ts for view in ("35", "-35")]
         for v, m in MOMENTS.items()}
YAWS = list(range(0, 360, 30))
TURN = ["LH_idle:%d:0.95:1.63:0.5" % y for y in YAWS]
STILLS = ["LH_idle:%s:0.95:1.63:0.5" % v for v in ("0", "90", "180", "35")]
# the new helmet over the head in every armed clip at a telling moment (beard, hair, neck flange)
HEADS = ["%s:%s:1.0:1.6:%s" % j for j in [("LH_walk_armed", "side", 0.3), ("LH_run_armed", "side", 0.2),
                                          ("LH_defrun", "35", 0.2), ("LH_guard", "35", 0.0), ("LH_block", "35", 0.3),
                                          ("LH_attack", "side", 0.36), ("LH_attack_high", "side", 0.42),
                                          ("LH_idle_spear", "back", 1.0)]]


def side_by_side(a, b, out, px=300, fps=20):
    """GIF with V1.2 frames on the left and V1.3 on the right; the shorter clip holds its last frame."""
    n = max(len(a), len(b))
    fr = []
    for i in range(n):
        im = Image.new("RGB", (px * 2, px), "white")
        for k, (seq, tag) in enumerate(((a, "V1.2"), (b, "V1.3"))):
            im.paste(label(Image.open(seq[min(i, len(seq) - 1)]).convert("RGB").resize((px, px), Image.LANCZOS), tag),
                     (k * px, 0))
        fr.append(im)
    pal = [f.quantize(colors=160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE) for f in fr]
    pal[0].save(out, save_all=True, append_images=pal[1:], duration=int(1000 / fps), loop=0, optimize=True)


def sheet(paths, out, cols, px=360, labels=None):
    rows = (len(paths) + cols - 1) // cols
    sh = Image.new("RGB", (px * cols, px * rows), "white")
    for i, p in enumerate(paths):
        im = Image.open(p).convert("RGB").resize((px, px), Image.LANCZOS)
        sh.paste(label(im, labels[i]) if labels else im, ((i % cols) * px, (i // cols) * px))
    sh.save(out, quality=88)


def main():
    v12, h12, v13, h13, out = [os.path.abspath(a) for a in sys.argv[1:6]]
    raw = os.path.join(out, "frames")
    for d in ("gif", "compare", "closeups", "helmet"):
        os.makedirs(os.path.join(out, d), exist_ok=True)
    for tag, glb, helm in (("v12", v12, h12), ("v13", v13, h13)):
        capture(glb, helm, os.path.join(raw, tag), CLIPS)
        capture(glb, helm, os.path.join(raw, tag + "_hands"), HANDS[tag])
        capture(glb, helm, os.path.join(raw, tag + "_helm"), TURN + STILLS)
        if tag == "v13":
            capture(glb, helm, os.path.join(raw, "v13_heads"), HEADS)
            for job in CLIPS:
                clip, view = job.split(":")[:2]
                gif(sorted(glob.glob(os.path.join(raw, tag, "%s_%s_[0-9][0-9][0-9].png" % (clip, view)))),
                    os.path.join(out, "gif", "v13_%s_%s.gif" % (clip, view)))
        for job in HANDS[tag]:
            p = job.split(":")
            side = "caetra side" if p[1] == "35" else "spear side"
            im = label(Image.open(os.path.join(raw, tag + "_hands", frame_name(job))).convert("RGB"),
                       "%s  %s t=%s  %s" % (tag.upper().replace("V1", "V1."), p[0], p[4], side))
            im.save(os.path.join(out, "closeups", "%s_%s.png" % (tag, frame_name(job)[:-4])))
    for job in PAIRS:
        clip, view = job.split(":")
        seq = [sorted(glob.glob(os.path.join(raw, t, "%s_%s_[0-9][0-9][0-9].png" % (clip, view)))) for t in ("v12", "v13")]
        side_by_side(seq[0], seq[1], os.path.join(out, "compare", "%s_%s.gif" % (clip, view)))
    turn = [[os.path.join(raw, t + "_helm", frame_name(j)) for j in TURN] for t in ("v12", "v13")]
    side_by_side(turn[0], turn[1], os.path.join(out, "helmet", "helmet_turntable.gif"), px=300, fps=3)
    names = ["front", "side", "back", "three-quarter"]
    sheet([os.path.join(raw, t + "_helm", frame_name(j)) for t in ("v12", "v13") for j in STILLS],
          os.path.join(out, "helmet", "helmet_views.jpg"), 4,
          labels=["%s %s" % (t, n) for t in ("V1.2 cap", "V1.3 bronze") for n in names])
    sheet([os.path.join(raw, "v13_heads", frame_name(j)) for j in HEADS], os.path.join(out, "helmet", "helmet_in_clips.jpg"),
          4, labels=[j.split(":")[0][3:] + " t=" + j.split(":")[4] for j in HEADS])
    print("REVIEW", out, len(glob.glob(os.path.join(out, "*", "*.gif"))), "gifs",
          len(glob.glob(os.path.join(out, "closeups", "*.png"))), "close-ups")


if __name__ == "__main__":
    main()
