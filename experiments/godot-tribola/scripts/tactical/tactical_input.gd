class_name TacticalInput
extends RefCounted
## Translates raw Godot InputEvents into clean tactical selection, order, camera,
## and 3rd-person Viriato commands. Owns pointer drag states (box select, orient drag,
## camera pan/rotate) and targeting mode (Withdraw to position).

signal feedback(text: String, tone: String)
signal toggle_third_person()
signal toggle_help()

var lab: Node   # TacticalCommandLab
var cam: Camera3D
var rig: CameraRig
var selection: UnitSelection
var nav: TacticalNavigation

var third_person_active := false
var retreat_targeting := false
var hovered_group: GroupState = null
var hover_ground = null        # Vector2 or null
var hover_validation := {}     # {valid, reason, point, path}

# Left-button marquee selection vs click
var _left_down := false
var _left_start := Vector2.ZERO
var _left_shift := false
var _marquee_active := false
var marquee_rect := Rect2()

# Right-button order click vs orientation drag vs camera rotate (when 0 selected)
var _right_down := false
var _right_start := Vector2.ZERO
var _right_ground = null       # Vector2 or null
var _right_orient_drag := false
var _right_shift := false
var _right_ctrl := false
var _last_right_click_ms := 0
var _last_right_pos := Vector2.ZERO

# Camera drag
var _cam_drag := ""            # "pan" | "rotate"

# Live preview state exposed to TacticalPresentation
var preview_active := false
var preview_locked := false    # allows scripted tests/tutorials to display a preview without mouse drag
var preview_is_retreat := false
var preview_anchor := Vector2.ZERO
var preview_heading := 0.0
var preview_layouts: Array[Dictionary] = []

func _init(p_lab: Node, p_cam: Camera3D, p_rig: CameraRig, p_sel: UnitSelection, p_nav: TacticalNavigation) -> void:
	lab = p_lab
	cam = p_cam
	rig = p_rig
	selection = p_sel
	nav = p_nav

func reset_transient() -> void:
	_left_down = false
	_marquee_active = false
	_right_down = false
	_right_orient_drag = false
	_cam_drag = ""
	preview_active = false
	preview_layouts.clear()
	retreat_targeting = false

func handle_input(ev: InputEvent, vp: Vector2) -> bool:
	if third_person_active:
		return _handle_third_person_input(ev)
	return _handle_tactical_input(ev, vp)

func _handle_third_person_input(ev: InputEvent) -> bool:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var ke := ev as InputEventKey
		match ke.keycode:
			KEY_V:
				toggle_third_person.emit()
				return true
			KEY_1, KEY_2, KEY_3:
				lab.select_by_key(ke.keycode - KEY_1 + 1, ke.shift_pressed)
				return true
			KEY_4:
				lab.select_all()
				return true
			KEY_0:
				selection.clear()
				feedback.emit("Selection cleared", "muted")
				return true
			KEY_H:
				lab.cmd_hold(ke.ctrl_pressed)
				return true
			KEY_F:
				lab.cmd_follow_viriato(ke.ctrl_pressed)
				return true
			KEY_R:
				lab.cmd_retreat_auto(ke.ctrl_pressed)
				return true
			KEY_X, KEY_BACKSPACE:
				lab.cmd_cancel()
				return true
			KEY_G:
				lab.cmd_toggle_pace()
				return true
			KEY_TAB:
				lab.cmd_cycle_formation()
				return true
			KEY_F1:
				toggle_help.emit()
				return true
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var aim = lab.third_person_aim_point()
			if aim != null:
				lab.cmd_move(aim, lab.viriato_yaw(), false, Input.is_key_pressed(KEY_CTRL))
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			lab.cmd_follow_viriato(Input.is_key_pressed(KEY_CTRL))
			return true
	return false

