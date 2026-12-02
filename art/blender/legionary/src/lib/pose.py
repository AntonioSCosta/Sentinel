"""Pose the A-pose arms into a natural stance.

A minimal deform skeleton is created only to drive the deformation.  Its
weights are baked into the mesh and the skeleton is deleted, so the
delivered file carries no rig at all.
"""

import math
import bpy
import numpy as np
from mathutils import Vector

from . import body as B


def _silhouette_stations(obj):
    """Left arm stations: shoulder, elbow, wrist from the outer silhouette."""
    v = B.world_verts(obj)
    pts = []
    for z in np.arange(1.39, 0.74, -0.008):
        m = (np.abs(v[:, 2] - z) < 0.005) & (v[:, 0] > 0.05)
        if not m.any():
            continue
        s = v[m]
        imax = int(np.argmax(s[:, 0]))
        pts.append((s[imax, 0], s[imax, 1], z))
    pts = np.array(pts)
    r = 0.046
    centres = np.stack([pts[:, 0] - r, pts[:, 1], pts[:, 2]], axis=1)
    shoulder = centres[centres[:, 2].argmax()]
    wrist = centres[centres[:, 2].argmin()]
    elbow = shoulder + (wrist - shoulder) * 0.52
    return Vector(shoulder), Vector(elbow), Vector(wrist)


def build_pose_rig(obj):
    shoulder, elbow, wrist = _silhouette_stations(obj)
    arm_data = bpy.data.armatures.new("pose_rig")
    arm = bpy.data.objects.new("pose_rig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for name, head, tail in (
        ("upperarm.L", shoulder, elbow),
        ("forearm.L", elbow, wrist),
        ("upperarm.R", (-shoulder.x, shoulder.y, shoulder.z),
         (-elbow.x, elbow.y, elbow.z)),
        ("forearm.R", (-elbow.x, elbow.y, elbow.z),
         (-wrist.x, wrist.y, wrist.z)),
    ):
        eb = arm_data.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def pose_arms(obj, degrees=17.0):
    """Rotate both upper arms inwards so the hands come near the thighs."""
    arm = build_pose_rig(obj)
    # automatic (heat) weights on the base mesh
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    mod = obj.modifiers.get("Armature")
    if mod is None:
        raise RuntimeError("automatic weights failed")
    # deform the base mesh, then subdivide (multires must stay after it)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)

    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='POSE')
    for name, sign in (("upperarm.L", -1.0), ("upperarm.R", 1.0)):
        pb = arm.pose.bones[name]
        pb.rotation_mode = 'XYZ'
        pb.rotation_euler = (0.0, math.radians(degrees) * sign, 0.0)
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode='OBJECT')

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.data.objects.remove(arm, do_unlink=True)
    obj.data.update()
    return True
