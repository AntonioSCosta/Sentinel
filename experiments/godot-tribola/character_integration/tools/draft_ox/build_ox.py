"""Draft ox, step 2: quadruped rig, skinning, Idle and Walk, export to glTF.

    python build_ox.py -- <prep.blend> <out.blend> <out.glb> [report.json]

The skeleton follows bovine anatomy (scapula, humerus, radius, metacarpus, hoof; femur, tibia, metatarsus, hoof; spine,
neck, head, ears, tail). The joints were placed from slices of the normalised mesh (prep_ox.py prints them).
Walk is a lateral-sequence four-beat walk authored in place: each hoof is driven by a reverse-foot controller that
moves backward at exactly WALK_SPEED while planted, so the clip played at cart_speed / WALK_SPEED does not slide.
Lower limbs are solved by two-bone IK (carpus, hock), the upper limb bones swing by FK, then everything is baked
to plain bone keys and the helper bones are left out of the export.
"""
import bpy, sys, math, json
from mathutils import Vector, Matrix, Quaternion, Euler

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT_BLEND, OUT_GLB = args[0], args[1], args[2]
REPORT = args[3] if len(args) > 3 else ""

FPS = 30
WALK_FRAMES = 30               # one stride cycle: 1.0 s
WALK_SPEED = 1.3               # m/s: the Tribola cart's speed, so the clip plays at x1 with the convoy
DUTY = 0.62                    # fraction of the cycle each hoof is on the ground
HIND_FORWARD = 0.08            # m: the hind stance window sits this far forward (no over-extension behind the rump)
# lateral sequence: each hind hoof is followed by the fore hoof on the same side
TOUCHDOWN = {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}
LIFT = {"F": 0.13, "H": 0.10}  # hoof clearance at mid-swing (m)
IDLE_FRAMES = 240              # 8 s

# ---- joints (Blender space: head toward -Y, left = +X, ground z = 0) -------------------------------------------------
def legs(side):
    s = 1.0 if side == "L" else -1.0
    return {
        # fore: withers -> point of shoulder -> elbow -> carpus -> fetlock -> hoof
        f"scap_F{side}": ((0.09 * s, -0.24, 1.18), (0.16 * s, -0.40, 0.84), "spine2"),
        f"hum_F{side}": ((0.16 * s, -0.40, 0.84), (0.155 * s, -0.16, 0.54), f"scap_F{side}"),
        f"rad_F{side}": ((0.155 * s, -0.16, 0.54), (0.15 * s, -0.215, 0.32), f"hum_F{side}"),
        f"mc_F{side}": ((0.15 * s, -0.215, 0.32), (0.145 * s, -0.19, 0.105), f"rad_F{side}"),
        f"hoof_F{side}": ((0.145 * s, -0.19, 0.105), (0.15 * s, -0.30, 0.02), f"mc_F{side}"),
        # hind: hip joint -> stifle -> hock -> fetlock -> hoof
        f"fem_H{side}": ((0.12 * s, 0.80, 0.98), (0.165 * s, 0.66, 0.66), "pelvis"),
        f"tib_H{side}": ((0.165 * s, 0.66, 0.66), (0.15 * s, 0.99, 0.45), f"fem_H{side}"),
        f"mt_H{side}": ((0.15 * s, 0.99, 0.45), (0.15 * s, 0.925, 0.105), f"tib_H{side}"),
        f"hoof_H{side}": ((0.15 * s, 0.925, 0.105), (0.155 * s, 0.81, 0.02), f"mt_H{side}"),
    }

BONES = {
    "root": ((0, 0.3, 0.0), (0, 0.3, 0.25), None),
    "pelvis": ((0, 0.85, 1.08), (0, 0.45, 1.10), "root"),
    "spine1": ((0, 0.45, 1.10), (0, 0.05, 1.12), "pelvis"),
    "spine2": ((0, 0.05, 1.12), (0, -0.30, 1.13), "spine1"),
    "neck1": ((0, -0.30, 1.05), (0, -0.58, 1.10), "spine2"),
    "neck2": ((0, -0.58, 1.10), (0, -0.80, 1.22), "neck1"),
    "head": ((0, -0.80, 1.22), (0, -1.10, 0.93), "neck2"),
    "tail1": ((0, 1.00, 1.20), (0, 1.07, 0.98), "pelvis"),
    "tail2": ((0, 1.07, 0.98), (0, 1.075, 0.76), "tail1"),
    "tail3": ((0, 1.075, 0.76), (0, 1.075, 0.56), "tail2"),
    "tail4": ((0, 1.075, 0.56), (0, 1.08, 0.20), "tail3"),
}
BONES.update(legs("L"))
BONES.update(legs("R"))

