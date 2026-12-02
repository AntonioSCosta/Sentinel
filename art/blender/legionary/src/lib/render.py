"""Lighting, cameras and render settings."""

import math
import os
import bpy
from mathutils import Vector


def world(color=(0.16, 0.16, 0.17), strength=1.0):
    w = bpy.context.scene.world or bpy.data.worlds.new("World")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (*color, 1.0)
    bg.inputs[1].default_value = strength
    return w


def area(name, loc, rot, size, energy, color=(1.0, 1.0, 1.0)):
    d = bpy.data.lights.new(name, 'AREA')
    d.shape = 'SQUARE'
    d.size = size
    d.energy = energy
    d.color = color
    o = bpy.data.objects.new(name, d)
    o.location = loc
    o.rotation_euler = rot
    o.visible_camera = False
    bpy.context.collection.objects.link(o)
    return o


def studio():
    """Neutral three-point light; removes any previous studio objects."""
    # Remove every light and studio prop from earlier stages, so the rig is
    # exactly one key/fill/rim no matter how many checkpoints were loaded.
    for ob in list(bpy.data.objects):
        if ob.type == 'LIGHT' or ob.name.startswith("studio_"):
            bpy.data.objects.remove(ob, do_unlink=True)
    # Reset world to neutral
    w = bpy.context.scene.world or bpy.data.worlds.new("World")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg is None:
        bg = w.node_tree.nodes.new('ShaderNodeBackground')
    bg.inputs[0].default_value = (0.30, 0.30, 0.31, 1.0)
    bg.inputs[1].default_value = 1.0
    key = area('key', (2.6, -3.2, 3.4), (math.radians(50), 0.0, math.radians(38)),
               3.2, 300.0, (1.0, 0.985, 0.96))
    fill = area('fill', (-3.2, -2.2, 1.7), (math.radians(74), 0.0, math.radians(-54)),
                4.0, 130.0, (0.97, 0.98, 1.0))
    rim = area('rim', (-0.9, 3.4, 2.9), (math.radians(108), 0.0, math.radians(165)),
               2.4, 260.0, (1.0, 1.0, 1.0))
    return key, fill, rim


def floor_and_wall(color=(0.30, 0.30, 0.31)):
    """Floor plus a full cyclorama, so every camera has the same backdrop."""
    for ob in list(bpy.data.objects):
        if ob.name.startswith("studio_"):
            bpy.data.objects.remove(ob, do_unlink=True)
    mat = bpy.data.materials.get("StudioFloor")
    if mat is None:
        mat = bpy.data.materials.new("StudioFloor")
    mat.use_nodes = True
    b = mat.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.85
    bpy.ops.mesh.primitive_plane_add(size=60.0, location=(0.0, 0.0, 0.0))
    fl = bpy.context.object
    fl.name = "studio_floor"
    fl.data.materials.append(mat)
    # Open-ended cylinder around the set: no camera can see past it, so the
    # profile and back views get the same neutral grey as the front.
    bpy.ops.mesh.primitive_cylinder_add(
        radius=16.0, depth=20.0, vertices=64, end_fill_type='NOTHING',
        location=(0.0, 0.0, 7.0))
    wl = bpy.context.object
    wl.name = "studio_cyc"
    wl.data.materials.append(mat)
    return fl, wl


def camera(name, lens):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    ob = bpy.data.objects.new(name, cd)
    bpy.context.collection.objects.link(ob)
    return ob


def aim(cam, loc, target):
    cam.location = Vector(loc)
    d = Vector(target) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def configure(res_x=760, res_y=1040, samples=64, exposure=0.0):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = 'OPENIMAGEDENOISE'
    sc.cycles.max_bounces = 6
    sc.cycles.diffuse_bounces = 3
    sc.cycles.glossy_bounces = 3
    sc.cycles.transmission_bounces = 4
    sc.render.resolution_x = res_x
    sc.render.resolution_y = res_y
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Base Contrast'
    sc.view_settings.exposure = exposure
    return sc


def shot(cam, path):
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.filepath = path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    return path
