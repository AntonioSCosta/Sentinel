"""Lusitanian Heavy V1 vs V1.1 review media: Godot captures of both GLBs (validate.gd --capture, same kit, same
cameras) turned into per-clip GIFs, still pairs and close-ups for the phone review page and the report.

usage: python review_v11.py <V1 glb> <V1.1 glb> <out dir>   (env GODOT = Godot 4 binary; needs xvfb-run)
Writes <out>/gif/{v1,v11}_<clip>_<view>.gif, <out>/stills/*.png (V1 | V1.1 side by side) and <out>/closeups/*.png."""
import glob
import os
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
CI = os.path.normpath(os.path.join(HERE, "..", ".."))
GODOT = os.environ.get("GODOT", "godot")
KIT = os.path.join(CI, "..", "assets", "kit", "models")

# clip:view[:dist[:height[:time]]] jobs (validate.gd --plan); no time = the whole clip at 20 fps
CLIPS = {
    "v1": ["LH_walk:three", "LH_run:side", "LH_guard:three", "LH_block:three", "LH_attack:three", "LH_attack2:three",
           "LH_attack2:side", "LH_attack:side"],
    "v11": ["LH_idle_falcata:three", "LH_idle_spear:three", "LH_walk_armed:three", "LH_run_armed:side", "LH_defrun:three",
            "LH_guard:three", "LH_block:three", "LH_attack:three", "LH_attack:side", "LH_attack:front"],
}
# still pairs: (name, V1 job, V1.1 job)
PAIRS = [
    # as the V1 review saw it: LH_idle after another clip, no skeleton reset (bones without tracks keep that pose)
    ("rest_as_reviewed_front", "LH_guard>LH_idle~bare:front:3.4:1.0:1.0", "LH_guard>LH_idle:front:3.4:1.0:1.0"),
    ("rest_as_reviewed_side", "LH_guard>LH_idle~bare:side:3.4:1.0:1.0", "LH_guard>LH_idle:side:3.4:1.0:1.0"),
    ("rest_front", "LH_idle~bare:front:3.4:1.0:1.0", "LH_idle:front:3.4:1.0:1.0"),
    ("rest_side", "LH_idle~bare:side:3.4:1.0:1.0", "LH_idle:side:3.4:1.0:1.0"),
    ("rest_armed_front", "LH_idle:front:3.4:1.0:1.0", "LH_idle_falcata:front:3.4:1.0:1.0"),
    ("rest_armed_side", "LH_idle:side:3.4:1.0:1.0", "LH_idle_falcata:side:3.4:1.0:1.0"),
    ("guard_three", "LH_guard:three:3.4:1.0:0.0", "LH_guard:three:3.4:1.0:0.0"),
    ("guard_side", "LH_guard:side:3.4:1.0:0.0", "LH_guard:side:3.4:1.0:0.0"),
    ("block_three", "LH_block:three:3.4:1.0:0.5", "LH_block:three:3.4:1.0:0.3"),
    ("attack_windup_side", "LH_attack2:side:3.4:1.0:0.5", "LH_attack:side:3.4:1.0:0.28"),
    ("attack_strike_side", "LH_attack2:side:3.4:1.0:0.9", "LH_attack:side:3.4:1.0:0.44"),
    ("attack_strike_front", "LH_attack2:front:3.4:1.0:0.9", "LH_attack:front:3.4:1.0:0.44"),
]
CLOSE = {
    "v1": ["LH_guard:three:1.8:1.15:0.0", "LH_walk:threeleft:1.8:1.0:0.3", "LH_attack2:three:2.2:1.0:0.9"],
    "v11": ["LH_guard:three:1.8:1.15:0.0", "LH_block:three:1.8:1.2:0.3", "LH_walk_armed:threeleft:1.8:1.0:0.3",
            "LH_idle_falcata:threeleft:1.8:1.0:1.0", "LH_idle_spear:three:2.4:1.2:1.0", "LH_run_armed:threeleft:1.9:1.0:0.2",
            "LH_defrun:three:2.0:1.1:0.2", "LH_attack:three:2.2:1.1:0.44", "LH_attack:three:2.2:1.1:0.58"],
}


