"""Builds the authored kit for the two soldiers of Etapa 0: a Lusitanian warrior and a Roman legionary.

  python art/blender/soldiers/src/soldiers_build.py <body.glb> <anim_ual1.glb> <anim_ual2.glb> \
      <art/blender/soldados.blend> <art/blender/texturas> <out dir for the two .glb>

The kit rides the existing Quaternius 65-bone skeleton rigidly: every piece is authored in

the bind pose of that body and named after the bone it hangs from (Head, hand_l, hand_r,

spine_01, calf_l, calf_r), so the runtime attaches it with `rig.attach` and every existing

animation keeps working. Gloves, shield and helmet are placed so they meet the hand, the

forearm and the skull of the body: a helmet that sits on the head rather than inside it.

Published: nothing here writes outside the paths it is given.
"""

import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy                                                    # noqa: E402
import meshkit as mk                                          # noqa: E402
from gltfmath import Gltf, rot_x, rot_y, rot_z, move           # noqa: E402
from soldier_atlas import Atlas, PATCHES, uv_rect               # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
BODY, ANIM1, ANIM2, BLEND, TEXDIR, OUTDIR = argv[:6]
os.makedirs(TEXDIR, exist_ok=True)
os.makedirs(OUTDIR, exist_ok=True)

TEX = {k: mk.Patch(*uv_rect(k)) for k in PATCHES}
ATLAS = Atlas()


# ---------------------------------------------------------------------------
# landmarks from the body itself
# ---------------------------------------------------------------------------
def landmarks():
    g = Gltf(BODY)
    skin = g.j["skins"][0]
    names = [g.nodes[i].get("name") for i in skin["joints"]]
    world = {n: g.world(i) for n, i in zip(names, skin["joints"])}
    pos = {n: M[:3, 3].copy() for n, M in world.items()}

    # vertices of the body mesh, in skeleton (bind) space, with their dominant joint
    big = None
    for m in g.j["meshes"]:
        for pr in m["primitives"]:
            a = pr["attributes"]
            if "JOINTS_0" not in a:
                continue
            P = g.acc(a["POSITION"]).astype(np.float64)
            J = g.acc(a["JOINTS_0"]).astype(np.int64)
            W = g.acc(a["WEIGHTS_0"]).astype(np.float64)
            if big is None or len(P) > len(big[0]):
                big = (P, J, W)
    P, J, W = big
    dom = names[int(np.argmax(W[0]))] if False else None
    comp = J[np.arange(len(P)), np.argmax(W, 1)]
    dom = np.array([names[c] for c in comp])

    head = P[dom == "Head"]
    headC = (head.min(0) + head.max(0)) / 2
    headA = float((head[:, 0].max() - head[:, 0].min()) / 2)
    headB = float((head[:, 2].max() - head[:, 2].min()) / 2)
    headR = float(np.max(np.hypot(head[:, 0] - headC[0], head[:, 2] - headC[2])))
    top = float(head.max(0)[1])
    lowest = float(head.min(0)[1])

    # the guard pose: the left hand where Idle_Shield_Loop puts it, in the bind frame of the same hand
    a2 = Gltf(ANIM2)
    a1 = Gltf(ANIM1)
    guard = None
    for src, clip in ((a2, "Idle_Shield_Loop"), (a1, "Idle_Shield_Loop")):
        ci = src.clip(clip)
        if ci < 0:
            continue
        # frame 1 of the clip: the pose the modular kit was calibrated on (kit_manifest, v1)
        over = src.sample(ci, 1.0 / 30.0)
        hi = src.node_index("hand_l")
        guard = src.world(hi, over)
        break
    return {
        "headC": headC, "headR": headR, "headA": headA, "headB": headB, "top": top, "chin": lowest,
        "world": world, "pos": pos, "names": names,
        "handL": world["hand_l"], "handR": world["hand_r"], "guardL": guard,
    }