bpy.ops.wm.open_mainfile(filepath=SRC)
sc = bpy.context.scene
sc.render.fps = FPS
lod0 = bpy.data.objects["OX_LOD0"]
lod1 = bpy.data.objects["OX_LOD1"]


def find_ears():
    """Ear tips: the outermost head vertices below the horns (the horns are rigid with the head)."""
    ears = {}
    for side, s in (("L", 1), ("R", -1)):
        # below the horn bases (z > 1.28 is horn) and behind the eyes
        pts = [v.co for v in lod0.data.vertices if v.co.x * s > 0.2 and 1.14 < v.co.z < 1.27 and -0.84 < v.co.y < -0.68]
        if len(pts) > 10:
            tip = max(pts, key=lambda p: abs(p.x))
            ears[side] = tip
    return ears


ears = find_ears()
for side, tip in ears.items():
    s = 1.0 if side == "L" else -1.0
    BONES[f"ear_{side}"] = ((0.13 * s, -0.79, 1.23), tuple(tip), "head")

# ---- armature ------------------------------------------------------------------------------------------------------------
arm_data = bpy.data.armatures.new("OxRig")
arm = bpy.data.objects.new("OxRig", arm_data)
sc.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
for name, (h, t, parent) in BONES.items():
    b = arm_data.edit_bones.new(name)
    b.head, b.tail = Vector(h), Vector(t)
    # local X = world +X wherever the bone allows it: +X rotations then pitch every bone the same way
    d = (b.tail - b.head).normalized()
    z = Vector((1, 0, 0)).cross(d)
    b.align_roll(z if z.length > 0.3 else Vector((0, 0, 1)))
    if parent:
        b.parent = arm_data.edit_bones[parent]
        b.use_connect = (Vector(h) - arm_data.edit_bones[parent].tail).length < 1e-4
# reverse-foot controllers (helpers, not deforming, unparented so the body's bob does not move the hooves): pivot at
# the toe on the ground (the hoof rolls over it), children: the IK target at the fetlock and a copy of the hoof bone
for leg in ("FL", "FR", "HL", "HR"):
    hoof = arm_data.edit_bones[f"hoof_{leg}"]
    c = arm_data.edit_bones.new(f"ctl_{leg}")
    c.head = Vector((hoof.tail.x, hoof.tail.y, 0.0))
    c.tail = c.head + Vector((0, 0.15, 0))
    c.align_roll(Vector((0, 0, -1)))
    c.use_deform = False
    t = arm_data.edit_bones.new(f"tgt_{leg}")
    t.head = hoof.head.copy()
    t.tail = hoof.head + Vector((0, 0, 0.08))
    t.parent = c
    t.use_deform = False
    r = arm_data.edit_bones.new(f"rot_{leg}")
    r.head, r.tail, r.roll = hoof.head.copy(), hoof.tail.copy(), hoof.roll
    r.parent = c
    r.use_deform = False
arm_data.edit_bones["root"].use_deform = True
bpy.ops.object.mode_set(mode='OBJECT')

# ---- skinning: Blender's bone heat weights on both LODs --------------------------------------------------------------
heat_failed = []
for ob in (lod0, lod1):
    for o in sc.objects:
        o.select_set(False)
    ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    unweighted = 0
    for v in ob.data.vertices:
        if sum(g.weight for g in v.groups) < 1e-4:
            unweighted += 1
    heat_failed.append({"mesh": ob.name, "unweighted_vertices": unweighted, "vertices": len(ob.data.vertices)})
print("WEIGHTS", heat_failed)
per_bone = {g.name: 0 for g in lod0.vertex_groups}
for v in lod0.data.vertices:
    for g in v.groups:
        if g.weight > 0.2:
            per_bone[lod0.vertex_groups[g.group].name] += 1
print("PER_BONE", per_bone)


def copy_nearest(ob, src):
    """Vertices of `ob` without weights take those of the nearest weighted vertex of `src` (heat weighting can miss
    vertices on the decimated Meshy surface, and it fails on the coarse LOD1 altogether)."""
    import mathutils
    weighted = [v for v in src.data.vertices if sum(g.weight for g in v.groups) > 1e-4]
    kd = mathutils.kdtree.KDTree(len(weighted))
    for i, v in enumerate(weighted):
        kd.insert(v.co, i)
    kd.balance()
    names = {g.index: g.name for g in src.vertex_groups}
    for v in ob.data.vertices:
        if sum(g.weight for g in v.groups) > 1e-4:
            continue
        _, i, _ = kd.find(v.co)
        for g in weighted[i].groups:
            name = names[g.group]
            vg = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            vg.add([v.index], g.weight, 'REPLACE')


