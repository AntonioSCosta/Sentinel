"""Assemble the PNG frames written by tools/record_playtest.gd into a short GIF.

    python tools/playtest_gif.py <frames-dir> <out.gif> [--step 2] [--duration-ms 90] [--colors 128]

No gameplay logic here: the recording is produced by the game itself.
"""
import argparse
import glob
import os

from PIL import Image


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("frames")
    parser.add_argument("out")
    parser.add_argument("--step", type=int, default=2, help="keep every Nth frame")
    parser.add_argument("--duration-ms", type=int, default=90)
    parser.add_argument("--colors", type=int, default=128)
    parser.add_argument("--width", type=int, default=0, help="resize before quantising (0 keeps the frame size)")
    args = parser.parse_args()

    files = sorted(glob.glob(os.path.join(args.frames, "frame_*.png")))
    if not files:
        raise SystemExit(f"no frames in {args.frames}")
    kept = files[:: max(1, args.step)]
    images = [Image.open(path).convert("RGB") for path in kept]
    if args.width:
        height = round(args.width * images[0].height / images[0].width)
        images = [im.resize((args.width, height), Image.LANCZOS) for im in images]
    paletted = [im.convert("P", palette=Image.ADAPTIVE, colors=args.colors) for im in images]
    paletted[0].save(
        args.out,
        save_all=True,
        append_images=paletted[1:],
        duration=args.duration_ms,
        loop=0,
        optimize=True,
        disposal=2,
    )
    size_mb = os.path.getsize(args.out) / (1024 * 1024)
    print(f"{args.out}: {len(paletted)} frames, {len(paletted) * args.duration_ms / 1000:.1f}s, {size_mb:.1f} MB")


if __name__ == "__main__":
    main()