L = landmarks()
HEAD_C = L["headC"]
HEAD_R = L["headR"]
HEAD_A = L["headA"]                 # half the skull's width (the kit is fitted to the ellipsis, not a circle)
HEAD_B = L["headB"]                 # half its depth
HEAD_TOP = L["top"]
HEAD_CHIN = L["chin"]
BIND = L["world"]                   # bind-pose world matrix of every bone


def head_fit(clear):
    """The lathe radii for a shell around the skull with `clear` metres of room on every side.

    A helmet built on one radius is too wide at the ears and too tight at the back of the skull;
    the head is 0.181 m across and 0.221 m deep, so the lathe is squashed to that ellipsis.
    """
    a = HEAD_A + clear
    return a, a, (HEAD_B + clear) / a
HAND_L = L["handL"]
HAND_R = L["handR"]
GUARD_L = L["guardL"] if L["guardL"] is not None else L["handL"]
SPINE1 = L["pos"]["spine_01"]
SPINE3 = L["pos"]["spine_03"]
CALF_L = L["pos"]["calf_l"]
CALF_R = L["pos"]["calf_r"]
print("landmarks: head %.3f wide x %.3f deep (r %.3f), crown %.3f, guard hand %s"
      % (2 * HEAD_A, 2 * HEAD_B, HEAD_R, HEAD_TOP, np.round(GUARD_L[:3, 3], 3)))

# bring a piece authored in the guard pose back into the bind pose (what attachInPose does at runtime)
TO_BIND_L = HAND_L @ np.linalg.inv(GUARD_L)
# the fist frame the game already uses for a held weapon (HAND_BASIS + the fist offset in rigSoldier)
HAND_BASIS = np.array([[0.0, 0.0, -1.0, 0.0], [1.0, 0.0, 0.0, 0.0], [0.0, -1.0, 0.0, 0.0], [0.0, 0.0, 0.0, 1.0]])
FIST = move(-0.03, 0.085, 0.0) @ HAND_BASIS
WEAPON_L = HAND_R @ FIST


def tf(M):
    """Kit transform: a numpy 4x4 as the nested lists meshkit expects."""
    return M.tolist()


def world(p):
    return tuple(float(v) for v in p)


def hand_point(M):
    return M[:3, 3]


def up(M):
    return M[:3, 1]


def fwd(M):
    return M[:3, 2]


