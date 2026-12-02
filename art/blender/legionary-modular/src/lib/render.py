"""Studio + game lighting and camera helpers for the modular POC."""

import math

import bpy
from mathutils import Vector


def clear_lights():
    for o in list(bpy.data.objects):
        if o.type in {'LIGHT', 'CAMERA'}:
            bpy.data.objects.remove(o)


def world_bg(color, strength=1.0):
    w = bpy.data.worlds.get("Poc") or bpy.data.worlds.new("Poc")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (*color, 1.0)
    bg.inputs[1].default_value = strength


def area(name, loc, rot, energy, size, color=(1, 1, 1)):
    l = bpy.data.lights.new(name, 'AREA')
    l.energy = energy
    l.size = size
    l.color = color
    o = bpy.data.objects.new(name, l)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    return o


def studio(neutral=True):
    """Neutral three-point studio, or a warm late-afternoon battle light."""
    clear_lights()
    if neutral:
        world_bg((0.30, 0.32, 0.35), 0.85)
        area("Key", (2.6, -3.4, 3.2), (math.radians(52), 0, math.radians(36)), 900, 4)
        area("Fill", (-3.2, -2.6, 1.8), (math.radians(74), 0, math.radians(-52)), 260, 5)
        area("Rim", (0.4, 3.4, 2.8), (math.radians(118), 0, math.radians(178)), 420, 3)
    else:
        world_bg((0.34, 0.38, 0.46), 0.7)
        area("Sun", (5.0, -4.0, 7.0), (math.radians(38), 0, math.radians(52)), 1500, 6,
             (1.0, 0.90, 0.74))
        area("Sky", (-4.0, -2.0, 4.0), (math.radians(62), 0, math.radians(-60)), 320, 8,
             (0.66, 0.78, 1.0))


def ground(z=0.0):
    if bpy.data.objects.get("Ground"):
        return
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, z))
    p = bpy.context.object
    p.name = "Ground"
    m = bpy.data.materials.get("GroundMat") or bpy.data.materials.new("GroundMat")
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (0.30, 0.29, 0.27, 1)
    bs.inputs["Roughness"].default_value = 0.95
    p.data.materials.append(m)


def camera(loc, target, lens=55):
    cd = bpy.data.cameras.new("Cam")
    cd.lens = lens
    cam = bpy.data.objects.new("Cam", cd)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = Vector(loc)
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = cam
    return cam


def setup(res=(1280, 1600), samples=48):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Base Contrast'
    sc.view_settings.exposure = -0.20
    return sc


def shoot(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)
