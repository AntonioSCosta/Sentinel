class_name TacticalCommandLab
extends Node3D
## Coordinator for SENTINEL — Tactical Command Lab V1.
## Reuses Tribola's terrain, vegetation, atmosphere, NavGrid, CameraRig, ThirdPerson, and Troops.
## Spawns Viriato (controllable in 3rd-person) and three Lusitanian groups of 5 fighters each.
## Wires TacticalInput -> UnitSelection -> GroupState + OrderQueue -> FormationController -> TacticalNavigation -> TacticalPresentation.

class ViriatoLabController extends RefCounted:
	var unit: TacticalUnit
	var move := Vector2.ZERO
	var run := false
	var aim_yaw := PI

	func attach(u: Node3D) -> void:
		unit = u as TacticalUnit
		if unit != null:
			aim_yaw = unit.yaw

	func detach() -> void:
		if unit != null:
			unit.has_goal = false
			unit.running = false
			unit.hold_mode = true
		unit = null

	func tick(_dt: float) -> void:
		if unit == null:
			return
		if move.length() > 0.1:
			var target := unit.p2() + move.normalized() * 6.0
			unit.set_tactical_goal(target, aim_yaw, run, false)
		else:
			unit.has_goal = false
			unit.running = false
			unit.hold_mode = true
			unit.hold_heading = aim_yaw

var valley: Valley
var terrain: Terrain
var navgrid: NavGrid
var tactical_nav: TacticalNavigation
var troops: Troops
var cam: Camera3D
var rig: CameraRig
var tp: ThirdPerson
var visual_adapter: TacticalTypes.CharacterVisualAdapter

var selection := UnitSelection.new()
var input_ctrl: TacticalInput
var presentation: TacticalPresentation

var groups: Array[GroupState] = []
var all_units: Array[TacticalUnit] = []
var viriato: TacticalUnit
var viriato_ctrl := ViriatoLabController.new()

var sim_time := 0.0
var _acc := 0.0
const FIXED_STEP := 1.0 / 60.0
var _paused := false
var _headless_scripted := false

func setup(p_valley: Valley, p_terrain: Terrain, p_blockers: Array, p_troops: Troops, p_cam: Camera3D, p_rig: CameraRig, p_tp: ThirdPerson) -> void:
	valley = p_valley
	terrain = p_terrain
	troops = p_troops
	cam = p_cam
	rig = p_rig
	tp = p_tp
	visual_adapter = TacticalUnit.TroopsVisualAdapter.new(troops)

	navgrid = NavGrid.new(valley, terrain, p_blockers)
	navgrid.compute_reach([
		Vector2(10.0, valley.road_z(10.0)),
		Vector2(Valley.GORGE_X, valley.road_z(Valley.GORGE_X)),
		Vector2(200.0, valley.road_z(200.0)),
	])
	tactical_nav = TacticalNavigation.new(navgrid, valley, terrain)

	input_ctrl = TacticalInput.new(self, cam, rig, selection, tactical_nav)
	presentation = TacticalPresentation.new()
	add_child(presentation)
	presentation.setup(self, self, terrain, cam)

	input_ctrl.feedback.connect(func(txt: String, tone: String): presentation.show_toast(txt, tone))
	input_ctrl.toggle_third_person.connect(toggle_camera_mode)
	input_ctrl.toggle_help.connect(func(): presentation.toggle_help())
	selection.selection_changed.connect(_on_selection_changed)

	start_new()

func start_new() -> void:
	if tp.active:
		tp.exit(cam)
	input_ctrl.third_person_active = false
	input_ctrl.reset_transient()
	selection.clear()

	for u in all_units:
		if is_instance_valid(u):
			u.queue_free()
	all_units.clear()
	groups.clear()
	sim_time = 0.0
	_acc = 0.0

	_spawn_viriato_and_groups()
	# Start with Wolves selected for immediate responsiveness
	selection.select_single(groups[0])
	frame_overview()

