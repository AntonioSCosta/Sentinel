"""Reduces render.py's pictures to pack pixels: box-sampled to size, hard alpha, a dark seam on the shaded side of the
silhouette and the same quantisation as tools/vau_art/build.js.   python bake.py RENDER_DIR   writes assets/vau/v_*.png and village.json,
which says how far above each picture's lower edge the middle of its footprint lies (states of a building share it)."""
import glob
import json
import math
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SS = 6
ORIGIN = 1.6 * math.cos(math.radians(28)) * 20      # render.py: camera height offset, elevation, PX_PER_UNIT
out = Path(__file__).resolve().parents[2] / "assets/vau"


def drop_specks(mask, least=12):
    """Clears islands smaller than `least` pixels: a lone blade of grass reads as dirt on the screen."""
    seen = np.zeros_like(mask)
    for y, x in zip(*np.nonzero(mask)):
        if seen[y, x]:
            continue
        seen[y, x] = True
        island, k = [(y, x)], 0
        while k < len(island):
            cy, cx = island[k]
            k += 1
            for ny in range(max(cy - 1, 0), min(cy + 2, mask.shape[0])):
                for nx in range(max(cx - 1, 0), min(cx + 2, mask.shape[1])):
                    if mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        island.append((ny, nx))
        if len(island) < least:
            for q in island:
                mask[q] = False
    return mask


index = out / "village.json"
feet = json.loads(index.read_text()) if index.exists() else {}
for f in sorted(glob.glob(sys.argv[1] + "/v_*.png")):
    im = Image.open(f).convert("RGBa")
    w, h = im.width // SS, im.height // SS
    a = np.asarray(im.resize((w, h), Image.BOX)).astype(float)
    alpha = a[..., 3]
    rgb = a[..., :3] / np.maximum(alpha, 1)[..., None] * 255
    solid = drop_specks(alpha > 120)
    # local contrast, so blocks and straw still read at this size
    lum = np.where(solid, rgb.mean(-1), 0)
    blur = np.asarray(Image.fromarray(lum.astype("uint8")).resize((w // 2, h // 2), Image.BOX).resize((w, h), Image.BILINEAR)).astype(float)
    rgb += (np.clip(lum - blur, -30, 30) * .5)[..., None]
    pad = np.pad(solid, 1)
    shaded = solid & ~(pad[2:, 1:-1] & pad[1:-1, 2:])
    lit = solid & ~shaded & ~(pad[:-2, 1:-1] & pad[1:-1, :-2])
    rgb[shaded] = rgb[shaded] * .5 + np.array([8, 8, 14]) * .5
    rgb[lit] *= .8
    rgb = np.clip(np.round((rgb * 1.09 - 9) / 6) * 6, 0, 255)
    img = np.dstack([rgb, np.where(solid, 255, 0)]).astype("uint8")
    ys, xs = np.nonzero(solid)
    half = max(w // 2 - xs.min(), xs.max() + 1 - w // 2)        # keep the model's own centre line
    Image.fromarray(img[ys.min():ys.max() + 1, w // 2 - half:w // 2 + half]).save(out / os.path.basename(f))
    feet[Path(f).stem] = int(ys.max() + 1 - round(h / 2 + ORIGIN))
    print(Path(f).stem, half * 2, ys.max() + 1 - ys.min(), feet[Path(f).stem])
index.write_text(json.dumps(feet, indent=1, sort_keys=True) + "\n")