# ---------------------------------------------------------------------------
# Lusitanian warrior
# ---------------------------------------------------------------------------
def lusitano():
    kits = []
    R, _, BS = head_fit(0.010)
    cx, cy, cz = HEAD_C
    yb = HEAD_TOP - 0.062                # the cap's rim, above the brow (not across the eyes)
    yt = HEAD_TOP + 0.012

    # sinew/leather cap: a bowl over the crown, a hair fuller at the back, a bound rim
    cap = mk.Kit("head_cap", "Head")
    prof = [(R * .92, yb - .012), (R * 1.02, yb + .006), (R * 1.0, yb + .034),
            (R * .96, (yb + yt) / 2), (R * .74, yt - .028), (R * .40, yt - .004), (R * .10, yt + .004)]
    mk.lathe(cap, TEX["sinew"], prof, segs=26, centre=(cx, 0, cz), a_scale=1.0, b_scale=BS, close_top=True)
    mk.lathe(cap, TEX["hide"], [(R * 1.06, yb - .016), (R * 1.08, yb + .002), (R * 1.02, yb + .012)],
             segs=26, centre=(cx, 0, cz), a_scale=1.0, b_scale=BS, flip=True)
    # a low ridge down the middle of the crown
    mk.box(cap, TEX["sinew"], (0.014, 0.012, R * 1.9), centre=(cx, yt - .012, cz + .012))
    # three crests, the mark of the band: thin upright fins, swept a little back
    for i, dx in enumerate((-R * .52, 0.0, R * .52)):
        mk.feather(cap, TEX["wool_red"], 0.085, 0.032, centre=(cx + dx, yt - .010, cz - .004),
                   rot=(-0.22, 0.0, 0.0), curve=0.18, segs=4)
    # chinstrap: two thongs from the rim, under the jaw to a knot
    for sx in (1.0, -1.0):
        path = []
        for k in range(7):
            f = k / 6
            path.append((cx + sx * (R * 1.0 - .02 * f), yb + .004 - .075 * f ** 1.5,
                         cz + .01 + .045 * math.sin(math.pi * f * .8)))
        mk.tube(cap, TEX["hide"], path, 0.0062, segs=5)
    kits.append(cap)

    # caetra: small round hide shield, dished, bossed and studded; the fist closes on a bar right
    # behind the boss, so the board's inner face sits 12 mm off the hand and never floats
    hp = hand_point(GUARD_L)
    sh = mk.Kit("hand_l_caetra", "hand_l")
    sh.push_tf(tf(TO_BIND_L))
    c = (hp[0], hp[1] + 0.012, hp[2] + 0.010)
    mk.ellipse_disc(sh, TEX["caetra"], .58, .58, 40, 40, depth=.048, sign=-1.0, centre=c)
    mk.oval_band(sh, TEX["hide"], .58, .58, 40, 0, z0=.002, out=.016, centre=c)
    # iron boss and eight bronze studs, on the outside face
    mk.lathe(sh, TEX["iron"], [(.0, 0), (.03, .012), (.055, .032), (.072, .05), (.078, .055)],
             segs=16, centre=(c[0], c[1], c[2] + .046), close_top=True)
    for k in range(8):
        a = math.tau * k / 8 + .39
        s = (c[0] + math.cos(a) * .225, c[1] + math.sin(a) * .225, c[2] + .042)
        mk.lathe(sh, TEX["bronze"], [(0, 0), (.012, .004), (.016, .009), (.008, .013)], segs=8, centre=s, close_top=True)
    # the bar the fist closes on, and the two rings that carry it to the board
    mk.box(sh, TEX["wood"], (.16, .028, .024), centre=(c[0], c[1], c[2] - .006))
    for sx in (-1, 1):
        mk.tube(sh, TEX["iron"], [(c[0] + sx * .075, c[1] + .035, c[2] + .008),
                                  (c[0] + sx * .075, c[1] - .035, c[2] + .008)], .0045, segs=5, cap=True)
    sh.pop_tf()
    kits.append(sh)

    # falcata: forward-curved single-edged blade with a hooked hilt, in the right fist
    # grip at the origin, blade along +Z of the hand bone: the same convention as the modular
    # kit (kit_manifest sockets), so the runtime mounts it with an identity transform
    wp = mk.Kit("hand_r_falcata", "hand_r")
    wp.push_tf(tf(HAND_R @ rot_x(math.pi / 2)))
    blade = [(-.026, .02)]
    for k in range(1, 9):
        f = k / 8
        blade.append((-.026 + .050 * f ** 1.4, .02 + .50 * f))
    for k in range(7, -1, -1):
        f = k / 8
        blade.append((.018 + .012 * f, .02 + .50 * f * .98))
    mk.blade(wp, TEX["iron"], blade, .0055)
    mk.box(wp, TEX["bronze"], (.045, .02, .016), centre=(.0, .012, 0))
    mk.box(wp, TEX["wood"], (.026, .075, .022), centre=(.004, -.028, 0))
    mk.lathe(wp, TEX["bronze"], [(0, 0), (.018, .004), (.014, .012)], segs=10, centre=(.006, -.07, 0))
    wp.pop_tf()
    kits.append(wp)

    # belt: a leather band with a bronze buckle and a few plates
    belt = mk.Kit("spine_01_belt", "spine_01")
    w, h, d = 0.36, 0.045, 0.30
    y = SPINE1[1] + .01
    ring = []
    for k in range(28):
        a = math.tau * k / 28
        ring.append((math.cos(a) * w / 2, y + math.sin(a) * .012, math.sin(a) * d / 2))
    mk.tube(belt, TEX["hide"], ring, .011, segs=5, closed=True)
    mk.box(belt, TEX["bronze"], (.05, .036, .012), centre=(0, y, d / 2 + .006))
    for k in range(-2, 3):
        if not k:
            continue
        a = math.pi / 2 + k * .42
        mk.box(belt, TEX["bronze"], (.028, .03, .008),
               centre=(math.cos(a) * w / 2, y, math.sin(a) * d / 2 + .004), rot=(0, -a + math.pi / 2, 0))
    kits.append(belt)

    # leg wraps: cloth puttees from the ankle to below the knee, on both legs
    for side, base in (("l", CALF_L), ("r", CALF_R)):
        kit = mk.Kit("calf_%s_puttee_%s" % (side, side), "calf_%s" % side)
        x, yc, z = float(base[0]), float(base[1]), float(base[2])
        prof = []
        for k in range(9):
            f = k / 8
            prof.append((.058 - .012 * f + .004 * (k % 2), -.20 + .40 * f))
        mk.lathe(kit, TEX["wool"], prof, segs=14, centre=(x, yc, z), flip=True)
        kits.append(kit)
    return kits