def move_weight(ob, frm, to, keep):
    """Move the weight of group `frm` to group `to` on the vertices where keep(co) is false."""
    gf, gt = ob.vertex_groups.get(frm), ob.vertex_groups.get(to)
    if gf is None:
        return
    for v in ob.data.vertices:
        w = next((g.weight for g in v.groups if g.group == gf.index), 0.0)
        if w > 0 and not keep(v.co):
            gf.remove([v.index])
            old = next((g.weight for g in v.groups if g.group == gt.index), 0.0)
            gt.add([v.index], old + w, 'REPLACE')


copy_nearest(lod0, lod0)
for side, s in (("L", 1), ("R", -1)):
    # heat spreads the ear over the horn and the poll: the horns are rigid with the skull
    move_weight(lod0, f"ear_{side}", "head", lambda c, s=s: c.x * s > 0.16 and c.z < 1.28 and c.y > -0.86)
for g in [g.name for g in lod0.vertex_groups if g.name not in ("head",)]:
    move_weight(lod0, g, "head", lambda c: not (c.z > 1.29 and abs(c.x) > 0.09 and c.y < -0.7))
copy_nearest(lod1, lod0)

# ---- constraints for authoring ---------------------------------------------------------------------------------------
pb = arm.pose.bones
for leg in ("FL", "FR", "HL", "HR"):
    lower = f"mc_{leg}" if leg[0] == "F" else f"mt_{leg}"
    ik = pb[lower].constraints.new('IK')
    ik.target, ik.subtarget = arm, f"tgt_{leg}"
    # fore: humerus, radius, metacarpus (the elbow must drop for the straight stance leg to reach the ground);
    # hind: tibia and metatarsus, the femur swings by FK
    ik.chain_count = 3 if leg[0] == "F" else 2
    cr = pb[f"hoof_{leg}"].constraints.new('COPY_ROTATION')
    cr.target, cr.subtarget = arm, f"rot_{leg}"   # same rest orientation as the hoof: copying it is exact
    cr.mix_mode = 'REPLACE'
    cr.target_space = cr.owner_space = 'WORLD'
for b in pb:
    b.rotation_mode = 'QUATERNION'


def key(name, frame, rot=None, loc=None):
    b = pb[name]
    if rot is not None:
        b.rotation_quaternion = Euler(rot, 'XYZ').to_quaternion() if len(rot) == 3 else rot
        b.keyframe_insert("rotation_quaternion", frame=frame)
    if loc is not None:
        b.location = Vector(loc)
        b.keyframe_insert("location", frame=frame)