def capture(glb, out, jobs, sockets="v11"):
    os.makedirs(out, exist_ok=True)
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x1024x24", GODOT, "--rendering-driver", "opengl3", "--path",
           os.path.join(HERE, "godot"), "-s", "validate.gd", "--", "--glb", glb, "--kit", KIT, "--capture", out,
           "--plan", ",".join(jobs), "--kit-sockets", sockets]
    log = subprocess.run(cmd, capture_output=True, text=True).stdout
    assert "CAPTURED" in log, log[-2000:]


def frame_name(job):
    p = job.split(":")
    return "%s_%s_%03d.png" % (p[0].replace(">", "-").replace("~", "-"), p[1], round(float(p[4]) * 100))


def label(im, text):
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 8 + 7 * len(text), 18], fill=(255, 255, 255))
    d.text((5, 4), text, fill=(20, 20, 20))
    return im


def gif(frames, out, px=360, fps=20):
    ims = [Image.open(f).convert("RGB").resize((px, px), Image.LANCZOS) for f in frames]
    pal = [im.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE) for im in ims]
    pal[0].save(out, save_all=True, append_images=pal[1:], duration=int(1000 / fps), loop=0, optimize=True)


def main():
    v1, v11, out = sys.argv[1:4]
    raw = os.path.join(out, "frames")
    glbs = {"v1": v1, "v11": v11}
    for ver, jobs in CLIPS.items():
        capture(glbs[ver], os.path.join(raw, ver), jobs, "v1" if ver == "v1" else "v11")
        os.makedirs(os.path.join(out, "gif"), exist_ok=True)
        for job in jobs:
            clip, view = job.split(":")[:2]
            frames = sorted(glob.glob(os.path.join(raw, ver, "%s_%s_[0-9][0-9][0-9].png" % (clip, view))))
            gif(frames, os.path.join(out, "gif", "%s_%s_%s.gif" % (ver, clip, view)))
    for ver in glbs:
        capture(glbs[ver], os.path.join(raw, ver + "_still"), [p[1 if ver == "v1" else 2] for p in PAIRS], "v1" if ver == "v1" else "v11")
        capture(glbs[ver], os.path.join(raw, ver + "_close"), CLOSE[ver], "v1" if ver == "v1" else "v11")
    os.makedirs(os.path.join(out, "stills"), exist_ok=True)
    for name, a, b in PAIRS:
        ia = label(Image.open(os.path.join(raw, "v1_still", frame_name(a))).convert("RGB"), "V1  " + a.split(":")[0].replace("~bare", ""))
        ib = label(Image.open(os.path.join(raw, "v11_still", frame_name(b))).convert("RGB"), "V1.1  " + b.split(":")[0])
        pair = Image.new("RGB", (ia.width + ib.width + 6, ia.height), (255, 255, 255))
        pair.paste(ia, (0, 0))
        pair.paste(ib, (ia.width + 6, 0))
        pair.save(os.path.join(out, "stills", name + ".png"))
    os.makedirs(os.path.join(out, "closeups"), exist_ok=True)
    for ver in glbs:
        for job in CLOSE[ver]:
            im = label(Image.open(os.path.join(raw, ver + "_close", frame_name(job))).convert("RGB"),
                       "%s  %s t=%s" % ("V1" if ver == "v1" else "V1.1", job.split(":")[0], job.split(":")[4]))
            im.save(os.path.join(out, "closeups", "%s_%s.png" % (ver, frame_name(job)[:-4])))
    print("REVIEW", out, len(glob.glob(os.path.join(out, "gif", "*.gif"))), "gifs")


if __name__ == "__main__":
    main()