# ---------------------------------------------------------------------------
# Roman legionary
# ---------------------------------------------------------------------------
def legionario():
    kits = []
    R, _, BS = head_fit(0.010)
    cx, cy, cz = HEAD_C
    yb = HEAD_TOP - 0.085                # the brim sits on the brow, above the eyes
    yt = HEAD_TOP + 0.022

    # Montefortino: bronze bowl with a flared neck guard, a bound rim, a knob and plumes
    helm = mk.Kit("head_montefortino", "Head")
    bowl = [(R * 1.02, yb), (R * 1.04, yb + .03), (R * 1.0, yb + .07),
            (R * .82, yt - .075), (R * .46, yt - .022), (R * .16, yt - .004), (R * .05, yt)]
    mk.lathe(helm, TEX["bronze"], bowl, segs=26, centre=(cx, 0, cz), a_scale=1.0, b_scale=BS, close_top=True)
    # neck guard: the rim dips and flares at the back
    guard = []
    for k in range(13):
        a = math.pi * (0.55 + 1.0 * k / 12)
        guard.append((cx + math.cos(a) * R * 1.14, yb - .028 + .012 * math.sin(math.pi * k / 12),
                      cz + math.sin(a) * R * 1.26 * BS))
    mk.tube(helm, TEX["bronze"], guard, .012, segs=6, cap=True)
    # bound rim around the bowl
    rim = []
    for k in range(26):
        a = math.tau * k / 26
        rim.append((cx + math.cos(a) * R * 1.035, yb + .028, cz + math.sin(a) * R * 1.11 * BS))
    mk.tube(helm, TEX["bronze"], rim, .0085, segs=5, closed=True)
    # apex knob and the socket for the plumes
    mk.lathe(helm, TEX["bronze"], [(.026, 0), (.03, .012), (.022, .03), (.01, .04)], segs=12,
             centre=(cx, yt - .004, cz), close_top=True)
    # three side plumes, swept back, one rank above the other
    for i, (dx, back) in enumerate(((-.045, .02), (0.0, .0), (.045, .02))):
        mk.feather(helm, TEX["wool_red"], 0.16, 0.045, centre=(cx + dx, yt - .004, cz + .01 - back),
                   rot=(-0.30 - .1 * i, 0.12 * (i - 1), 0.0), curve=0.22, segs=5)
    # cheek guards: two curved bronze plates in front of the ears, three discs on each
    for sx in (-1.0, 1.0):
        pc = (cx + sx * R * .80, cy - .055, cz + .035)
        mk.plate(helm, TEX["bronze"], .075, .105, 4.0, .006, centre=pc, rot=(.06, sx * -.75, 0), nu=4, nv=4)
        for k in range(3):
            mk.lathe(helm, TEX["bronze"], [(0, 0), (.011, .003), (.013, .006)],
                     segs=8, centre=(pc[0] + sx * .012, pc[1] + .032 - k * .032, pc[2] + .022), close_top=True)
    kits.append(helm)

    # scutum: curved oval board, painted face outside, leather rim binding and brass edging,
    # a wooden spina on the inside face, an iron umbo outside and the grip the fist closes on.
    # The board is hung from the hand, not from the camera: its inner face sits 14 mm in front
    # of the fist, so the whole shield is carried by the grip and nothing floats.
    hp = hand_point(GUARD_L)
    sc = mk.Kit("hand_l_scutum", "hand_l")
    sc.push_tf(tf(TO_BIND_L))
    W, H, Rc = .66, 1.18, .62
    inner = hp[2] + .010                 # the face that looks at the chest: 10 mm off the fist
    c = (hp[0] - .02, hp[1] - .07, inner + .012)   # painted face at the board's front
    curve = -(1.0 / (2 * Rc))
    mk.ellipse_disc(sc, TEX["scutum"], W, H, 44, 56, centre=c, curve=curve, depth=0.0)
    mk.ellipse_disc(sc, TEX["wood"], W - .03, H - .03, 36, 48, centre=(c[0], c[1], inner), curve=curve, flip=True)
    mk.oval_band(sc, TEX["hide"], W, H, 36, 0, out=.016, centre=c)
    mk.oval_band(sc, TEX["bronze"], W + .004, H + .004, 36, 0, z0=.001, out=.006, centre=(c[0], c[1], c[2] + .002))
    # spina: the wooden spine runs down the inside face, behind the wood, where the hand is
    mk.box(sc, TEX["wood"], (.055, H * .94, .022), centre=(c[0], c[1], inner - .011))
    # umbo: the iron boss on the painted face, at the height of the grip
    mk.lathe(sc, TEX["iron"], [(.0, 0), (.035, .016), (.065, .04), (.082, .062)], segs=18,
             centre=(c[0], c[1] + .04, c[2] - .002), close_top=True)
    # the grip: a wooden bar from the fist to the inside face, plus two iron straps
    mk.box(sc, TEX["wood"], (.19, .04, .034), centre=(hp[0], hp[1] + .042, inner - .012))
    for sy in (-1, 1):
        mk.tube(sc, TEX["iron"], [(hp[0] + .07, hp[1] + .042 + sy * .016, inner - .026),
                                  (hp[0] + .07, hp[1] + .042 + sy * .016, inner - .001)], .004, segs=5, cap=True)
    sc.pop_tf()
    kits.append(sc)

    # gladius hispaniensis: waisted blade with a long point, bone grip, brass pommel
    wp = mk.Kit("hand_r_gladius", "hand_r")
    wp.push_tf(tf(HAND_R @ rot_x(math.pi / 2)))
    gb = [(-.028, .03), (.028, .03), (.024, .30), (.028, .42), (.014, .52), (0.0, .64),
          (-.014, .52), (-.028, .42), (-.024, .30)]
    mk.blade(wp, TEX["iron"], gb, .007)
    mk.box(wp, TEX["bronze"], (.06, .022, .03), centre=(0, .018, 0))
    mk.box(wp, TEX["sinew"], (.026, .085, .024), centre=(0, -.032, 0))
    mk.box(wp, TEX["bronze"], (.042, .022, .034), centre=(0, -.082, 0))
    wp.pop_tf()
    kits.append(wp)

    # cingulum: belt, buckle, the apron of studded straps and the scabbard on the right hip
    belt = mk.Kit("spine_01_cingulum", "spine_01")
    w, d = 0.34, 0.29
    y = SPINE1[1] + .005
    ring = []
    for k in range(30):
        a = math.tau * k / 30
        ring.append((math.cos(a) * w / 2, y + math.sin(a) * .01, math.sin(a) * d / 2))
    mk.tube(belt, TEX["hide"], ring, .012, segs=5, closed=True)
    mk.box(belt, TEX["bronze"], (.048, .036, .014), centre=(0, y, d / 2 + .008))
    for k in range(-1, 2):
        mk.box(belt, TEX["bronze"], (.03, .03, .008),
               centre=(math.cos(math.pi / 2 + k * .5) * w / 2, y, math.sin(math.pi / 2 + k * .5) * d / 2 + .006),
               rot=(0, -k * .5, 0))
    # apron: four straps of studded leather hanging in front of the groin, ending in discs
    for i in range(4):
        x = -0.055 + i * 0.037
        top, length = y - .02, .18 + .02 * math.cos(i)
        mk.box(belt, TEX["hide"], (.022, length, .007), centre=(x, top - length / 2, d / 2 + .012))
        for k in range(3):
            mk.lathe(belt, TEX["bronze"], [(0, 0), (.007, .002), (.008, .004)], segs=6,
                     centre=(x, top - .04 - k * .045, d / 2 + .018), close_top=True)
        mk.lathe(belt, TEX["bronze"], [(.0, 0), (.013, .004), (.014, .009)], segs=8,
                 centre=(x, top - length, d / 2 + .014), close_top=True)
    # scabbard: a brass-framed leather sheath, hung from the belt on the right hip
    sx = .155
    mk.box(belt, TEX["hide"], (.05, .46, .028), centre=(sx, y - .28, .03), rot=(0, 0, .06))
    for yy in (y - .07, y - .30, y - .49):
        mk.box(belt, TEX["bronze"], (.052, .022, .032), centre=(sx, yy, .03), rot=(0, 0, .06))
    mk.box(belt, TEX["bronze"], (.02, .06, .02), centre=(sx, y - .02, .03), rot=(0, 0, .06))
    kits.append(belt)

    # ocrea: the bronze greave on the leading left shin, moulded to the calf
    gr = mk.Kit("calf_l_ocrea", "calf_l")
    x, yc, z = float(CALF_L[0]), float(CALF_L[1]), float(CALF_L[2])
    prof = [(.066, -.20), (.072, -.12), (.074, -.02), (.068, .08), (.058, .16)]
    mk.lathe(gr, TEX["bronze"], prof, segs=16, centre=(x, yc, z), arc=math.pi * 1.15,
             start=-math.pi * .575, flip=True)
    kits.append(gr)
    return kits


