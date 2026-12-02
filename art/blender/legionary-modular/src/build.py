"""M0.1 — three modular Republican soldiers on the Quaternius Universal rig.

Anatomy is never generated here: bodies, heads, eyes, brows and hair come from
the CC0 Universal Base Characters / hair packs. This script only *adapts* them
and adds period gear (tunic, hamata, Montefortino, cingulum, caligae, scutum,
gladius) as separate, skinned parts of one shared rig.

Run with:
    blender -b --factory-startup --python src/build.py
Optional env: MOD_OUT (default ./build).
"""

import math
import os
import sys

import bpy
from mathutils import Vector, kdtree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("MOD_OUT", os.path.join(ROOT, "build"))
ASSETS = os.path.join(ROOT, "assets")
TEX = os.path.join(ROOT, "textures")
sys.path.insert(0, os.path.join(ROOT, "src"))

from lib import gear as G  # noqa: E402

os.makedirs(OUT, exist_ok=True)


# --------------------------------------------------------------------------
# scene helpers
# --------------------------------------------------------------------------
def wipe():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = 'METRIC'


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def clean_import(objs):
    """Drop the glTF placeholder icosphere and return (armature, meshes)."""
    arm, meshes = None, []
    for o in objs:
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
        elif o.type == 'ARMATURE':
            arm = o
        elif o.type == 'MESH':
            meshes.append(o)
    return arm, meshes


# --------------------------------------------------------------------------
# materials
# --------------------------------------------------------------------------
def mat(name, color, rough=0.8, metallic=0.0, noise=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if noise:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = noise
        tex.inputs["Detail"].default_value = 3.0
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.22
        nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*color, 1.0)
    return m


def mail_mat():
    m = bpy.data.materials.get("Mail") or bpy.data.materials.new("Mail")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    col = os.path.join(TEX, "chainmail_colour.png")
    nrm = os.path.join(TEX, "chainmail_normal.png")
    if os.path.exists(col) and os.path.exists(nrm):
        ci = bpy.data.images.load(col, check_existing=True)
        ni = bpy.data.images.load(nrm, check_existing=True)
        ni.colorspace_settings.name = 'Non-Color'
        uvn = nt.nodes.new("ShaderNodeUVMap")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (26.0, 16.0, 1.0)
        tc = nt.nodes.new("ShaderNodeTexImage")
        tc.image = ci
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = ni
        tn.image.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 1.2
        nt.links.new(uvn.outputs["UV"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], tc.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], tn.inputs["Vector"])
        lift = nt.nodes.new("ShaderNodeMixRGB")
        lift.blend_type = 'ADD'
        lift.inputs["Fac"].default_value = 1.0
        lift.inputs["Color2"].default_value = (0.17, 0.18, 0.19, 1.0)
        nt.links.new(tc.outputs["Color"], lift.inputs["Color1"])
        nt.links.new(lift.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        bsdf.inputs["Metallic"].default_value = 0.85
        bsdf.inputs["Roughness"].default_value = 0.42
    else:
        bsdf.inputs["Base Color"].default_value = (0.26, 0.26, 0.27, 1)
        bsdf.inputs["Metallic"].default_value = 0.7
        bsdf.inputs["Roughness"].default_value = 0.5
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (0.3, 0.3, 0.31, 1)
    return m


SKIN = mat("Skin_Flat", (0.62, 0.44, 0.34), rough=0.62)


# --------------------------------------------------------------------------
# rig helpers
# --------------------------------------------------------------------------
def bone_maps(arm):
    return {b.name: (arm.matrix_world @ b.head_local) for b in arm.data.bones}


def strip_foreign_animations():
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)


def bind(ob, arm, body=None):
    """Attach `ob` to `arm`, copying weights from nearest body vertex."""
    me = ob.data
    groups = {}
    if body is not None:
        bverts = body.data.vertices
        kd = kdtree.KDTree(len(bverts))
        for i, v in enumerate(bverts):
            kd.insert(v.co, i)
        kd.balance()
        bmap = {g.index: g.name for g in body.vertex_groups}
        vg = {}
        for v in me.vertices:
            _, idx, _ = kd.find(v.co)
            for g in bverts[idx].groups:
                name = bmap.get(g.group)
                if not name or g.weight <= 0.0:
                    continue
                if name not in vg:
                    vg[name] = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
                vg[name].add([v.index], g.weight, 'REPLACE')
    ob.parent = arm
    ob.matrix_parent_inverse = arm.matrix_world.inverted()
    # imported parts arrive with a modifier aimed at their own (now deleted)
    # armature, so rebind every armature modifier to the shared rig
    for m in [m for m in ob.modifiers if m.type == 'ARMATURE']:
        ob.modifiers.remove(m)
    m = ob.modifiers.new("Armature", 'ARMATURE')
    m.object = arm
    return ob