func frame_overview() -> void:
	var g := Valley.GORGE_X
	rig.frame(g + 2.0, valley.road_z(g) + 3.0, 44.0, 0.32, 0.55)
	cam.global_position = rig.position()
	cam.look_at(rig.target(), Vector3.UP)

func _spawn_viriato_and_groups() -> void:
	var g := Valley.GORGE_X
	var v_pos := tactical_nav.project_passable(Vector2(g, valley.road_z(g) + 2.5), Vector2(g, valley.road_z(g) + 2.5))

	viriato = TacticalUnit.new()
	viriato.name = "Viriato"
	add_child(viriato)
	viriato.setup(0, 0, "chefe", 0, visual_adapter, terrain, tactical_nav, troops, true)
	viriato.place_at(v_pos, PI * 0.90)
	all_units.append(viriato)

	# Three Lusitanian groups, five fighters each, clearly visible on open sunlit valley ground
	var defs := [
		{
			"id": 1, "key": 1, "name": "Wolves", "role": "Close Warriors",
			"anchor": Vector2(g - 11.0, valley.road_z(g - 11.0) + 1.5),
			"heading": PI * 0.88,
			"archetypes": ["lanceiro", "espadeiro", "guerreiro", "lanceiro", "espadeiro"],
		},
		{
			"id": 2, "key": 2, "name": "Bears", "role": "Heavy Warriors",
			"anchor": Vector2(g + 2.0, valley.road_z(g + 2.0) + 6.5),
			"heading": PI * 0.92,
			"archetypes": ["guerreiro", "lanceiro", "guerreiro", "espadeiro", "lanceiro"],
		},
		{
			"id": 3, "key": 3, "name": "Slingers", "role": "Skirmishers",
			"anchor": Vector2(g + 13.0, valley.road_z(g + 13.0) + 2.0),
			"heading": PI * 0.95,
			"archetypes": ["fundeiro", "fundeiro", "fundeiro", "fundeiro", "fundeiro"],
		},
	]

	var uid := 1
	for d in defs:
		var gs := GroupState.new()
		gs.id = d["id"]
		gs.key = d["key"]
		gs.name = d["name"]
		gs.role_tag = d["role"]
		gs.leader_pos = tactical_nav.project_passable(d["anchor"], v_pos)
		gs.heading = d["heading"]
		gs.target_heading = d["heading"]
		gs.start_count = 5

		var slots := FormationController.compute_slots(5, gs.leader_pos, gs.heading, gs.formation, 8.0, tactical_nav)
		var archs: Array = d["archetypes"]
		for i in 5:
			var u := TacticalUnit.new()
			u.name = "%s_%d" % [gs.name, i + 1]
			add_child(u)
			u.setup(uid, i, archs[i], uid, visual_adapter, terrain, tactical_nav, troops, false)
			u.group = gs
			u.place_at(slots[i], gs.heading)
			gs.members.append(u)
			all_units.append(u)
			uid += 1
		groups.append(gs)

func set_paused(p: bool) -> void:
	_paused = p
	if presentation != null:
		presentation.paused = p
	if input_ctrl != null and input_ctrl.third_person_active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED

func set_hud_visible(v: bool) -> void:
	if presentation != null:
		presentation.visible = v
	if not v and all_units.size() > 0:
		for u in all_units:
			u.set_ring_state(false, false)

func _on_selection_changed(_sel: Array) -> void:
	_refresh_rings()

func _refresh_rings() -> void:
	var third := input_ctrl != null and input_ctrl.third_person_active
	var hov := input_ctrl.hovered_group if input_ctrl != null else null
	for u in all_units:
		if u.is_hero:
			u.set_ring_state(not third, false)
		else:
			var show: bool = not third and (u.group.selected or u.group == hov)
			u.set_ring_state(show, u.group == hov and not u.group.selected)

# ─────────── Player & programmatic command API ───────────