# ---------------------------------------------------------------------------
# bpy assembly
# ---------------------------------------------------------------------------
def to_blender(p):
    """glTF (x, y up, z front) → Blender (x, y, z up); the exporter undoes this."""
    return (p[0], -p[2], p[1])


def make_material():
    mat = bpy.data.materials.new("M_soldado_atlas")
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    col = nt.nodes.new("ShaderNodeTexImage")
    nrm = nt.nodes.new("ShaderNodeTexImage")
    orm = nt.nodes.new("ShaderNodeTexImage")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    for img, path in ((col, "soldado_atlas_color.jpg"), (nrm, "soldado_atlas_normal.jpg"), (orm, "soldado_atlas_orm.jpg")):
        img.image = bpy.data.images.load(os.path.join(TEXDIR, path), check_existing=True)
        img.image.colorspace_settings.name = "sRGB" if img is col else "Non-Color"
        img.interpolation = "Linear"
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    bsdf.inputs["Specular IOR Level"].default_value = .3
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_object(kit, mat, collection, prefix, local=False):
    """A kit piece as a bpy object.

    `local` bakes the bone's inverse bind matrix into the vertices, so the exported glTF node
    can hang from that bone with an identity transform: what a Godot BoneAttachment3D and a
    Three.js `bone.attach` both expect (kit_manifest sockets).
    """
    mesh = bpy.data.meshes.new(prefix + "_" + kit.name + ("_local" if local else ""))
    V = np.array(kit.verts, dtype=np.float64)
    faces = kit.faces
    if local:
        M = np.linalg.inv(BIND[kit.mount])
        V = V @ M[:3, :3].T + M[:3, 3]
        if np.linalg.det(M[:3, :3]) < 0:
            faces = [list(reversed(f)) for f in faces]
    verts = [to_blender(v) for v in V]
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    uv = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        poly.use_smooth = kit.smooth
        for k, li in enumerate(poly.loop_indices):
            corner = poly.loop_start + k
            uv.data[li].uv = kit.uvs[corner]
    mesh.update()
    obj = bpy.data.objects.new(prefix + "_" + kit.mount + ("_local" if local else ""), mesh)
    obj["mount"] = kit.mount        # the runtime attaches it to this bone (the name is only for the .blend)
    obj["part"] = kit.name
    obj.data.materials.append(mat)
    collection.objects.link(obj)
    return obj


