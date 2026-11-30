"""Review renders of the six environment prototypes and a scale line-up, from the saved .blend.

  blender -b lusitanian_environment.blend -P render_environment.py -- <out dir> [samples] [only]

Renders one three-quarter view per asset at LOD0, a LOD1 view of the cork oak for the transition check, and a line-up
of all six at real scale with a 1.70 m human height stick. Cameras and the studio light live in the .blend.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
OUT = ARGS[0]
SAMPLES = int(ARGS[1]) if len(ARGS) > 1 else 24
ONLY = ARGS[2] if len(ARGS) > 2 else None
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
# a foliage cluster is a stack of alpha cards; the default 8 transparent bounces turns the deeper layers black
scene.cycles.transparent_max_bounces = 48
scene.cycles.max_bounces = 12
scene.render.resolution_x = 900
scene.render.resolution_y = 700
scene.render.film_transparent = False
scene.render.image_settings.file_format = 'PNG'
cam = bpy.data.objects['cam_asset']
scene.camera = cam
cam.data.lens = 55

ASSETS = ['cork_oak', 'iberian_oak', 'heather', 'fern', 'granite_boulder', 'granite_outcrop']
LABELS = {'cork_oak': 'cork oak', 'iberian_oak': 'iberian oak', 'heather': 'heather', 'fern': 'bracken fern',
          'granite_boulder': 'granite boulder', 'granite_outcrop': 'granite outcrop'}


def bounds(objs):
    pts = []
    for ob in objs:
        pts += [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def look_at(obj, target):
    d = target - obj.location
    obj.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def frame(objs, azimuth=-0.65, elevation=0.30, fill=1.22):
    lo, hi = bounds(objs)
    centre = (lo + hi) / 2
    centre.z = lo.z + (hi.z - lo.z) * 0.48
    radius = max((hi - lo).length / 2, 0.5)
    fov = min(cam.data.angle, cam.data.angle_x)
    dist = radius / math.tan(fov / 2) * fill
    cam.location = centre + Vector((math.sin(azimuth) * math.cos(elevation),
                                    -math.cos(azimuth) * math.cos(elevation),
                                    math.sin(elevation))) * dist
    look_at(cam, centre)


def show(names):
    for ob in bpy.data.objects:
        if ob.name.startswith('env_'):
            ob.hide_render = ob.name not in names


def render(name):
    scene.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('RENDERED', scene.render.filepath, flush=True)


def asset_views():
    for aid in ASSETS:
        if ONLY and ONLY != aid:
            continue
        show([f'env_{aid}_LOD0'])
        ob = bpy.data.objects[f'env_{aid}_LOD0']
        frame([ob])
        render(aid)
        if aid in ('cork_oak', 'iberian_oak', 'granite_outcrop'):
            show([f'env_{aid}_LOD1'])
            frame([bpy.data.objects[f'env_{aid}_LOD1']])
            render(aid + '-lod1')


def lineup():
    """All six at real scale in one frame, with a 1.70 m stick: silhouette, proportion and material coherence."""
    xs = {'cork_oak': -13.0, 'iberian_oak': -5.0, 'granite_outcrop': 3.5, 'granite_boulder': 8.0,
          'heather': 11.5, 'fern': 14.0}
    hide = []
    for aid, x in xs.items():
        ob = bpy.data.objects[f'env_{aid}_LOD0']
        ob.location = (x, 0, 0)
        ob.hide_render = False
        hide.append(ob)
        bpy.data.objects[f'env_{aid}_LOD1'].hide_render = True
    # 1.70 m scale stick
    if 'scale_stick' not in bpy.data.objects:
        me = bpy.data.meshes.new('scale_stick')
        me.from_pydata([(-0.03, 0, 0), (0.03, 0, 0), (0.03, 0, 1.7), (-0.03, 0, 1.7)], [], [(0, 1, 2, 3)])
        stick = bpy.data.objects.new('scale_stick', me)
        mat = bpy.data.materials.new('M_stick')
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get('Principled BSDF')
        if bsdf:
            bsdf.inputs['Base Color'].default_value = (0.55, 0.10, 0.07, 1)
        stick.data.materials.append(mat)
        bpy.context.scene.collection.objects.link(stick)
    stick = bpy.data.objects['scale_stick']
    stick.location = (-1.0, -3.2, 0)
    stick.hide_render = False
    lo, hi = bounds(hide + [stick])
    centre = (lo + hi) / 2
    centre.z = (hi.z - lo.z) * 0.42
    cam.location = Vector((centre.x + 2.0, -58.0, 12.0))
    look_at(cam, centre)
    cam.data.lens = 42
    render('lineup')


asset_views()
if not ONLY or ONLY == 'lineup':
    lineup()
print('DONE')