func select_by_key(k: int, additive := false) -> void:
	for g in groups:
		if g.key == k:
			if additive:
				selection.toggle(g)
			else:
				selection.select_single(g)
			return

func select_all() -> void:
	selection.select_all(groups)
	presentation.show_toast("All 3 groups selected (15 fighters)", "info", 2.0)

func cmd_move(anchor: Vector2, explicit_heading := NAN, force_run := false, queue := false) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first (1-3 or click)", "warn")
		return
	var h := explicit_heading
	if is_nan(h):
		var c := Vector2.ZERO
		for g in sel:
			c += g.centroid()
		c /= float(sel.size())
		var dv := anchor - c
		h = atan2(dv.x, dv.y) if dv.length() > 0.5 else sel[0].heading

	var layouts := FormationController.layout_multi_group(sel, anchor, h, tactical_nav)
	var accepted := PackedStringArray()
	var rejected_reason := ""
	for lay in layouts:
		var g: GroupState = lay["group"]
		if not g.can_accept_order(TacticalTypes.OrderType.MOVE):
			continue
		if not lay["valid"]:
			if rejected_reason == "":
				rejected_reason = str(lay["reason"])
			continue
		var run := g.gait_run or force_run
		var ord := g.order_queue.make_order(TacticalTypes.OrderType.MOVE, lay["anchor"], h, run, g.formation, "Run" if run else "Move")
		if queue:
			g.order_queue.enqueue(ord)
			if g.phase == TacticalTypes.GroupPhase.IDLE_HOLD and g.order_queue.current().get("id", 0) == ord["id"]:
				_activate_move_order(g, lay["anchor"], lay["path"], h, false)
		else:
			g.order_queue.issue_immediate(ord)
			_activate_move_order(g, lay["anchor"], lay["path"], h, false)
		accepted.append(g.name)

	if accepted.is_empty():
		presentation.show_toast("Inaccessible position: %s" % (rejected_reason if rejected_reason != "" else "blocked"), "warn", 3.0)
	elif rejected_reason != "":
		presentation.show_toast("%s moving (%s blocked for another)" % [", ".join(accepted), rejected_reason], "info", 2.8)
	else:
		var verb := "Queued move" if queue else ("Running to position" if force_run else "Moving to position")
		presentation.show_toast("%s: %s" % [", ".join(accepted), verb], "ok", 2.2)

func _activate_move_order(g: GroupState, dest: Vector2, path: PackedVector2Array, h: float, is_retreat: bool) -> void:
	g.leader_pos = g.centroid()
	g.destination = dest
	g.has_destination = true
	g.target_heading = h
	g.explicit_heading = true
	g.set_path(path)
	g.phase = TacticalTypes.GroupPhase.RETREATING if is_retreat else TacticalTypes.GroupPhase.MOVING

func cmd_hold(queue := false) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first", "warn")
		return
	var names := PackedStringArray()
	for g in sel:
		if not g.can_accept_order(TacticalTypes.OrderType.HOLD):
			continue
		var ord := g.order_queue.make_order(TacticalTypes.OrderType.HOLD, g.centroid(), g.heading, false, g.formation, "Hold Position")
		if queue:
			g.order_queue.enqueue(ord)
		else:
			g.order_queue.issue_immediate(ord)
			g.leader_pos = g.centroid()
			g.has_destination = false
			g.path = PackedVector2Array()
			g.path_index = 0
			g.target_heading = g.heading
			g.phase = TacticalTypes.GroupPhase.IDLE_HOLD
		names.append(g.name)
	presentation.show_toast("%s: Hold position" % ", ".join(names), "info", 2.2)

