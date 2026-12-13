"""Rebuild the Tribola environment meshes in Blender 4.3.
blender -b -t 2 -P tools/build_serra.py -- <vegetacao.glb> <output.glb>
Source: assets/environment/models/vegetacao.glb at bc5a1475f7, CC0.
"""
import hashlib
import math
from pathlib import Path
import random
import sys

import bpy
import bmesh
from mathutils import Euler, Vector, noise
from mathutils.bvhtree import BVHTree


source, output = map(Path, sys.argv[sys.argv.index("--") + 1:])
assert hashlib.sha256(source.read_bytes()).hexdigest() == "8615050e80bb530ecbbe3d8aaa5bf428f58661610b801a6f9415ad7e545bca65"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
rng = random.Random(147)
stone = bpy.data.materials.new("Weathered granite")
stone.diffuse_color = (.31, .29, .27, 1)
export = []


def fit(mesh, dimensions):
    low = Vector(min(v.co[i] for v in mesh.vertices) for i in range(3))
    high = Vector(max(v.co[i] for v in mesh.vertices) for i in range(3))
    centre = (high + low) * .5
    centre.z = low.z
    for v in mesh.vertices:
        v.co = Vector((v.co[i] - centre[i]) * dimensions[i] / (high[i] - low[i]) for i in range(3))
    mesh.update()


def add(name, mesh, lod, dimensions):
    fit(mesh, dimensions)
    obj = bpy.data.objects.new(f"env_{name}_LOD{lod}", mesh)
    bpy.context.collection.objects.link(obj)
    export.append(obj)
    return obj


def granite(name, pieces, dimensions, budgets):
    # Intersect skewed, rounded joint blocks. Each chip plane takes a different bite.
    joined = bmesh.new()
    for pos, size, angles, rounding in pieces:
        block = bmesh.new()
        bmesh.ops.create_icosphere(block, subdivisions=4, radius=1)
        rot = Euler(tuple(math.radians(v) for v in angles)).to_matrix()
        phase = Vector(rng.random() * 50 for _ in range(3))
        power = 6.8 - 13 * rounding
        planes = [(Vector(rng.uniform(-1, 1) for _ in range(3)).normalized(), rng.uniform(.465, .63))
                  for _ in range(8)]
        for v in block.verts:
            d = v.co.normalized()
            radius = .5 / sum(abs(x)**power for x in d)**(1 / power)
            for axis, offset in planes:
                t = offset / max(.05, d.dot(axis))
                blend = max(0, .07 - abs(radius - t))
                radius = min(radius, t) - blend*blend / .28
            p = d * radius
            p += d * (.073 * noise.noise(p * 2.45 + phase) + .029 * noise.noise(p * 7.7 + phase))
            p.x += .12*p.y + .09*p.z
            v.co = rot @ Vector(p[i] * size[i] for i in range(3)) + Vector(pos)
        tmp = bpy.data.meshes.new("block")
        block.to_mesh(tmp)
        block.free()
        joined.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    bmesh.ops.triangulate(joined, faces=joined.faces[:])
    bmesh.ops.recalc_face_normals(joined, faces=joined.faces[:])
    original = bpy.data.meshes.new(name)
    joined.to_mesh(original)
    joined.free()
    original.materials.append(stone)
    for lod, budget in enumerate(budgets):
        obj = add(name, original.copy(), lod, dimensions)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("Silhouette", 'DECIMATE')
        mod.ratio = min(1., budget / len(obj.data.polygons))
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mesh = obj.data
        fit(mesh, dimensions)
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.set_sharp_from_angle(angle=math.radians(49 if lod == 0 else 62))
        # Bake local occlusion between stones. Used at all distances, even with SSAO off.
        tree = BVHTree.FromPolygons([v.co for v in mesh.vertices], [p.vertices[:] for p in mesh.polygons])
        c = mesh.color_attributes.new(name="AO", type='BYTE_COLOR', domain='POINT')
        for v in mesh.vertices:
            normal = v.normal
            hits = 0
            for j in range(20):
                ray = Vector(rng.uniform(-1, 1) for _ in range(3)).normalized()
                if ray.dot(normal) < 0:
                    ray = -ray
                if tree.ray_cast(v.co + normal*.006, ray, dimensions[2]*.55)[0] is not None:
                    hits += 1
            shade = (1 - .8 * hits / 20) * min(1., .50 + 1.65*v.co.z/dimensions[2])
            c.data[v.index].color = (shade, shade, shade, 1.)
        assert len(mesh.polygons) <= budget + 8
        print(obj.name, len(mesh.polygons), "triangles")


