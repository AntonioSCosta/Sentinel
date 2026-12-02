import sys
import bpy

path = sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=path)
print("OBJECTS")
for ob in sorted(bpy.data.objects, key=lambda o: o.name):
    if ob.type != 'MESH':
        print(" -", ob.name, ob.type)
        continue
    mats = [m.name if m else "None" for m in ob.data.materials]
    bb = [ob.matrix_world @ v.co for v in ob.data.vertices[:0]]
    xs = [(ob.matrix_world @ v.co) for v in ob.data.vertices]
    if xs:
        zmin = min(p.z for p in xs)
        zmax = max(p.z for p in xs)
        xmin = min(p.x for p in xs)
        xmax = max(p.x for p in xs)
    else:
        zmin = zmax = xmin = xmax = 0.0
    print(" * %-22s v=%-7d z=%.3f..%.3f x=%.3f..%.3f mats=%s"
          % (ob.name, len(ob.data.vertices), zmin, zmax, xmin, xmax,
             ",".join(mats)))