def rigid(ob, arm, bone_name):
    vg = ob.vertex_groups.new(name=bone_name)
    vg.add(range(len(ob.data.vertices)), 1.0, 'REPLACE')
    ob.parent = arm
    ob.matrix_parent_inverse = arm.matrix_world.inverted()
    m = ob.modifiers.new("Armature", 'ARMATURE')
    m.object = arm
    return ob


def mesh_obj(name, verts, faces, material, smooth=True, uvs=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.materials.append(material)
    if uvs:
        lay = me.uv_layers.new(name="UVMap")
        for loop in me.loops:
            lay.data[loop.index].uv = uvs[loop.vertex_index]
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def solidify(ob, thickness):
    m = ob.modifiers.new("Solidify", 'SOLIDIFY')
    m.thickness = thickness
    m.offset = 0.0
    m.use_rim = True


# --------------------------------------------------------------------------
# body-fitted garment shells
# --------------------------------------------------------------------------
def ring_torso(body, z, n, clearance, fallback, span=1.0, y_shift=0.0):
    """Single horizontal ring hugging the body at height z."""
    # locate the body's centre line at this height
    ys = []
    for d in (1.0, -1.0):
        hit, loc, _, _ = body.ray_cast(Vector((0.0, d * 1.2, z)), Vector((0.0, -d, 0.0)))
        if hit:
            ys.append(loc.y)
    cy = (sum(ys) / len(ys)) if len(ys) == 2 else 0.02
    cy += y_shift
    pts, rs = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        d = Vector((math.cos(a), math.sin(a), 0.0))
        origin = Vector((0.0, cy, z)) + d * 1.2
        hit, loc, _, _ = body.ray_cast(origin, -d)
        r = (loc - Vector((0.0, cy, z))).length + clearance if hit else fallback
        rs.append(max(r, 0.0))
    med = sorted(rs)[len(rs) // 2]
    for i, r in enumerate(rs):
        a = 2 * math.pi * i / n
        d = Vector((math.cos(a), math.sin(a), 0.0))
        r = min(r, med * 1.30)
        pts.append(Vector((d.x * r * span, cy + d.y * r * span, z)))
    return pts


def loft_rings(rings, close=True):
    """Loft rings of points; also returns cylindrical UVs (u around, v along)."""
    verts, faces, uvs = [], [], []
    n = len(rings[0])
    for r, ring in enumerate(rings):
        v = r / max(len(rings) - 1, 1)
        for i, p in enumerate(ring):
            verts.append(p)
            uvs.append((i / n, v))
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n if close else min(i + 1, n - 1)
            a = r * n + i
            b = r * n + j
            faces.append((a, b, b + n, a + n))
    return verts, faces, uvs


def ellipse_ring(cx, cy, z, rx, ry, n, cx_off=0.0):
    return [Vector((cx + cx_off * math.sin(2 * math.pi * i / n) * 0,
                    cy + ry * math.sin(2 * math.pi * i / n), z))
            for i in range(n)]


def torso_shell(body, name, z_top, z_hem, clearance, hem_r, n=40, sub=1.0):
    """Torso tube from z_top down to the hip, then a flared skirt to z_hem."""
    rings = []
    z0 = z_top
    z1 = 0.94
    steps = 12
    for i in range(steps + 1):
        z = z0 + (z1 - z0) * i / steps
        r_fb = 0.20
        rings.append(ring_torso(body, z, n, clearance, r_fb))
    # skirt: interpolate from the last fitted ring to a flared ellipse
    last = rings[-1]
    cy = sum(p.y for p in last) / len(last)
    rx0, ry0 = 0.185, 0.135          # hip silhouette, kept symmetrical
    for i in range(1, 19):
        t = i / 18.0
        z = z1 + (z_hem - z1) * t
        s = math.sin(t * math.pi * 0.5)
        rx = rx0 + (hem_r - rx0) * s
        ry = ry0 + (hem_r * 0.72 - ry0) * s
        rings.append([Vector((rx * math.cos(2 * math.pi * k / n),
                              cy + ry * math.sin(2 * math.pi * k / n), z))
                      for k in range(n)])
    v, f, uv = loft_rings(rings)
    ob = mesh_obj(name, v, f, body.data.materials[0], uvs=uv)
    return ob


def sleeve(body, name, arm_side, x_from, x_to, clearance, material, n=20):
    """Tube around an arm lying along X in the rest pose."""
    sgn = 1.0 if arm_side == 'l' else -1.0
    rings = []
    steps = 5
    for i in range(steps + 1):
        x = x_from + (x_to - x_from) * i / steps
        cy = 0.065
        cz = 1.456
        pts, rs = [], []
        for k in range(n):
            a = 2 * math.pi * k / n
            d = Vector((0.0, math.cos(a), math.sin(a)))
            origin = Vector((x, cy, cz)) + d * 0.5
            hit, loc, _, _ = body.ray_cast(origin, -d)
            r = (loc - Vector((x, cy, cz))).length + clearance if hit else 0.05
            rs.append(max(r, 0.02))
        med = sorted(rs)[len(rs) // 2]
        for k, r in enumerate(rs):
            a = 2 * math.pi * k / n
            d = Vector((0.0, math.cos(a), math.sin(a)))
            r = min(r, med * 1.15, 0.055)
            pts.append(Vector((x, cy + d.y * r, cz + d.z * r)))
        rings.append(pts)
    v, f, uv = loft_rings(rings)
    ob = mesh_obj(name, v, f, material, uvs=uv)
    return ob


# --------------------------------------------------------------------------
# assembly of one soldier
# --------------------------------------------------------------------------
def build_soldier(tag, base_glb, cfg):
    objs = import_glb(os.path.join(ASSETS, "characters", base_glb))
    arm, meshes = clean_import(objs)
    arm.name = "Rig"
    body = next(o for o in meshes if o.name.lower().startswith("super") or "mannequin" in o.name.lower())
    body.name = "Body"
    for o in meshes:
        o.name = f"{o.name}_{tag}" if o is not body else "Body"
    # uniform stylised skin; the atlas zones (purple joints, black shorts) go away
    body.data.materials.clear()
    body.data.materials.append(cfg["skin"])
    # body proportions tweak (still the same base mesh + rig)
    if cfg.get("scale"):
        body.scale = cfg["scale"]
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.select_all(action='DESELECT')
        body.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    parts = {"body": body}

    # ---- tunic --------------------------------------------------------
    tunic = torso_shell(body, "Tunic", 1.505, cfg["tunic_hem"], 0.010, 0.295)
    tunic.data.materials.clear()
    tunic.data.materials.append(cfg["tunic_mat"])
    solidify(tunic, 0.008)
    bind(tunic, arm, body)
    parts["tunic"] = tunic
    for side in ("l", "r"):
        s = sleeve(body, f"Sleeve_{side}", side, 0.235 if side == "l" else -0.235,
                   0.365 if side == "l" else -0.365, 0.014, cfg["tunic_mat"])
        solidify(s, 0.008)
        bind(s, arm, body)
        parts[f"sleeve_{side}"] = s

    # ---- lorica hamata -------------------------------------------------
    if cfg.get("mail", True):
        m = torso_shell(body, "Hamata", 1.512, cfg["mail_hem"], 0.020, 0.255)
        m.data.materials.clear()
        m.data.materials.append(mail_mat())
        solidify(m, 0.006)
        bind(m, arm, body)
        parts["hamata"] = m
        for side in ("l", "r"):
            s = sleeve(body, f"MailSleeve_{side}", side,
                       0.225 if side == "l" else -0.225,
                       0.405 if side == "l" else -0.405, 0.024, mail_mat(), n=22)
            solidify(s, 0.006)
            bind(s, arm, body)
            parts[f"mail_sleeve_{side}"] = s
        # NOTE: shoulder doubling is modelled (lib/gear.shoulder_plate) but not
        # enabled in this POC: at this resolution it reads as a cape.

    # ---- belt ----------------------------------------------------------
    for o in G.belt("Cingulum", body, cfg["belt_mat"]):
        bind(o, arm, body)
    parts["belt"] = bpy.data.objects.get("Cingulum")

    # ---- head gear -----------------------------------------------------
    head_b = arm.matrix_world @ arm.data.bones["Head"].head_local
    G.montefortino("Helmet", arm, body, cfg["bronze"], cfg.get("crest", False))
    parts["helmet"] = bpy.data.objects.get("Helmet")

    # hair / beard
    for hname, hfile, hz in cfg.get("hair", []):
        hobjs = import_glb(os.path.join(ASSETS, "hair", hfile))
        harm, hmeshes = clean_import(hobjs)
        for hm in hmeshes:
            if not hm.name.startswith("Hair"):
                bpy.data.objects.remove(hm)
                continue
            world = hm.matrix_world.copy()
            hm.parent = None
            hm.matrix_world = world
            bind(hm, arm, body)
            # hair and beards must be rigid to the skull, never to nearby cloth
            for g in list(hm.vertex_groups):
                hm.vertex_groups.remove(g)
            vg = hm.vertex_groups.new(name="Head")
            vg.add(range(len(hm.data.vertices)), 1.0, 'REPLACE')
            # tuck hair/beard inside the helmet shell and against the skin
            c = arm.matrix_world @ arm.data.bones["Head"].head_local
            inv = hm.matrix_world.inverted()
            crown = c.z + 0.115          # only tuck the part under the helmet
            for v in hm.data.vertices:
                w = hm.matrix_world @ v.co
                if hname == "Hair" and w.z > crown:
                    w.x = c.x + (w.x - c.x) * 0.80
                    w.y = c.y + (w.y - c.y) * 0.80
                    w.z = crown + (w.z - crown) * 0.62
                elif hname == "Beard" and w.z < c.z + 0.055:
                    w = c + (w - c) * 0.985
                v.co = inv @ w
            hm.data.update()
            hm.name = f"{hname}_{tag}"
            parts[hname] = hm
        if harm:
            bpy.data.objects.remove(harm)

    # ---- caligae -------------------------------------------------------
    for o in G.caligae("Caligae", arm, cfg["leather"]):
        bind(o, arm, body)
    parts["caligae"] = bpy.data.objects.get("Caligae_l")

    # ---- scutum + gladius ---------------------------------------------
    for o in G.scutum("Scutum", cfg["shield_paint"], cfg["bronze"], cfg.get("shield_size", 1.0)):
        rigid(o, arm, "hand_l")
    parts["scutum"] = bpy.data.objects.get("Scutum_ScutumPaint")

    for o in G.gladius("Gladius", cfg["bronze"], cfg["leather"]):
        rigid(o, arm, "hand_r")
    parts["gladius"] = bpy.data.objects.get("Gladius_Blade")

    return arm, parts


# --------------------------------------------------------------------------
# animation clips
# --------------------------------------------------------------------------
WANT = [("idle", r"^Idle_Loop"), ("walk", r"^Walk_Loop"), ("run", r"(Jog|Sprint|Run)_Loop"),
        ("attack", r"^Sword_Attack"), ("guard", r"^Sword_Idle")]


def load_clips(armature):
    """Import the CC0 UAL once and keep only the clips we need."""
    import re
    for f in ("UAL1.glb", "UAL2.glb"):
        objs = import_glb(os.path.join(ASSETS, "animations", f))
        for o in objs:
            if o.type != 'ARMATURE' or "UAL" not in o.name:
                pass
        # drop the imported scene objects, keep actions
        for o in objs:
            if o.name in bpy.data.objects:
                bpy.data.objects.remove(o)
    clips = {}
    for key, pat in WANT:
        rx = re.compile(pat)
        cands = [a for a in bpy.data.actions if rx.search(a.name) and not a.name.endswith(tuple("0123456789"))]
        cands = cands or [a for a in bpy.data.actions if rx.search(a.name)]
        if cands:
            clips[key] = sorted(cands, key=lambda a: a.name)[0]
    for a in bpy.data.actions:
        if a not in clips.values():
            bpy.data.actions.remove(a)
    for a in clips.values():
        a.use_fake_user = True
    for k, v in clips.items():
        print("CLIP", k, v.name, round(v.frame_range[1] - v.frame_range[0], 1), "frames")
    return clips


def attach_clips(arm, clips):
    ad = arm.animation_data or arm.animation_data_create()
    for tr in list(ad.nla_tracks):
        ad.nla_tracks.remove(tr)
    for key, act in clips.items():
        tr = ad.nla_tracks.new()
        tr.name = key
        st = tr.strips.new(key, int(act.frame_range[0]), act)
        st.name = key
        tr.mute = True
    return ad


def bake_hand_fix(ob, arm, bone):
    """Keep hand-held gear upright in the idle pose.

    Only the rotation of the hand is compensated (around the hand itself), so
    the item still follows the hand's position through the animation.
    """
    bpy.context.view_layer.update()
    pb = arm.pose.bones[bone]
    rest = arm.data.bones[bone].matrix_local
    rot = ((pb.matrix @ rest.inverted()).to_quaternion()).to_matrix()
    inv = rot.inverted()
    pivot = rest.translation.copy()
    for v in ob.data.vertices:
        v.co = pivot + inv @ (v.co - pivot)
    ob.data.update()


def pose(arm, action, frame):
    ad = arm.animation_data or arm.animation_data_create()
    for tr in ad.nla_tracks:
        tr.mute = True
    ad.action = action
    bpy.context.scene.frame_set(int(frame))


# --------------------------------------------------------------------------
# the three soldiers
# --------------------------------------------------------------------------
def configs():
    bronze = mat("Bronze", (0.56, 0.38, 0.15), 0.34, 1.0, 3.0)
    leather = mat("Leather", (0.21, 0.13, 0.08), 0.72)
    return {
        "A": dict(base="Superhero_Male.glb", offset=-1.15,
                  skin=mat("Skin_A", (0.57, 0.39, 0.29), 0.62),
                  tunic_mat=mat("Linen_A", (0.78, 0.74, 0.66), 0.86),
                  belt_mat=leather, bronze=bronze, leather=leather,
                  shield_paint=mat("Paint_A", (0.44, 0.11, 0.09), 0.70),
                  tunic_hem=0.60, mail_hem=0.86, mail=True, crest=False,
                  hair=[("Beard", "Hair_Beard.glb", 0), ("Hair", "Hair_Buzzed.glb", 0)]),
        "B": dict(base="Superhero_Male.glb", offset=0.0, scale=(1.04, 1.0, 0.985),
                  skin=mat("Skin_B", (0.71, 0.52, 0.40), 0.62),
                  tunic_mat=mat("Linen_B", (0.44, 0.17, 0.13), 0.86),
                  belt_mat=leather, bronze=bronze, leather=leather,
                  shield_paint=mat("Paint_B", (0.34, 0.31, 0.26), 0.72),
                  tunic_hem=0.58, mail_hem=0.84, mail=True, crest=True,
                  hair=[("Beard", "Hair_Beard.glb", 0), ("Hair", "Hair_SimpleParted.glb", 0)]),
        "C": dict(base="Superhero_Female.glb", offset=1.15, scale=(0.99, 1.0, 1.0),
                  skin=mat("Skin_C", (0.66, 0.45, 0.33), 0.62),
                  tunic_mat=mat("Linen_C", (0.62, 0.55, 0.42), 0.88),
                  belt_mat=leather, bronze=bronze, leather=leather,
                  shield_paint=mat("Paint_C", (0.24, 0.30, 0.27), 0.74),
                  tunic_hem=0.55, mail_hem=0.92, mail=False,
                  hair=[("Hair", "Hair_Long.glb", 0)], shield_size=0.88),
    }


def main():
    wipe()
    cfgs = configs()
    built = {}
    for tag, cfg in cfgs.items():
        arm, parts = build_soldier(tag, cfg["base"], cfg)
        built[tag] = (arm, parts)
        print("BUILT", tag, "parts", len(parts))

    clips = load_clips(None)
    for tag, (arm, parts) in built.items():
        attach_clips(arm, clips)

    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, 60
    for tag, (arm, parts) in built.items():
        pose(arm, clips["idle"], 24)
    bpy.context.view_layer.update()
    for tag, (arm, parts) in built.items():
        for o in bpy.data.objects:
            if o.parent is arm and o.type == 'MESH' and o.name.startswith(("Scutum", "Gladius")):
                if o.vertex_groups.get("hand_l"):
                    bake_hand_fix(o, arm, "hand_l")
                elif o.vertex_groups.get("hand_r"):
                    bake_hand_fix(o, arm, "hand_r")
                if o.name.startswith("Scutum"):
                    for v in o.data.vertices:
                        v.co += Vector((0.080, -0.020, 0.0))
                    o.data.update()
    bpy.context.view_layer.update()
    for tag, (arm, parts) in built.items():
        arm.location.x = cfgs[tag]["offset"]

    from lib import render as R
    R.setup((1280, 1600), int(os.environ.get("MOD_SAMPLES", 40)))
    R.ground(0.0)
    R.studio(neutral=True)

    quick = os.environ.get("MOD_QUICK") == "1"
    if quick:
        R.setup((720, 900), 20)
        R.camera((0, -5.0, 1.02), (0, 0, 1.02), 50)
        R.shoot(os.path.join(OUT, "preview_front3.png"))
        print("QUICK_OK")
        return

    stats = report(built)
    shots(built, clips)
    export(built, clips)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "modular_poc.blend"))
    print("STATS", stats)
    print("POC_OK")


def report(built):
    """Triangle / material / draw-call budget per soldier."""
    out = {}
    for tag, (arm, parts) in built.items():
        tris = 0
        mats = set()
        meshes = 0
        for o in bpy.data.objects:
            if o.parent is arm and o.type == 'MESH':
                o.data.calc_loop_triangles()
                tris += len(o.data.loop_triangles)
                meshes += 1
                for m in o.data.materials:
                    if m:
                        mats.add(m.name)
        out[tag] = dict(meshes=meshes, tris=tris, materials=len(mats),
                        draw_calls=meshes, bones=len(arm.data.bones))
    return out


def shots(built, clips):
    from lib import render as R
    R.setup((1100, 1400), int(os.environ.get("MOD_SAMPLES", 36)))
    R.ground(0.0)

    R.studio(neutral=True)
    R.camera((0, -6.0, 1.05), (0, 0, 1.05), 50)
    R.shoot(os.path.join(OUT, "01_lineup_front.png"))
    R.camera((6.2, 0.0, 1.05), (0, 0, 1.05), 50)
    R.shoot(os.path.join(OUT, "02_lineup_side.png"))
    R.camera((0, 6.0, 1.05), (0, 0, 1.05), 50)
    R.shoot(os.path.join(OUT, "03_lineup_back.png"))

    R.setup((1000, 1250), int(os.environ.get("MOD_SAMPLES", 36)))
    R.studio(neutral=False)
    R.camera((-0.75, -1.35, 1.72), (0.0, 0.0, 1.50), 85)
    R.shoot(os.path.join(OUT, "04_closeup_light.png"))

    R.setup((1280, 800), int(os.environ.get("MOD_SAMPLES", 36)))
    R.camera((2.6, -21.0, 4.6), (0.0, 0.0, 1.05), 42)
    R.shoot(os.path.join(OUT, "05_tactical_distance.png"))

    # animation sheet: the same soldier in four clips
    arm, parts = built["B"]
    R.setup((560, 760), 28)
    R.studio(neutral=True)
    R.camera((0.9, -4.2, 1.15), (0.0, 0.0, 1.02), 62)
    for key, frame in (("idle", 30), ("walk", 10), ("run", 6), ("attack", 14)):
        act = clips[key]
        bpy.context.scene.frame_set(int(frame))
        pose(arm, act, frame)
        bpy.context.view_layer.update()
        R.shoot(os.path.join(OUT, f"pose_{key}.png"))
    pose(arm, clips["idle"], 24)


def export(built, clips):
    """One GLB per soldier, all sharing the same rig and clip names."""
    for tag, (arm, parts) in built.items():
        bpy.ops.object.select_all(action='DESELECT')
        arm.select_set(True)
        for o in bpy.data.objects:
            if o.parent is arm or o is arm:
                o.select_set(True)
        path = os.path.join(OUT, f"legionary_{tag}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format='GLB', use_selection=True,
            export_apply=False, export_animations=True,
            export_animation_mode='ACTIONS', export_bake_animation=True,
            export_yup=True, export_texcoords=True, export_normals=True)
        print("EXPORTED", path, os.path.getsize(path))


if __name__ == "__main__":
    main()