granite("granite_outcrop", [
    ((-.48, .12, .48), (3.15, 2.85, 1.55), (3, -9, -6), .16),
    ((-.49, .15, 1.60), (2.59, 2.32, 1.21), (3, -11, -9), .19),
    ((-.62, .32, 2.22), (2.13, 1.87, .62), (0, -8, -8), .15),
    ((1.38, .13, 1.03), (1.13, 2.15, 2.04), (-5, -12, -9), .14),
    ((.73, -1.03, .44), (1.52, .69, 1.19), (9, -21, 14), .12),
    ((-1.6, -.97, .44), (1.23, .95, .83), (-3, 10, -26), .24),
], (4.40, 2.96, 2.56), (1810, 372))
granite("granite_boulder", [
    ((0, 0, .66), (1.49, 1.72, 1.61), (-5, 15, -12), .24),
    ((.58, -.37, .31), (.68, .87, .72), (-5, -8, 24), .18),
], (1.45, 1.78, 1.69), (578, 126))
granite("scree", [
    ((0, 0, .2), (1.26, 1.02, .83), (3, 13, 2), .21),
    ((-.63, .22, .18), (.43, .6, .48), (-9, 0, 21), .19),
], (1.45, 1.58, 1.20), (76, 36))

def grove(name, level, dims, old):
    """Forked oaks. Both meshes follow the same skeleton, down to the terminal sprays."""
    r = random.Random(147 + old)
    leaves = random.Random(72 + old)
    verts, faces, coords, mats = [], [], [], []

    def face(points, uvs, material):
        faces.append(points)
        coords.extend(uvs)
        mats.append(material)

    def branch(points, radii, count):
        # Parallel transport prevents twists where a branch curves past vertical.
        axis = Vector((1, .2, 0))
        length = 0
        for i, (centre, radius) in enumerate(zip(points, radii)):
            tangent = (points[min(len(points)-1, i+1)] - points[max(0, i-1)]).normalized()
            axis = (axis - tangent * axis.dot(tangent)).normalized()
            other = tangent.cross(axis)
            start = len(verts)
            for j in range(count):
                a = math.tau*j/count
                verts.append(centre + (axis * math.cos(a) + other * math.sin(a))*radius)
            if i:
                v = length
                length += (points[i] - points[i-1]).length * .85
                for j in range(count):
                    k = (j+1) % count
                    lo, hi = j/count * 2.0, (j+1)/count * 2.0
                    face([start-count+j, start-count+k, start+k, start+j],
                         [(lo, v), (hi, v), (hi, length), (lo, length)], 0)

    def spray(c, size, normal):
        right = normal.cross(Vector((.17, 0, 1))).normalized()
        up = right.cross(normal)
        k = len(verts)
        for u, v in [(-1,-1), (1,-1), (1,1), (-1,1)]:
            vtx = (right*u + up*v*.77 + normal*(u*v*.14)) * size
            verts.append(c + vtx)
        face([k,k+1,k+2,k+3], [(0,0),(1,0),(1,1),(0,1)], 1)

    base = Vector((0,0,-.17))
    fork = Vector((-.46 if old else .37, .25, 2.41 if old else 2.08))
    branch([base, Vector((.1,0,.49)), Vector((-.18,.14,1.52)), fork],
           [.67,.43,.37,.31], 6 if level else 10)
    if not level:
        for i in range(6):
            a = math.tau*i/6
            root = Vector((math.cos(a),math.sin(a),0))
            branch([root*1.1 + base,root*.5+Vector((0,0,.14)),Vector((0,0,.85))],[.035,.16,.22],4)
    for i in range(9):
        a = i * 2.4
        reach = (2.68 if i < 6 else 1.07) * r.uniform(.81, 1.18)
        origin = fork if i>1 else fork*.68
        ray = Vector((reach*math.cos(a),reach*math.sin(a),0))
        elbow = origin + ray*.49 + Vector((.12,-.14,r.uniform(.68,1.65)))
        c = ray + Vector((-.24,.14, r.uniform(4.5,5.83) if i < 6 else r.uniform(6.11,7.19)))
        branch([origin,elbow,elbow.lerp(c,.61)+Vector((.21,.17,-.35)),c],
               [.18 if i < 6 else .23, .144, .079, .026], 3 if level else 6)
        if not level:
            for j in [-1, 1]:
                tip = c + Vector((j*.93, .6*math.cos(i),-.41))
                branch([elbow.lerp(c,.51),tip],[.061,.017],4)
        for j in range(9 if level else 27):
            d = Vector(leaves.uniform(-1,1) for _ in range(3)).normalized()
            off = Vector((d.x*1.53, d.y*1.36, d.z*1.08)) * leaves.uniform(.27,1.03)
            spray(c + off, leaves.uniform(.72,1.26) * (1.29 if level else 1), d)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(bpy.data.materials['casca'])
    mesh.materials.append(bpy.data.materials['folhagem_carvalho'])
    uv = mesh.uv_layers.new()
    for loop, co in zip(uv.data, coords):
        loop.uv = co
    for face, kind in zip(mesh.polygons, mats):
        face.material_index = kind
        face.use_smooth = kind == 0
    add(name, mesh, level, dims)


