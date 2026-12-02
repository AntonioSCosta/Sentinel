#!/usr/bin/env python3
"""Compose the five-view comparison sheet from the approval renders."""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
RENDERS = os.path.join(ROOT, "evidence", "renders")
OUT = os.path.join(ROOT, "evidence", "comparison.png")

PANELS = [
    ("01_front_neutral.png", "Front"),
    ("02_profile_neutral.png", "Profile"),
    ("03_back_neutral.png", "Back"),
    ("04_threeq_neutral.png", "Three-quarter"),
    ("06_full_no_shield_neutral.png", "Full body, no shield"),
]

BG = (26, 26, 28)
FG = (232, 230, 225)
MUTED = (150, 148, 142)
PANEL_W = 456
GAP = 18
MARGIN = 28
TITLE_H = 78
LABEL_H = 44

FONT_DIRS = [
    "/usr/share/fonts/truetype/dejavu",
    "/usr/share/fonts/truetype/liberation",
]


def font(size, bold=False):
    names = ["DejaVuSans-Bold.ttf", "DejaVuSans.ttf"] if bold else ["DejaVuSans.ttf"]
    for d in FONT_DIRS:
        for n in names:
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def main():
    images = []
    for name, label in PANELS:
        path = os.path.join(RENDERS, name)
        if not os.path.exists(path):
            sys.exit("missing render: %s" % path)
        im = Image.open(path).convert("RGB")
        h = round(PANEL_W * im.height / im.width)
        images.append((im.resize((PANEL_W, h), Image.LANCZOS), label))

    panel_h = max(im.height for im, _ in images)
    width = MARGIN * 2 + len(images) * PANEL_W + (len(images) - 1) * GAP
    height = TITLE_H + panel_h + LABEL_H + MARGIN

    sheet = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(sheet)

    draw.text((MARGIN, 20), "Legionary, Republican Rome, c. 147 BC",
              font=font(30, bold=True), fill=FG)
    draw.text((MARGIN, 54),
              "Contained realism  ·  neutral studio light  ·  Blender 4.2.9 Cycles",
              font=font(19), fill=MUTED)

    x = MARGIN
    for im, label in images:
        y = TITLE_H
        sheet.paste(im, (x, y))
        text = draw.textbbox((0, 0), label, font=font(21))
        tw = text[2] - text[0]
        draw.text((x + (PANEL_W - tw) / 2, y + panel_h + 12), label,
                  font=font(21), fill=FG)
        x += PANEL_W + GAP

    sheet.save(OUT)
    print("WROTE", OUT, sheet.size)


if __name__ == "__main__":
    main()