func cmd_follow_viriato(queue := false) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first", "warn")
		return
	var names := PackedStringArray()
	for g in sel:
		if not g.can_accept_order(TacticalTypes.OrderType.FOLLOW):
			continue
		var ord := g.order_queue.make_order(TacticalTypes.OrderType.FOLLOW, Vector2.ZERO, NAN, false, TacticalTypes.FormationType.ESCORT, "Follow Viriato")
		if queue:
			g.order_queue.enqueue(ord)
			if g.phase == TacticalTypes.GroupPhase.IDLE_HOLD:
				g.phase = TacticalTypes.GroupPhase.FOLLOWING
		else:
			g.order_queue.issue_immediate(ord)
			g.has_destination = false
			g.path = PackedVector2Array()
			g.path_index = 0
			g.phase = TacticalTypes.GroupPhase.FOLLOWING
		names.append(g.name)
	presentation.show_toast("%s: Following Viriato" % ", ".join(names), "ok", 2.4)

func cmd_retreat_to(anchor: Vector2, explicit_heading := NAN, queue := false) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first", "warn")
		return
	var h := explicit_heading
	if is_nan(h):
		var c := Vector2.ZERO
		for g in sel:
			c += g.centroid()
		c /= float(sel.size())
		# Face back toward where the group came from (defensive withdrawal posture)
		var dv := c - anchor
		h = atan2(dv.x, dv.y) if dv.length() > 0.5 else sel[0].heading

	var layouts := FormationController.layout_multi_group(sel, anchor, h, tactical_nav)
	var accepted := PackedStringArray()
	var rejected := ""
	for lay in layouts:
		var g: GroupState = lay["group"]
		if not g.can_accept_order(TacticalTypes.OrderType.RETREAT):
			continue
		if not lay["valid"]:
			if rejected == "":
				rejected = str(lay["reason"])
			continue
		var ord := g.order_queue.make_order(TacticalTypes.OrderType.RETREAT, lay["anchor"], h, true, TacticalTypes.FormationType.COLUMN, "Withdraw")
		if queue:
			g.order_queue.enqueue(ord)
			if g.phase == TacticalTypes.GroupPhase.IDLE_HOLD:
				_activate_move_order(g, lay["anchor"], lay["path"], h, true)
		else:
			g.order_queue.issue_immediate(ord)
			_activate_move_order(g, lay["anchor"], lay["path"], h, true)
		accepted.append(g.name)

	if accepted.is_empty():
		presentation.show_toast("Withdrawal blocked: %s" % (rejected if rejected != "" else "inaccessible"), "warn", 3.0)
	else:
		presentation.show_toast("%s: Withdrawing to rally position" % ", ".join(accepted), "info", 2.5)

func cmd_retreat_auto(queue := false) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first", "warn")
		return
	var c := Vector2.ZERO
	for g in sel:
		c += g.centroid()
	c /= float(sel.size())
	var rally := tactical_nav.safe_retreat_point(c, viriato.p2() if viriato != null else Vector2.ZERO)
	cmd_retreat_to(rally, NAN, queue)

func cmd_cancel() -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		presentation.show_toast("Select a group first", "warn")
		return
	var names := PackedStringArray()
	for g in sel:
		g.order_queue.cancel_all()
		g.leader_pos = g.centroid()
		g.has_destination = false
		g.path = PackedVector2Array()
		g.path_index = 0
		g.target_heading = g.heading
		g.phase = TacticalTypes.GroupPhase.IDLE_HOLD
		names.append(g.name)
	presentation.show_toast("%s: Orders cancelled" % ", ".join(names), "muted", 2.2)

func cmd_toggle_pace() -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		return
	var any_walk := false
	for g in sel:
		if not g.gait_run:
			any_walk = true
	for g in sel:
		g.gait_run = any_walk
	presentation.show_toast("Pace set to %s" % ("RUN" if any_walk else "WALK"), "info", 1.8)

func cmd_cycle_formation() -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		return
	var next_f := (sel[0].formation + 1) % 3   # LINE -> WEDGE -> COLUMN
	var names := ["Line", "Wedge", "Column"]
	for g in sel:
		g.formation = next_f
		if g.phase == TacticalTypes.GroupPhase.IDLE_HOLD:
			g.phase = TacticalTypes.GroupPhase.REORGANIZING
			g.reorg_timer = 0.0
	presentation.show_toast("Formation: %s" % names[next_f], "info", 1.8)