def main():
    # a clean scene, with the body only as reference for the eye
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col_ref = bpy.data.collections.new("corpo_referencia")
    col_exp = bpy.data.collections.new("export")
    col_tex = bpy.data.collections.new("atlas")
    for c in (col_ref, col_exp, col_tex):
        bpy.context.scene.collection.children.link(c)

    bpy.ops.import_scene.gltf(filepath=BODY)
    for o in list(bpy.context.selected_objects):
        for c in list(o.users_collection):
            if c not in (col_ref,):
                c.objects.unlink(o)
                col_ref.objects.link(o)

    # the atlas, saved next to the .blend as the reproducible source of the textures
    col, nrm, orm = ATLAS.arrays()
    for name, arr, srgb in (("soldado_atlas_color.jpg", col, True),
                            ("soldado_atlas_normal.jpg", nrm, False),
                            ("soldado_atlas_orm.jpg", orm, False)):
        img = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
        img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"     # before the pixels: changing it reloads them
        px = np.concatenate([arr.astype(np.float32) / 255.0, np.ones((SIZE, SIZE, 1), np.float32)], -1)
        img.pixels.foreach_set(np.ascontiguousarray(px, np.float32).ravel())
        img.update()
        img.file_format = "JPEG"
        img.filepath_raw = os.path.join(TEXDIR, name)
        img.save()
        # the same atlas as PNG: Godot 4.7 refuses these JPEGs in its texture importer, and the
        # demo reads the images itself, so both formats are shipped from one source
        img.file_format = "PNG"
        img.filepath_raw = os.path.join(TEXDIR, name.rsplit(".", 1)[0] + ".png")
        img.save()
    mat = make_material()

    out = {}
    for side, fn in (("lusitano", lusitano), ("legionario", legionario)):
        kits = fn()
        objs = []
        for kit in kits:
            base = kit.mount
            if bpy.data.objects.get(base):
                print("warning: two pieces on %s in %s; exporting the first" % (base, side))
            objs.append(build_object(kit, mat, col_exp, side))
        tris = sum(k.n_tris() for k in kits)
        out[side] = (objs, tris, kits)
        print("%s: %d pieces, %d triangles, %s" % (side, len(kits), tris,
                                                  [(k.name, k.mount, k.n_tris()) for k in kits]))

    # export one file per soldier: only its own meshes, in the bind pose
    all_objs = [o for objs, _, _ in out.values() for o in objs]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for side, (objs, _, _) in out.items():
        for o in all_objs:
            o.select_set(o in objs)
        path = os.path.join(OUTDIR, "soldado_%s.glb" % side)
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
            export_texcoords=True, export_normals=True, export_tangents=True,
            export_materials="EXPORT", export_image_format="AUTO", export_cameras=False,
            export_lights=False, export_animations=False, export_extras=True)
        print("exported", path)

    # Tribola: the same pieces again, baked into the space of the bone they hang from, one file
    # per piece, named as the modular kit's pieces so the two are interchangeable.
    kdir = os.path.join(OUTDIR, "kit_v2")
    os.makedirs(kdir, exist_ok=True)
    pieces = {}
    for side, (_, tris, kits) in out.items():
        for kit in kits:
            low = kit.name.lower()
            pre = (kit.mount + "_").lower()
            part = kit.name[len(kit.mount) + 1:] if low.startswith(pre) else kit.name
            if part in pieces:      # two pieces on the same bone (the two puttees): keep both
                part = kit.name
            obj = build_object(kit, mat, col_exp, side, local=True)
            for o in bpy.context.view_layer.objects:
                o.select_set(o is obj)
            path = os.path.join(kdir, part + ".glb")
            bpy.ops.export_scene.gltf(
                filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                export_texcoords=True, export_normals=True, export_tangents=True,
                export_materials="EXPORT", export_image_format="AUTO", export_cameras=False,
                export_lights=False, export_animations=False, export_extras=True)
            pieces.setdefault(part, {"file": "kit_v2/%s.glb" % part, "bone": kit.mount,
                                     "triangles": kit.n_tris(), "soldiers": []})
            pieces[part]["soldiers"].append(side)
            print("exported", path, "(%s, %s)" % (kit.mount, part))

    sockets = {}
    for part, p in sorted(pieces.items()):
        grip = {"scutum": "grip bar at the site of the fist; origin is on the hand",
                "caetra": "grip bar behind the boss; origin is on the hand"}.get(
            part, "grip at the site of the fist" if p["bone"].startswith("hand") else "bone origin")
        sockets[part] = {
            "bone": p["bone"],
            "local_position": [0.0, 0.0, 0.0],
            "local_rotation_euler_deg": [0.0, 0.0, 0.0],
            "geometry": "bone-local: vertices are already in the bone's space, mount with an identity transform",
            "grip": grip,
            "note": "attach to BoneAttachment3D(%s) with Transform3D.IDENTITY" % p["bone"],
        }
    manifest = {
        "name": "Tribola soldiers v2 kit",
        "version": 2,
        "units": "metres",
        "axes": "Y up, +Z forward; the helmet sits around the skull, the shields hang from the hand",
        "generated_by": "art/blender/soldiers/src/soldiers_build.py",
        "licence": "Original procedural geometry and textures; body and animations are Quaternius CC0.",
        "body": "Quaternius Universal Base Characters (assets/chars/body.glb), 65 bones",
        "head_fit": {"width_m": round(2 * HEAD_A, 4), "depth_m": round(2 * HEAD_B, 4),
                     "crown_m": round(HEAD_TOP, 4), "chin_m": round(HEAD_CHIN, 4)},
        "sockets": sockets,
        "pieces": pieces,
        "materials": [{"name": "M_soldado_atlas",
                       "textures": ["soldado_atlas_color.jpg", "soldado_atlas_normal.jpg", "soldado_atlas_orm.jpg"],
                       "note": "one atlas, 1024 sq, embedded in every GLB"}],
        "soldiers": {side: {"triangles": tris, "pieces": [k.name for k in kits]}
                     for side, (_, tris, kits) in out.items()},
        "differences_from_v1": {
            "helmet": "bowl built on the skull's ellipsis (0.181 x 0.221 m) with 10 mm of room, so no scale or lift is needed; "
                      "the brim sits on the brow and the nape guard drops behind the neck",
            "shields": "the board is hung from the grip: the inner face is 14 mm in front of the fist, so no camera-tuned offset",
            "scutum": "the painted face is the outside; the spina and the grip are on the inside face",
            "materials": "one atlas material and three textures for the whole kit instead of up to 9 materials per soldier",
            "mounting": "one identity transform per bone: no SHIELD_OFFSET, no HELMET_XFORM",
        },
    }
    mpath = os.path.join(OUTDIR, "kit_manifest.json")
    with open(mpath, "w") as fh:
        json.dump(manifest, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    print("wrote", mpath)

    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("saved", BLEND)


SIZE = 1024

if __name__ == "__main__":
    main()
