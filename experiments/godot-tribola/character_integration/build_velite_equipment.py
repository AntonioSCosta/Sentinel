"""Model the Roman Light velite's own equipment in Blender and export runtime GLBs with baked PBR maps.

ROM-EQ-004 parma: round centre-grip shield, 0.90 m (Polybius' three feet), dished wooden board covered in
  leather, iron edge binding and boss; the hand grips a horizontal bar inside the boss hollow.
ROM-EQ-005 hasta velitaris: light javelin, ~0.92 m ash shaft a finger thick, long thin iron shank with a small
  point (the head bends on impact), leather grip binding at the balance point.
Conventions match data/equipment-manifest.json: metres, Godot axes after glTF export (+Y up, +Z reference
face), origin at grip_center. Shield: grip_axis +X, top +Y, face +Z. Javelin: grip_axis +Y, tip +Y.
usage: blender -b --factory-startup -P build_velite_equipment.py -- <equipment_dir>"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 16; sc.cycles.device = "CPU"
    return sc


def material(name, color, rough, metal, noise_scale, noise_amt, bump, grain=None, bands=False):
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    nt = mat.node_tree; n = nt.nodes; l = nt.links
    bsdf = n["Principled BSDF"]
    tc = n.new("ShaderNodeTexCoord")
    noise = n.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = 8
    l.new(tc.outputs["Object"], noise.inputs["Vector"])
    src = noise.outputs["Fac"]
    if grain:  # wood grain: stretched wave along the shaft (object Z)
        mapn = n.new("ShaderNodeMapping"); mapn.inputs["Scale"].default_value = (grain, grain, 1.0)
        l.new(tc.outputs["Object"], mapn.inputs["Vector"])
        wave = n.new("ShaderNodeTexWave"); wave.wave_type = "BANDS" if bands else "RINGS"; wave.inputs["Scale"].default_value = 3
        if bands: wave.bands_direction = "X"; mapn.inputs["Scale"].default_value = (14.0, 1.0, 0.6)  # fine straight grain along the boards (Z)
        wave.inputs["Distortion"].default_value = 1.5 if bands else 6; wave.inputs["Detail"].default_value = 4
        l.new(mapn.outputs["Vector"], wave.inputs["Vector"])
        mix = n.new("ShaderNodeMix"); mix.data_type = "FLOAT"; mix.inputs["Factor"].default_value = 0.55
        l.new(noise.outputs["Fac"], mix.inputs["A"]); l.new(wave.outputs["Fac"], mix.inputs["B"])
        src = mix.outputs["Result"]
    ramp = n.new("ShaderNodeValToRGB")
    c0 = [max(0, c * (1 - noise_amt)) for c in color]; c1 = [min(1, c * (1 + noise_amt)) for c in color]
    ramp.color_ramp.elements[0].color = (*c0, 1); ramp.color_ramp.elements[1].color = (*c1, 1)
    l.new(src, ramp.inputs["Fac"]); l.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    rr = n.new("ShaderNodeMapRange"); rr.inputs["To Min"].default_value = rough - 0.12; rr.inputs["To Max"].default_value = rough + 0.12
    l.new(src, rr.inputs["Value"]); l.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = metal
    bm = n.new("ShaderNodeBump"); bm.inputs["Strength"].default_value = bump; bm.inputs["Distance"].default_value = 0.002
    l.new(src, bm.inputs["Height"]); l.new(bm.outputs["Normal"], bsdf.inputs["Normal"])
    mat["metal"] = metal
    mat["ramp"] = ramp.name
    return mat


def radial_wear(mat, rad, band=None):
    """Darken towards the rim and paint an optional ring band (r0, r1, rgb) on a shield face (object XZ plane)."""
    nt = mat.node_tree; n = nt.nodes; l = nt.links
    bsdf = n["Principled BSDF"]; ramp = n[mat["ramp"]]
    tc = [x for x in n if x.type == "TEX_COORD"][0]
    sep = n.new("ShaderNodeSeparateXYZ"); l.new(tc.outputs["Object"], sep.inputs["Vector"])
    r = n.new("ShaderNodeMath"); r.operation = "POWER"
    x2 = n.new("ShaderNodeMath"); x2.operation = "MULTIPLY"; l.new(sep.outputs["X"], x2.inputs[0]); l.new(sep.outputs["X"], x2.inputs[1])
    z2 = n.new("ShaderNodeMath"); z2.operation = "MULTIPLY"; l.new(sep.outputs["Z"], z2.inputs[0]); l.new(sep.outputs["Z"], z2.inputs[1])
    s2 = n.new("ShaderNodeMath"); s2.operation = "ADD"; l.new(x2.outputs[0], s2.inputs[0]); l.new(z2.outputs[0], s2.inputs[1])
    l.new(s2.outputs[0], r.inputs[0]); r.inputs[1].default_value = 0.5
    wear = n.new("ShaderNodeMapRange"); wear.inputs["From Min"].default_value = rad * 0.55; wear.inputs["From Max"].default_value = rad
    wear.inputs["To Min"].default_value = 1.0; wear.inputs["To Max"].default_value = 0.55
    l.new(r.outputs[0], wear.inputs["Value"])
    mul = n.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs["Factor"].default_value = 1.0
    l.new(ramp.outputs["Color"], mul.inputs["A"]); l.new(wear.outputs["Result"], mul.inputs["B"])
    out = mul.outputs["Result"]
    if band:
        r0, r1, rgb = band
        lo = n.new("ShaderNodeMath"); lo.operation = "GREATER_THAN"; lo.inputs[1].default_value = r0; l.new(r.outputs[0], lo.inputs[0])
        hi = n.new("ShaderNodeMath"); hi.operation = "LESS_THAN"; hi.inputs[1].default_value = r1; l.new(r.outputs[0], hi.inputs[0])
        both = n.new("ShaderNodeMath"); both.operation = "MULTIPLY"; l.new(lo.outputs[0], both.inputs[0]); l.new(hi.outputs[0], both.inputs[1])
        noise = [x for x in n if x.type == "TEX_NOISE"][0]
        fade = n.new("ShaderNodeMath"); fade.operation = "MULTIPLY"; l.new(both.outputs[0], fade.inputs[0])
        chip = n.new("ShaderNodeMapRange"); chip.inputs["From Min"].default_value = 0.35; chip.inputs["From Max"].default_value = 0.5
        l.new(noise.outputs["Fac"], chip.inputs["Value"]); l.new(chip.outputs["Result"], fade.inputs[1])  # worn, chipped paint
        paint = n.new("ShaderNodeMix"); paint.data_type = "RGBA"; l.new(fade.outputs[0], paint.inputs["Factor"])
        l.new(out, paint.inputs["A"]); paint.inputs["B"].default_value = (*rgb, 1)
        out = paint.outputs["Result"]
    l.new(out, bsdf.inputs["Base Color"])


def add_mesh(name, verts, faces, mat):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.update()
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    for p in me.polygons: p.use_smooth = True
    return ob


def lathe(profile, segments, axis="Z"):
    """Surface of revolution of (radius, height) points about the axis; returns verts, faces."""
    verts, faces = [], []
    for r, h in profile:
        for s in range(segments):
            a = 2 * math.pi * s / segments
            x, y = r * math.cos(a), r * math.sin(a)
            verts.append((x, y, h) if axis == "Z" else (x, h, y))
    for i in range(len(profile) - 1):
        for s in range(segments):
            a, b = i * segments + s, i * segments + (s + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    return verts, faces


def join(objs, name):
    bpy.context.view_layer.update()
    if bpy.context.object and bpy.context.object.mode != "OBJECT": bpy.ops.object.mode_set(mode="OBJECT")
    for o in bpy.context.view_layer.objects: o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join(); ob = bpy.context.object; ob.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    for p in me.polygons: p.use_smooth = True
    return ob


def bake_and_export(ob, size, path):
    """Smart-UV the object, bake colour / roughness / normal / metal from the node materials, and rebuild it
    with one glTF-friendly material (baseColor, metallicRoughness, normal)."""
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    imgs = {k: bpy.data.images.new(k, size, size, float_buffer=(k == "normal")) for k in ("color", "rough", "normal", "metal")}
    imgs["normal"].colorspace_settings.name = "Non-Color"
    sc = bpy.context.scene; sc.render.bake.margin = 8
    for k, typ in (("color", "DIFFUSE"), ("rough", "ROUGHNESS"), ("normal", "NORMAL"), ("metal", "EMIT")):
        for mat in ob.data.materials:
            nt = mat.node_tree
            node = nt.nodes.new("ShaderNodeTexImage"); node.image = imgs[k]; node.name = "bake"; nt.nodes.active = node
            bsdf = nt.nodes["Principled BSDF"]
            bsdf.inputs["Metallic"].default_value = 0.0 if k == "color" else mat["metal"]
            if k == "metal":
                bsdf.inputs["Emission Color"].default_value = (mat["metal"],) * 3 + (1,)
                bsdf.inputs["Emission Strength"].default_value = 1.0
        if typ == "DIFFUSE":
            sc.render.bake.use_pass_direct = False; sc.render.bake.use_pass_indirect = False; sc.render.bake.use_pass_color = True
        bpy.ops.object.bake(type=typ, use_clear=True)
        for mat in ob.data.materials:
            nt = mat.node_tree; nt.nodes.remove(nt.nodes["bake"])
            nt.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.0
    px = {k: np.array(i.pixels[:], dtype=np.float32).reshape(size, size, 4) for k, i in imgs.items()}
    mr = np.ones((size, size, 4), np.float32); mr[..., 1] = px["rough"][..., 0]; mr[..., 2] = px["metal"][..., 0]; mr[..., 0] = 1
    final = {}
    for k, data, cs in (("baseColor", px["color"], "sRGB"), ("metallicRoughness", mr, "Non-Color"), ("normal", px["normal"], "Non-Color")):
        im = bpy.data.images.new(f"{os.path.basename(path)[:-4]}_{k}", size, size)
        im.colorspace_settings.name = cs; im.pixels[:] = data.ravel(); im.file_format = "PNG"; im.pack()
        final[k] = im
    mat = bpy.data.materials.new(os.path.basename(path)[:-4]); mat.use_nodes = True
    nt = mat.node_tree; bsdf = nt.nodes["Principled BSDF"]
    tb = nt.nodes.new("ShaderNodeTexImage"); tb.image = final["baseColor"]; nt.links.new(tb.outputs["Color"], bsdf.inputs["Base Color"])
    tm = nt.nodes.new("ShaderNodeTexImage"); tm.image = final["metallicRoughness"]
    sep = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(tm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"]); nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = final["normal"]
    nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(tn.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    ob.data.materials.clear(); ob.data.materials.append(mat)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="AUTO")
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    dims = ob.dimensions
    print("EQUIP wrote", path, "tris", tris, "verts", len(ob.data.vertices),
          "size_m_godot_xyz", [round(dims.x, 3), round(dims.z, 3), round(dims.y, 3)])
    blend = path.replace(os.sep, "/").replace("runtime/equipment", "authoring")[:-4] + ".blend"
    os.makedirs(os.path.dirname(blend), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend)


# ---- ROM-EQ-004 parma -------------------------------------------------------------------------------------
reset()
leather = material("leather", (0.28, 0.16, 0.08), 0.62, 0.0, 9, 0.35, 0.25)
radial_wear(leather, 0.45, (0.35, 0.385, (0.30, 0.07, 0.04)))
wood = material("wood_back", (0.36, 0.24, 0.13), 0.7, 0.0, 14, 0.3, 0.2, grain=18, bands=True)
iron = material("iron", (0.30, 0.29, 0.28), 0.48, 1.0, 28, 0.45, 0.35)
RAD, T, BULGE, SEG, RINGS = 0.45, 0.014, 0.045, 48, 6
front = lambda r: -(T / 2 + BULGE * (1 - (r / RAD) ** 2))      # Blender -Y is the face (glTF +Z)
back = lambda r: T / 2 - BULGE * (1 - (r / RAD) ** 2)
HOLE = 0.055  # hand opening through the board behind the boss
def disc(fn, mat, flip):
    verts, faces = [], []
    for i in range(RINGS + 1):
        r = HOLE + (RAD - HOLE) * i / RINGS
        for s in range(SEG):
            a = 2 * math.pi * s / SEG
            verts.append((r * math.cos(a), fn(r), r * math.sin(a)))
    for i in range(RINGS):
        for s in range(SEG):
            q = (i * SEG + s, i * SEG + (s + 1) % SEG, (i + 1) * SEG + (s + 1) % SEG, (i + 1) * SEG + s)
            faces.append(q[::-1] if flip else q)
    return add_mesh("board", verts, faces, mat)
board_f = disc(front, leather, False)
board_b = disc(back, wood, True)
v, f = lathe([(RAD, 0), (RAD, 1)], SEG); edge = add_mesh("edge", [(x, front(RAD) + (back(RAD) - front(RAD)) * z, y) for x, y, z in v], f, leather)
v, f = lathe([(HOLE, 0), (HOLE, 1)], SEG); hole = add_mesh("hole", [(x, front(HOLE) + (back(HOLE) - front(HOLE)) * z, y) for x, y, z in v], [q[::-1] for q in f], wood)
# iron edge binding (a flattened ring around the rim)
bpy.ops.mesh.primitive_torus_add(major_radius=RAD, minor_radius=0.011, major_segments=SEG, minor_segments=6,
                                 location=(0, (front(RAD) + back(RAD)) / 2, 0), rotation=(math.pi / 2, 0, 0))
rim = bpy.context.object; rim.scale = (1, 1, 0.75); rim.data.materials.append(iron)
# boss: domed iron umbo over the hand opening, on a round flange
prof = [(0.11, 0.0), (0.105, -0.004), (0.085, -0.006)] + [(0.085 * math.cos(t), -0.006 - 0.06 * math.sin(t))
                                                           for t in [i * math.pi / 2 / 10 for i in range(1, 11)]]
v, f = lathe(prof, SEG, axis="Y")
boss = add_mesh("boss", [(x, front(0.11) + y * 1.0, z) for x, y, z in v], [q[::-1] for q in f], iron)
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.004, segments=8, ring_count=4, location=(0, front(0.11) - 0.066, 0)); bpy.context.object.data.materials.append(iron)
nub = bpy.context.object
# grip bar across the opening (Blender X), seated in the board plane
handle_y = (front(HOLE) + back(HOLE)) / 2
bpy.ops.mesh.primitive_cylinder_add(radius=0.0115, depth=2 * HOLE + 0.03, vertices=16, location=(0, handle_y, 0), rotation=(0, math.pi / 2, 0))
bar = bpy.context.object; bar.data.materials.append(wood)
parma = join([board_f, board_b, edge, hole, rim, boss, nub, bar], "ROM-EQ-004_parma")
for vv in parma.data.vertices: vv.co.y -= handle_y   # origin = grip_center
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode="OBJECT")
bake_and_export(parma, 1024, os.path.join(OUT, "ROM-EQ-004", "ROM-EQ-004_parma.glb"))

# ---- ROM-EQ-005 hasta velitaris ---------------------------------------------------------------------------
reset()
ash = material("ash", (0.46, 0.32, 0.18), 0.62, 0.0, 30, 0.22, 0.12, grain=60)
iron = material("iron", (0.27, 0.26, 0.25), 0.45, 1.0, 40, 0.4, 0.3)
thong = material("leather", (0.20, 0.11, 0.06), 0.7, 0.0, 50, 0.3, 0.3)
GRIP = 0.42   # balance point measured from the butt
shaft_prof = [(0.0, 0.0), (0.0078, 0.0), (0.0088, 0.05), (0.0095, 0.45), (0.0092, 0.90), (0.0, 0.90)]
v, f = lathe([(r, h - GRIP) for r, h in shaft_prof], 14)
shaft = add_mesh("shaft", v, f, ash)
head_prof = [(0.0, 0.88), (0.0112, 0.88), (0.0108, 0.935), (0.0052, 0.955), (0.0040, 1.06), (0.0035, 1.12),
             (0.0068, 1.135), (0.0062, 1.155), (0.0, 1.19)]
v, f = lathe([(r, h - GRIP) for r, h in head_prof], 12)
head = add_mesh("head", v, f, iron)
wrap_prof = [(0.0, -0.045), (0.0103, -0.045), (0.0106, -0.04), (0.0106, 0.04), (0.0103, 0.045), (0.0, 0.045)]
v, f = lathe(wrap_prof, 14)
wrap = add_mesh("wrap", v, f, thong)
jav = join([shaft, head, wrap], "ROM-EQ-005_hasta_velitaris")
jav.rotation_euler = (0, 0, 0)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=1e-5)
bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
bake_and_export(jav, 512, os.path.join(OUT, "ROM-EQ-005", "ROM-EQ-005_hasta_velitaris.glb"))