def new_action(name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True   # an action the armature is not playing would otherwise be dropped on save
    arm.animation_data_create()
    arm.animation_data.action = act
    for b in pb:
        b.rotation_quaternion = Quaternion()
        b.location = Vector()
    return act


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


# ---- Walk ------------------------------------------------------------------------------------------------------------
def hoof_path(leg, phase):
    """Hoof controller offset from rest (bone-local: y along the controller = forward) and its pitch, at a cycle phase.
    Stance: the hoof slides backward at WALK_SPEED (planted on the moving ground). Swing: a raised arc forward."""
    period = WALK_FRAMES / FPS
    stride = WALK_SPEED * period
    reach = stride * DUTY                      # backward travel while planted
    p = (phase - TOUCHDOWN[leg]) % 1.0         # 0 = touchdown
    lift = LIFT[leg[0]]
    if p < DUTY:
        k = p / DUTY
        fwd = reach / 2 - reach * k            # forward of rest at touchdown, behind at lift-off
        if leg[0] == "H":
            fwd += HIND_FORWARD
        up, pitch = 0.0, 0.0
        if k > 0.82:                           # heel rises before lift-off, rolling over the toe
            pitch = -0.55 * smooth01((k - 0.82) / 0.18)
    else:
        k = (p - DUTY) / (1 - DUTY)
        fwd = -reach / 2 + reach * smooth01(k) + (HIND_FORWARD if leg[0] == "H" else 0.0)
        up = lift * math.sin(math.pi * min(k * 1.1, 1.0))
        pitch = -0.55 * (1 - smooth01(k / 0.45)) + 0.12 * math.sin(math.pi * smooth01((k - 0.45) / 0.55)) * (k > 0.45)
    return fwd, up, pitch


def place_ctl(leg, frame, fwd, up, pitch):
    """Pose a hoof controller in armature space: `fwd` m ahead of rest (-Y), `up` m high, heel raised by -pitch rad."""
    b = pb[f"ctl_{leg}"]
    rest = arm.data.bones[f"ctl_{leg}"].matrix_local
    b.matrix = Matrix.Translation(rest.translation + Vector((0, -fwd, up))) @ Matrix.Rotation(-pitch, 4, 'X') @ rest.to_3x3().to_4x4()
    b.keyframe_insert("location", frame=frame)
    b.keyframe_insert("rotation_quaternion", frame=frame)


def upper_swing(leg, phase):
    """Humerus / femur protraction that keeps the elbow / stifle over the hoof (radians about X)."""
    fwd, up, _ = hoof_path(leg, phase)
    return 0.55 * fwd + (0.35 if leg[0] == "F" else -0.25) * up


new_action("Walk")
for f in range(WALK_FRAMES + 1):
    phase = f / WALK_FRAMES
    fr = f + 1
    for leg in TOUCHDOWN:
        fwd, up, pitch = hoof_path(leg, phase)
        place_ctl(leg, fr, fwd, up, pitch)
        # local +X rotation swings a limb's tip backward: protraction is negative
        if leg[0] == "F":
            th = math.atan2(fwd, 1.1)                 # the whole limb's angle about the withers
            key(f"scap_{leg}", fr, rot=(-0.45 * th, 0, 0))
            key(f"hum_{leg}", fr, rot=(-0.35 * th - 0.35 * up, 0, 0))
        else:
            key(f"fem_{leg}", fr, rot=(-upper_swing(leg, phase), 0, 0))
    a = 2 * math.pi * phase
    # body: two dips per cycle (after each hind touchdown), roll and yaw toward the supporting side
    key("root", fr, loc=(0, 0, 0.022 * math.cos(2 * a) - 0.012))
    key("pelvis", fr, rot=(0.0, 0.035 * math.sin(a), 0.02 * math.sin(a + 0.6)))
    key("spine1", fr, rot=(0.006 * math.cos(2 * a), -0.015 * math.sin(a), -0.012 * math.sin(a + 0.6)))
    key("spine2", fr, rot=(0.0, -0.012 * math.sin(a + 1.2), -0.008 * math.sin(a + 1.2)))
    # head carried low and forward, nodding down at each fore touchdown (phases 0.25 and 0.75)
    nod = math.cos(2 * a - math.pi)
    key("neck1", fr, rot=(0.12 + 0.08 * nod, 0.0, 0.025 * math.sin(a + 1.6)))
    key("neck2", fr, rot=(0.02 * nod, 0.0, 0.02 * math.sin(a + 2.0)))
    key("head", fr, rot=(-0.04 * nod, 0.0, 0.015 * math.sin(a + 2.3)))
    for i, amp in enumerate((0.05, 0.09, 0.12, 0.14), 1):
        key(f"tail{i}", fr, rot=(0.0, 0.0, amp * math.sin(a - 0.5 * i)))
    for side in ears:
        key(f"ear_{side}", fr, rot=(0.0, 0.0, 0.04 * math.sin(2 * a + (0 if side == "L" else 1.0))))


# ---- Idle ------------------------------------------------------------------------------------------------------------
def bump(t, at, width):
    """A 0 -> 1 -> 0 pulse centred on `at` (seconds), periodic over the idle loop."""
    period = IDLE_FRAMES / FPS
    d = (t - at + period / 2) % period - period / 2
    return math.exp(-(d / width) ** 2)


new_action("Idle")
for f in range(IDLE_FRAMES + 1):
    t = f / FPS
    fr = f + 1
    period = IDLE_FRAMES / FPS
    br = math.sin(2 * math.pi * t / (period / 2))          # 4 s breaths
    look = math.sin(2 * math.pi * t / period)
    # the right hind rests on its toe for the middle of the loop, hock flexed, then takes the weight back
    rest = smooth01((t - 1.5) / 0.8) * (1 - smooth01((t - 5.8) / 0.8))
    for leg in TOUCHDOWN:
        if leg == "HR":
            place_ctl(leg, fr, 0.06 * rest, 0.025 * rest, -0.45 * rest)
        else:
            key(f"ctl_{leg}", fr, rot=(0, 0, 0), loc=(0, 0, 0))
        key(f"hum_{leg}" if leg[0] == "F" else f"fem_{leg}", fr, rot=(0, 0, 0))
        if leg[0] == "F":
            key(f"scap_{leg}", fr, rot=(0, 0, 0))
    # weight shift from one hind leg to the other and back over the loop
    shift = math.sin(2 * math.pi * t / period + 0.4)
    key("root", fr, loc=(0.02 * shift + 0.015 * rest, 0, -0.006 + 0.006 * br - 0.012 * rest))
    key("pelvis", fr, rot=(0.0, 0.03 * shift - 0.05 * rest, 0.0))
    key("spine1", fr, rot=(0.02 * br, 0.0, 0.0))
    key("spine2", fr, rot=(0.025 * br, 0.0, 0.0))
    # the head: a slow look to one side, a dip to sniff the ground, and a shake against flies
    dip = bump(t, 5.2, 0.7)
    shake = bump(t, 2.3, 0.18) * math.sin(2 * math.pi * 3.0 * t)
    key("neck1", fr, rot=(0.10 + 0.45 * dip, 0.0, 0.10 * look))
    key("neck2", fr, rot=(0.25 * dip - 0.01 * br, 0.04 * shake, 0.06 * look))
    key("head", fr, rot=(0.20 * dip, 0.10 * shake, 0.04 * look + 0.06 * shake))
    # tail: two swishes at flies, otherwise hanging still
    sw = bump(t, 1.3, 0.35) - bump(t, 1.9, 0.35) + 0.8 * bump(t, 6.4, 0.3)
    for i, amp in enumerate((0.10, 0.22, 0.30, 0.36), 1):
        key(f"tail{i}", fr, rot=(0.0, 0.0, amp * sw * (1 if i < 3 else 1.1)))
    for side in ears:
        flick = bump(t, 3.4 if side == "L" else 6.9, 0.08)
        key(f"ear_{side}", fr, rot=(0.25 * flick, 0.0, 0.35 * flick))

# ---- bake each action to plain keys, then drop the helpers -----------------------------------------------------------
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
for name, n in (("Walk", WALK_FRAMES), ("Idle", IDLE_FRAMES)):
    arm.animation_data.action = bpy.data.actions[name]
    sc.frame_start, sc.frame_end = 1, n + 1
    bpy.ops.object.mode_set(mode='POSE')
    for b in arm.pose.bones:
        b.select = True   # Blender 5: selection lives on pose bones
    bpy.ops.nla.bake(frame_start=1, frame_end=n + 1, only_selected=False, visual_keying=True, clear_constraints=False,
                     use_current_action=True, bake_types={'POSE'})
    bpy.ops.object.mode_set(mode='OBJECT')

# ---- check: planted hooves move backward at exactly WALK_SPEED -------------------------------------------------------
def hoof_ground(leg):
    """The toe: the hoof's contact point through the whole stance, including the roll before lift-off."""
    return arm.matrix_world @ arm.pose.bones[f"hoof_{leg}"].tail


arm.animation_data.action = bpy.data.actions["Walk"]
slide = {}
v_frame = WALK_SPEED / FPS
for leg in TOUCHDOWN:
    errs = []
    prev = None
    for f in range(1, WALK_FRAMES + 1):
        sc.frame_set(f)
        p = hoof_ground(leg)
        phase = (f - 1) / WALK_FRAMES
        planted = ((phase - TOUCHDOWN[leg]) % 1.0) < DUTY
        if prev is not None and planted and prev[1]:
            # the planted hoof should move +Y (backward) by v_frame each frame
            d = p - prev[0]
            errs.append(math.hypot(d.x, d.y - v_frame) * FPS)
        prev = (p, planted)
    errs.sort()
    slide[leg] = {"median_mps": round(errs[len(errs) // 2], 3), "max_mps": round(errs[-1], 3)}
print("SLIDE", slide)

for b in arm.pose.bones:
    for c in list(b.constraints):
        b.constraints.remove(c)
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

# ---- export ------------------------------------------------------------------------------------------------------------
for o in sc.objects:
    o.select_set(o in (arm, lod0, lod1))
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_animations=True, export_animation_mode='ACTIONS', export_def_bones=True,
                          export_image_format='JPEG', export_jpeg_quality=88, export_apply=False)
if REPORT:
    with open(REPORT, "w") as fh:
        json.dump({"weights": heat_failed, "slide": slide, "ears": sorted(ears), "walk_speed_mps": WALK_SPEED,
                   "walk_frames": WALK_FRAMES, "idle_frames": IDLE_FRAMES, "fps": FPS,
                   "bones": [n for n in BONES]}, fh, indent=1)
print("DONE")
