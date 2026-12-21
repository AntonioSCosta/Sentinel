"""assets/vau/v_crops.png: 4 variants (columns) of standing barley, stubble and burnt stalks, 16x18 each.
python tools/village_art/crops.py"""
import random
from pathlib import Path

from PIL import Image

W, H = 16, 18
hexc = lambda h: tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)
KINDS = [   # stalk colours, ear colours, height, stalks, dark foot
    (["5f7030", "71803a", "87914a"], ["b7a452", "cdb968", "a28f45"], (9, 14), 7, "3c4524"),
    (["8b7543", "a08850", "76623a"], [], (2, 5), 6, "57462c"),
    (["2c2621", "3a312a", "231f1c"], [], (2, 8), 5, "1c1917"),
]
rng = random.Random(147)
img = Image.new("RGBA", (W * 4, H * len(KINDS)))
for r, (stalks, ears, tall, n, foot) in enumerate(KINDS):
    for v in range(4):
        cell = Image.new("RGBA", (W, H))
        for x in range(4, 12):
            if rng.random() < .7:
                cell.putpixel((x, H - 2), hexc(foot))
        for _ in range(n):
            x, h, lean = rng.uniform(3.5, 11.5), rng.randint(*tall), rng.uniform(-.22, .22)
            c = hexc(rng.choice(stalks))
            for y in range(h):
                cell.putpixel((max(0, min(W - 1, round(x + lean * y))), H - 2 - y), c)
            if ears:
                top = (round(x + lean * h), H - 2 - h)
                for dy in range(3 if r == 0 else 1):
                    if 0 <= top[0] < W and top[1] + dy >= 0:
                        cell.putpixel((top[0], top[1] + dy), hexc(rng.choice(ears)))
        img.paste(cell, (v * W, r * H))
img.save(Path(__file__).resolve().parents[2] / "assets/vau/v_crops.png")
