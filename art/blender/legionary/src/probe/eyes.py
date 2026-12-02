import sys

sys.path.insert(0, "/workspace/chats/748cf67c8e2d03b646507102/art/blender/legionary/src")
from lib import io as BIO

body, eyes = BIO.load_bundle()
lo, hi = BIO.mesh_bounds(body)
print("BODY", tuple(round(v, 3) for v in lo), tuple(round(v, 3) for v in hi))
for e in eyes:
    lo, hi = BIO.mesh_bounds(e)
    print("EYE", e.name, tuple(round(v, 3) for v in lo),
          tuple(round(v, 3) for v in hi), "loc",
          tuple(round(v, 3) for v in e.location))
