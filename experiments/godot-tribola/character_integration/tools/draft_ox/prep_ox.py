"""Draft ox, step 1: normalise the Meshy mesh (facing, ground, scale) and decimate it to game LODs.

Run with Blender as a Python module (pip install bpy==5.3.1), or inside Blender:
    python prep_ox.py -- <meshy.glb> <out.blend>
Writes a .blend with OX_LOD0 / OX_LOD1 and the Meshy material, facing -Y (glTF +Z), feet on z = 0, and prints the
measurements build_ox.py reads (back height, leg columns).
"""
import bpy, bmesh, sys, json
from mathutils import Vector, Matrix

BACK_HEIGHT_M = 1.28      # top of the back at mid-body: a small Iron Age / Roman-era draft ox fits the cart's yoke
LOD_TRIS = {"OX_LOD0": 16000, "OX_LOD1": 4000}

src, out = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
# glTF splits vertices along UV seams; weld them so decimation and bone heat see one connected surface (the UVs stay
# per corner, so the seams survive in the texture)
bm = bmesh.new()
bm.from_mesh(me)
n0 = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
print("welded", n0, "->", len(bm.verts))
bm.to_mesh(me)
bm.free()
co = [v.co.copy() for v in me.vertices]
ys = [c.y for c in co]
y0, y1 = min(ys), max(ys)
L = y1 - y0
# the head end carries the horns: the widest vertices in the top 15 % of the height
zt = max(c.z for c in co) - 0.15 * (max(c.z for c in co) - min(c.z for c in co))
top = [c for c in co if c.z > zt]
wide = sorted(top, key=lambda c: -abs(c.x))[:200]
head_y = sum(c.y for c in wide) / len(wide)
if head_y > (y0 + y1) / 2:   # head toward +Y: turn to -Y
    ob.data.transform(Matrix.Rotation(3.14159265, 4, 'Z'))
    co = [v.co.copy() for v in me.vertices]
    ys = [c.y for c in co]
    y0, y1 = min(ys), max(ys)
zmin = min(c.z for c in co)
mid = [c for c in co if y0 + 0.4 * L < c.y < y0 + 0.6 * L]
back = max(c.z for c in mid) - zmin
s = BACK_HEIGHT_M / back
xc = sum(c.x for c in co) / len(co)
ob.data.transform(Matrix.Translation((-xc, 0, -zmin)))
ob.data.transform(Matrix.Scale(s, 4))
ys = [v.co.y for v in me.vertices]
ob.data.transform(Matrix.Translation((0, -(min(ys) + max(ys)) / 2, 0)))
print("scale", round(s, 4), "back before", round(back, 3))

tris0 = sum(len(p.vertices) - 2 for p in me.polygons)
for name, tris in LOD_TRIS.items():
    lod = ob.copy()
    lod.data = ob.data.copy()
    lod.name = lod.data.name = name
    bpy.context.collection.objects.link(lod)
    m = lod.modifiers.new("dec", 'DECIMATE')
    m.ratio = tris / tris0
    m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = lod
    bpy.ops.object.modifier_apply(modifier="dec")
    bpy.ops.object.shade_smooth()
    print(name, sum(len(p.vertices) - 2 for p in lod.data.polygons), "tris")
bpy.data.objects.remove(ob)


def remove_nose_ring(lod):
    """The Meshy model came with a bull's nose ring hanging under the nostrils (no Roman draft ox wore one): its
    vertices fold into the lower lip, leaving the muzzle's silhouette."""
    n = 0
    for v in lod.data.vertices:
        c = v.co
        if c.y < -1.098 and c.z < 0.926 and abs(c.x) < 0.05:
            v.co = Vector((c.x * 0.3, -1.085, 0.915))
            n += 1
    print("nose ring", lod.name, n, "vertices folded")


def grade_textures():
    """Art direction: coat 12 % darker, matte hide (roughness >= 0.85, no metal), horn bases ivory-grey, not white."""
    import numpy as np
    mat = bpy.data.objects["OX_LOD0"].active_material
    links = {l.to_socket.name: l.from_node for l in mat.node_tree.links if l.to_node.type == 'BSDF_PRINCIPLED'}
    base = links["Base Color"].image
    px = np.empty(base.size[0] * base.size[1] * 4, dtype=np.float32)
    base.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    w, h = base.size
    # horn faces in UV space -> mask
    from PIL import Image, ImageDraw
    mask = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(mask)
    me = bpy.data.objects["OX_LOD0"].data
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        if all(me.vertices[i].co.z > 1.30 and abs(me.vertices[i].co.x) > 0.09 for i in poly.vertices):
            dr.polygon([(uv[li].uv.x * w, (1 - uv[li].uv.y) * h) for li in poly.loop_indices], fill=255)
    m = np.asarray(mask, dtype=np.float32)[::-1].reshape(-1) / 255.0   # Blender pixels start at the bottom row
    lum = px[:, :3].mean(axis=1)
    ivory = np.array([0.62, 0.58, 0.50], dtype=np.float32)
    k = (m * np.clip((lum - 0.45) / 0.3, 0, 1) * 0.55)[:, None]
    px[:, :3] = px[:, :3] * (1 - k) + ivory * k
    px[:, :3] *= np.where(m[:, None] > 0, 1.0, 0.88)
    base.pixels.foreach_set(px.reshape(-1))
    base.update()
    print("graded base colour", base.name, "horn pixels", int((m > 0).sum()))
    # the metallic-roughness map is the image feeding the Separate Color node (the normal map feeds Normal Map)
    img = next((n.inputs[0].links[0].from_node.image for n in mat.node_tree.nodes
                if n.type == 'SEPARATE_COLOR' and n.inputs[0].is_linked), None)
    if img is not None:
        q = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(q)
        q = q.reshape(-1, 4)
        q[:, 1] = np.maximum(q[:, 1], 0.85)   # glTF: G = roughness, B = metallic
        q[:, 2] = 0.0
        img.pixels.foreach_set(q.reshape(-1))
        img.update()
        print("matte", img.name)
    for im in bpy.data.images:
        if im.has_data and im.is_dirty:
            im.pack()


for name in LOD_TRIS:
    remove_nose_ring(bpy.data.objects[name])
grade_textures()

lod = bpy.data.objects["OX_LOD0"]
vs = [v.co for v in lod.data.vertices]
info = {"length": max(v.y for v in vs) - min(v.y for v in vs), "width": max(v.x for v in vs) - min(v.x for v in vs),
        "height": max(v.z for v in vs), "y_min": min(v.y for v in vs), "y_max": max(v.y for v in vs)}
print("INFO", json.dumps({k: round(v, 3) for k, v in info.items()}))
bpy.ops.wm.save_as_mainfile(filepath=out)