func _handle_tactical_input(ev: InputEvent, vp: Vector2) -> bool:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var ke := ev as InputEventKey
		match ke.keycode:
			KEY_V:
				reset_transient()
				toggle_third_person.emit()
				return true
			KEY_1, KEY_2, KEY_3:
				lab.select_by_key(ke.keycode - KEY_1 + 1, ke.shift_pressed)
				return true
			KEY_4:
				lab.select_all()
				return true
			KEY_A:
				if ke.ctrl_pressed:
					lab.select_all()
					return true
			KEY_0:
				selection.clear()
				retreat_targeting = false
				feedback.emit("Selection cleared", "muted")
				return true
			KEY_H:
				lab.cmd_hold(ke.ctrl_pressed)
				return true
			KEY_F:
				lab.cmd_follow_viriato(ke.ctrl_pressed)
				return true
			KEY_R:
				if selection.count() == 0:
					feedback.emit("Select a group first (1-3 or click)", "warn")
				elif retreat_targeting:
					retreat_targeting = false
					lab.cmd_retreat_auto(ke.ctrl_pressed)
				else:
					retreat_targeting = true
					feedback.emit("Withdraw: click a rally position (or press R again for fallback)", "info")
				return true
			KEY_X, KEY_BACKSPACE:
				retreat_targeting = false
				lab.cmd_cancel()
				return true
			KEY_G:
				lab.cmd_toggle_pace()
				return true
			KEY_TAB:
				lab.cmd_cycle_formation()
				return true
			KEY_F1:
				toggle_help.emit()
				return true
			KEY_ESCAPE:
				if retreat_targeting:
					retreat_targeting = false
					preview_active = false
					feedback.emit("Withdraw targeting cancelled", "muted")
					return true

	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			rig.zoom(-120.0, mb.position.x, mb.position.y, vp.x, vp.y)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			rig.zoom(120.0, mb.position.x, mb.position.y, vp.x, vp.y)
			return true

		# Middle mouse (or Alt+Left): camera pan
		if mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_ALT)):
			if mb.pressed:
				_cam_drag = "pan"
				rig.grab_start(mb.position.x, mb.position.y, vp.x, vp.y)
			else:
				_cam_drag = ""
				rig.grab_end()
			return true

		# Left mouse button
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if retreat_targeting and selection.count() > 0:
					var gp = rig.pick(mb.position.x, mb.position.y, vp.x, vp.y)
					if gp != null:
						_begin_order_drag(mb.position, gp, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL))
						return true
				_left_down = true
				_left_start = mb.position
				_left_shift = Input.is_key_pressed(KEY_SHIFT)
				_marquee_active = false
				marquee_rect = Rect2(mb.position, Vector2.ZERO)
				return true
			else:
				if retreat_targeting and _right_down:
					_finish_order_drag(mb.position, vp, false)
					return true
				if not _left_down:
					return false
				_left_down = false
				if _marquee_active:
					_marquee_active = false
					var found := UnitSelection.pick_groups_in_rect(marquee_rect, lab.groups, cam)
					if _left_shift:
						selection.select_multiple(found, true)
					elif found.is_empty():
						selection.clear()
					else:
						selection.select_multiple(found, false)
				else:
					var picked := UnitSelection.pick_group_at_screen(mb.position, lab.groups, cam)
					if picked != null:
						if _left_shift:
							selection.toggle(picked)
						else:
							selection.select_single(picked)
					elif not _left_shift:
						selection.clear()
						retreat_targeting = false
				return true

		# Right mouse button: Order + Drag Orientation (when groups selected) OR Camera Rotate (when none selected / Alt held)
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if selection.count() == 0 or Input.is_key_pressed(KEY_ALT):
					_cam_drag = "rotate"
					return true
				var gp = rig.pick(mb.position.x, mb.position.y, vp.x, vp.y)
				if gp == null:
					feedback.emit("Cannot place order on sky", "warn")
					return true
				_begin_order_drag(mb.position, gp, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL))
				return true
			else:
				if _cam_drag == "rotate":
					_cam_drag = ""
					return true
				if _right_down:
					_finish_order_drag(mb.position, vp, true)
					return true

	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _cam_drag == "pan":
			rig.grab_move(mm.position.x, mm.position.y, vp.x, vp.y)
			return true
		if _cam_drag == "rotate":
			rig.turn(-mm.relative.x * 0.006, mm.relative.y * 0.004)
			return true
		if _left_down:
			if not _marquee_active and mm.position.distance_to(_left_start) > 10.0:
				_marquee_active = true
			if _marquee_active:
				marquee_rect = Rect2(_left_start, mm.position - _left_start)
				return true
		if _right_down:
			_update_order_drag(mm.position, vp)
			return true

	return false

