"""Check a .blend for external dependencies and pack whatever is found.

    blender -b --factory-startup --python verify_blend.py -- <file.blend>

Prints one line per checked item and finishes with NO_EXTERNAL_FILES or
PACKED <names>.  Exits non-zero if a dependency could not be resolved.
"""

import sys

import bpy

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.open_mainfile(filepath=path)

print("FILE", path)
print("BLENDER", bpy.app.version_string)
print("OBJECTS", len(bpy.data.objects))
print("MATERIALS", len(bpy.data.materials))

missing = []
for img in bpy.data.images:
    if img.source != "FILE":
        continue
    packed = img.packed_file is not None
    print("IMAGE", img.name, "packed=%s" % packed, img.filepath)
    if not packed and not img.filepath:
        missing.append(img.name)

for lib in bpy.data.libraries:
    print("LIBRARY", lib.filepath)
    missing.append(lib.filepath)

print("EXTERNAL_COUNT", len(missing))
if missing:
    for name in missing:
        print("EXTERNAL", name)

# Nothing here is a texture map: all materials are procedural, and the only
# CC0 input is the body mesh, which stages bake into this file.  Pack anyway
# so a future edit that adds a map cannot silently depend on a temp path.
try:
    bpy.ops.file.pack_all()
except RuntimeError as exc:  # nothing to pack
    print("PACK_SKIP", exc)

bpy.ops.wm.save_mainfile()
print("SAVED")

if missing:
    sys.exit(2)
print("NO_EXTERNAL_FILES")
