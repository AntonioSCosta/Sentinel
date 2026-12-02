import sys
import bpy

path = sys.argv[-1]
img = bpy.data.images.load(path)
w, h = img.size
px = list(img.pixels)
print("SIZE", w, h)


def at(u, v):
    x = min(max(int(u * w), 0), w - 1)
    y = min(max(int(v * h), 0), h - 1)
    i = 4 * (y * w + x)
    r, g, b = px[i], px[i + 1], px[i + 2]
    print("PX", round(u, 2), round(v, 2), round(r, 3), round(g, 3), round(b, 3))


for v in (0.01, 0.05, 0.10, 0.2, 0.4, 0.6, 0.8, 0.9, 0.95, 0.99):
    at(0.5, v)
for u in (0.02, 0.5, 0.98):
    for v in (0.3, 0.7):
        at(u, v)