for level in range(2):
    grove("cork_oak", level, (8.85, 8.53, 10.23), True)
    grove("iberian_oak", level, (7.57, 6.32, 5.94), False)

def rosette(name, material, dims, level):
    """Plant local coordinates, curved from a shared root with staggered leaf tips."""
    r = random.Random(304 + len(name))
    verts, faces, coords = [], [], []
    counts = {"heather": (15, 5), "fern": (7, 4), "rush": (6, 3), "straw": (5, 3)}
    for j in range(counts[name][level]):
        angle = j * 2.4 + r.uniform(-.35, .35)
        outward = Vector((math.cos(angle), math.sin(angle), 0))
        side = Vector((-math.sin(angle), math.cos(angle), 0))
        drift = r.uniform(-.14, .14)
        length = r.uniform(.71, 1.14)
        spread = r.uniform(.25, .68)
        divisions = 1 if level else (3 if name == "fern" else 2)
        start = len(verts)
        for k in range(divisions + 1):
            t = k / divisions
            if name == "heather":
                radius = spread * (.72 if j % 3 else .22)
                height = length * t * (1.09 - radius*.43)
                half = (.24 + .12 * t) * (1.23 if level else 1.)
                bend = .11 + radius*t
                v = t
            elif name == "fern":
                # Fronds rise outwards, then arch back towards the bank.
                height = length * t * (1.72 - t*(.64 + spread*.59))
                half = (.13 + t*.18) * (1.18 if level else 1.)
                bend = .02 + spread*t*(.46 + .77*t)
                v = t
            else:
                # The grass atlases have clear space above and below the blade silhouettes.
                height = t * length * (1. if name == "rush" else .85)
                half = (.45 + .22*t) * length
                bend = spread*(.38 + .47*t*t)
                v = .235 + t*.565
            mid = outward*bend + side*drift*t + Vector((0,0,height))
            verts.extend([mid - side*half, mid + side*half])
            if k:
                i = start + 2*k
                faces.append([i-2, i-1, i+1, i])
                coords.extend([(0, last_v), (1, last_v), (1, v), (0, v)])
            last_v = v
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(bpy.data.materials[material])
    uv = mesh.uv_layers.new()
    for loop, co in zip(uv.data, coords):
        loop.uv = co
    add(name, mesh, level, dims)


for level in range(2):
    rosette("heather", "folhagem_urze", (1.29, 1.31, .89), level)
    rosette("fern", "folhagem_feto", (1.34, 1.24, .81), level)
    rosette("rush", "folhagem_erva_agua", (1., .83, .91), level)
    rosette("straw", "folhagem_erva_alta", (1.15, .95, .64), level)
    shrub = bpy.data.objects[f"mapa_mato_carqueja_a_LOD{level}"].data.copy()
    add("scrub", shrub, level, (1.37, 1.29, 1.24))


bpy.ops.object.select_all(action='DESELECT')
for obj in export:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True,
                          export_animations=False, export_vertex_color='ACTIVE', export_yup=True)