# ─────────── Camera Mode Switching ───────────

func toggle_camera_mode() -> void:
	if input_ctrl.third_person_active:
		leave_third_person()
	else:
		enter_third_person()

func enter_third_person() -> void:
	if viriato == null or input_ctrl.third_person_active:
		return
	input_ctrl.reset_transient()
	input_ctrl.third_person_active = true
	tp.enter_unit(viriato, cam, viriato_ctrl)
	_refresh_rings()
	presentation.show_toast("Viriato: direct control (V to return to tactical camera)", "ok", 3.0)

func leave_third_person() -> void:
	if not input_ctrl.third_person_active:
		return
	input_ctrl.third_person_active = false
	var exit_yaw := tp.yaw
	tp.exit(cam)
	if viriato != null:
		rig.frame(viriato.position.x, viriato.position.z, 46.0, exit_yaw + PI, 0.58)
		cam.global_position = rig.position()
		cam.look_at(rig.target(), Vector3.UP)
	_refresh_rings()
	presentation.show_toast("Tactical command view", "info", 2.0)

func viriato_yaw() -> float:
	return tp.yaw if input_ctrl.third_person_active else (viriato.yaw if viriato != null else PI)

## Ground point under Viriato's center aim ray in 3rd person, up to 120 m.
func third_person_aim_point():
	var o := cam.global_position
	var d := -cam.global_transform.basis.z
	for i in range(4, 240):
		var q := o + d * (0.5 * float(i))
		if q.y <= terrain.height_at(q.x, q.z):
			return Vector2(q.x, q.z)
	return null

# ─────────── Simulation & Frame Loop ───────────

func handle_input(ev: InputEvent) -> bool:
	if _paused:
		return false
	var vp := get_viewport().get_visible_rect().size
	return input_ctrl.handle_input(ev, vp)

func step_frame(dt: float, mv: Vector2, rot: float, tilt: float, fast: bool, w_k: bool, s_k: bool, a_k: bool, d_k: bool) -> void:
	if _paused:
		return
	if input_ctrl.third_person_active and tp.active:
		tp.update(dt, cam, w_k, s_k, a_k, d_k, fast)
	else:
		rig.update(dt, mv, rot, tilt, fast)
		cam.global_position = rig.position()
		var t := rig.target()
		if cam.global_position.distance_to(t) > 0.01:
			cam.look_at(t, Vector3.UP)

	_acc = minf(_acc + dt, FIXED_STEP * 18.0)
	while _acc >= FIXED_STEP:
		_acc -= FIXED_STEP
		_step_sim(FIXED_STEP)

	var vp := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	input_ctrl.update_hover(mp, vp)
	_refresh_rings()
	presentation.refresh(dt, groups, selection, input_ctrl, viriato, sim_time)

func _step_sim(dt: float) -> void:
	sim_time += dt
	if input_ctrl.third_person_active:
		viriato_ctrl.tick(dt)
	elif viriato != null:
		viriato.has_goal = false
		viriato.running = false
		viriato.hold_mode = true

	# Count groups currently following Viriato for non-overlapping escort flanks
	var followers: Array[GroupState] = []
	for g in groups:
		if g.phase == TacticalTypes.GroupPhase.FOLLOWING:
			followers.append(g)

	var v_pos := viriato.p2() if viriato != null else Vector2(Valley.GORGE_X, Valley.H * 0.5)
	var v_yaw := viriato_yaw()

	for g in groups:
		var f_idx := followers.find(g)
		FormationController.step_group(g, dt, tactical_nav, v_pos, v_yaw, maxi(f_idx, 0), followers.size())

	var all_pos := []
	for u in all_units:
		all_pos.append(u.p2())
	for i in all_units.size():
		all_units[i].tick(dt, all_pos, i)
