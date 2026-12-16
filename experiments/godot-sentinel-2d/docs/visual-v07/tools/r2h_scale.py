"""Regional scale comparison at 4 px per km: the current 160x104 km region (schematic drawn from region.json data) beside the R2-H 280x256 km concept."""
import json, numpy as np
from PIL import Image, ImageDraw, ImageFont
S = __import__('os').environ.get('R2H_WORK', 'work')
R = json.load(open(__import__('os').environ.get('R2H_PROJECT', '..') + '/data/campaign/region.json')); A = json.load(open(f'{S}/out/area.json'))
F = lambda s: ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', s)
COL = {'.': (150, 158, 104), '=': (170, 140, 96), ':': (160, 140, 100), 'f': (78, 104, 60), 'h': (132, 130, 92), 'M': (128, 120, 108), '~': (84, 116, 132), 'o': (120, 140, 140), 'b': (150, 120, 90), 'r': (110, 100, 80)}
g = np.array([[COL.get(c, (150, 150, 150)) for c in row] for row in R['rows']], np.uint8)
cur = Image.fromarray(g).resize((160 * 4, 104 * 4), Image.NEAREST)
new = Image.open(f'{S}/out/r2h_region_clean_half.png').resize((280 * 4, 256 * 4), Image.LANCZOS)
im = Image.new('RGB', (160 * 4 + 280 * 4 + 120, 256 * 4 + 170), (20, 16, 12)); d = ImageDraw.Draw(im)
im.paste(cur, (40, 90)); im.paste(new, (160 * 4 + 80, 90))
d.text((40, 24), 'Regional scale comparison at 4 px per km', font=F(26), fill=(214, 178, 96))
d.multiline_text((40, 90 + 104 * 4 + 16), f"Before (V0.7.1): 160 x 104 km\n{A['current']['km2_total']:,} km² total, {A['current']['km2_passable']:,} km² passable\n{A['current']['sites']} places\n\nSchematic drawn from the cells of\ndata/campaign/region.json, not a\nscreenshot.", font=F(16), fill=(236, 226, 204), spacing=6)
d.text((160 * 4 + 80, 90 + 256 * 4 + 14), f"After (R2-H concept): 280 x 256 km · {A['proposed']['km2_total']:,} km² total, {A['proposed']['km2_passable']:,} km² passable · {A['proposed']['sites']} places · {A['ratio_total']}x total, {A['ratio_passable']}x passable", font=F(16), fill=(236, 226, 204))
# 50 km bar
for i in range(5): d.rectangle([40 + i * 40, 1000 + i * 0, 40 + (i + 1) * 40, 1008], fill=(214, 178, 96) if i % 2 == 0 else (60, 50, 36), outline=(214, 178, 96))
d.text((40, 1014), '0', font=F(14), fill=(236, 226, 204)); d.text((210, 1014), '50 km', font=F(14), fill=(236, 226, 204))
im.save(f'{S}/out/r2h_scale.png'); print(im.size)
