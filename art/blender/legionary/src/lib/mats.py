"""Materials: plain, plausible surfaces with procedural micro-relief."""

import bpy


def _new(name):
    # Reuse the datablock when it already exists.  Removing and recreating a
    # material silently unassigns it from every object that uses it, which is
    # how the lorica lost its iron slot when a later stage rebuilt the name.
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != 'OUTPUT_MATERIAL':
            nt.nodes.remove(n)
    out = nt.nodes.get("Material Output")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (-260, 0)
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    return m, bsdf, nt


def skin():
    m, b, nt = _new("Skin")
    b.inputs["Base Color"].default_value = (0.42, 0.29, 0.22, 1.0)
    b.inputs["Roughness"].default_value = 0.58
    if "Subsurface Weight" in b.inputs:
        b.inputs["Subsurface Weight"].default_value = 0.12
        b.inputs["Subsurface Radius"].default_value = (0.018, 0.008, 0.005)
    return m


def eye():
    m, b, nt = _new("EyeWhite")
    b.inputs["Base Color"].default_value = (0.84, 0.82, 0.78, 1.0)
    b.inputs["Roughness"].default_value = 0.22
    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-800, 100)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep.location = (-620, 100)
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    mathy = nt.nodes.new("ShaderNodeMath")
    mathy.operation = 'MULTIPLY_ADD'
    mathy.location = (-460, 100)
    mathy.inputs[1].default_value = -26.0
    mathy.inputs[2].default_value = 0.5
    nt.links.new(sep.outputs["Y"], mathy.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-300, 120)
    ramp.color_ramp.elements[0].position = 0.56
    ramp.color_ramp.elements[1].position = 0.66
    ramp.color_ramp.elements[0].color = (0.18, 0.12, 0.08, 1.0)
    ramp.color_ramp.elements[1].color = (0.84, 0.82, 0.78, 1.0)
    nt.links.new(mathy.outputs["Value"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    return m


def linen(name="Linen", color=(0.60, 0.555, 0.455)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.88
    if "Sheen Weight" in b.inputs:
        b.inputs["Sheen Weight"].default_value = 0.25
        b.inputs["Sheen Roughness"].default_value = 0.6
    return m


def wool(name="Wool", color=(0.46, 0.36, 0.26)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.95
    if "Sheen Weight" in b.inputs:
        b.inputs["Sheen Weight"].default_value = 0.4
    return m


def iron(name="Iron", color=(0.155, 0.150, 0.145)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = 0.85
    b.inputs["Roughness"].default_value = 0.58
    return m


def mail(name="MailIron"):
    """Dark, dull iron rings with a little rust in the crevices."""
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (0.088, 0.082, 0.076, 1.0)
    b.inputs["Metallic"].default_value = 0.90
    b.inputs["Roughness"].default_value = 0.68
    return m


def bronze(name="Bronze", patina=0.38):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (0.395, 0.285, 0.170, 1.0)
    b.inputs["Metallic"].default_value = 1.0
    b.inputs["Roughness"].default_value = 0.44
    return m


def leather(name="Leather", color=(0.26, 0.175, 0.115)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.72
    return m


def wood(name="Wood", color=(0.36, 0.24, 0.14)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.62
    return m


def paint(name="ShieldPaint", color=(0.46, 0.16, 0.12)):
    m, b, nt = _new(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = 0.62
    return m