func _begin_order_drag(mp: Vector2, ground_pt: Vector2, shift: bool, ctrl: bool) -> void:
	_right_down = true
	_right_start = mp
	_right_ground = ground_pt
	_right_orient_drag = false
	_right_shift = shift
	_right_ctrl = ctrl
	_update_preview(ground_pt, NAN)

func _update_order_drag(mp: Vector2, vp: Vector2) -> void:
	if _right_ground == null:
		return
	var anchor: Vector2 = _right_ground
	var heading := NAN
	if mp.distance_to(_right_start) >= 16.0:
		_right_orient_drag = true
		var drag_pt = rig.pick(mp.x, mp.y, vp.x, vp.y)
		if drag_pt != null and drag_pt.distance_to(anchor) > 0.6:
			var dv: Vector2 = drag_pt - anchor
			heading = atan2(dv.x, dv.y)
	_update_preview(anchor, heading)

func _finish_order_drag(mp: Vector2, vp: Vector2, allow_double_run: bool) -> void:
	_right_down = false
	preview_active = false
	if _right_ground == null:
		return
	var anchor: Vector2 = _right_ground
	var heading := NAN
	if _right_orient_drag:
		var drag_pt = rig.pick(mp.x, mp.y, vp.x, vp.y)
		if drag_pt != null and drag_pt.distance_to(anchor) > 0.6:
			var dv: Vector2 = drag_pt - anchor
			heading = atan2(dv.x, dv.y)
	var now_ms := Time.get_ticks_msec()
	var double_click := allow_double_run and not _right_orient_drag and (now_ms - _last_right_click_ms) < 360 and mp.distance_to(_last_right_pos) < 18.0
	_last_right_click_ms = now_ms
	_last_right_pos = mp
	var force_run := _right_shift or double_click
	if retreat_targeting:
		retreat_targeting = false
		lab.cmd_retreat_to(anchor, heading, _right_ctrl)
	else:
		lab.cmd_move(anchor, heading, force_run, _right_ctrl)

func update_hover(mp: Vector2, vp: Vector2) -> void:
	if third_person_active:
		hovered_group = null
		hover_ground = null
		hover_validation = {}
		if not preview_locked:
			preview_active = false
		return
	var pointer_in_play := mp.x > 6.0 and mp.y > 6.0 and mp.x < vp.x - 6.0 and mp.y < vp.y - 132.0
	hovered_group = null if (_marquee_active or _right_down or not pointer_in_play) else UnitSelection.pick_group_at_screen(mp, lab.groups, cam, 34.0)
	hover_ground = rig.pick(mp.x, mp.y, vp.x, vp.y) if pointer_in_play else null
	if not _right_down and not preview_locked and selection.count() > 0 and hover_ground != null:
		var ref_g := selection.primary()
		hover_validation = nav.validate_destination(ref_g.centroid(), hover_ground)
		if retreat_targeting:
			_update_preview(hover_ground, NAN)
		else:
			preview_active = false
	else:
		hover_validation = {}
		if not _right_down and not preview_locked:
			preview_active = false

func _update_preview(anchor: Vector2, explicit_heading: float) -> void:
	var sel := selection.get_selected()
	if sel.is_empty():
		preview_active = false
		preview_layouts.clear()
		return
	var h := explicit_heading
	if is_nan(h):
		var c := Vector2.ZERO
		for g in sel:
			c += g.centroid()
		c /= float(sel.size())
		var dv := anchor - c
		h = atan2(dv.x, dv.y) if dv.length() > 0.5 else sel[0].heading
	preview_active = true
	preview_is_retreat = retreat_targeting
	preview_anchor = anchor
	preview_heading = h
	preview_layouts = FormationController.layout_multi_group(sel, anchor, h, nav)

func is_marquee_active() -> bool:
	return _marquee_active
