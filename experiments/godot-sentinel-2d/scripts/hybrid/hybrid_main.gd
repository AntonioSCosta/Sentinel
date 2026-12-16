class_name HybridMain
extends Node2D
## SENTINEL — Multi-Scenario Hybrid Action & Tactical Combat Entry Scene.
## Supports both O Vau (native regression map) and Mountain Pass (imported via ScenarioMapLoader)
## through `HybridSim.start_encounter(data)`, preserving the clean visual presentation from 070cb95.

const WOLF_SHADER := preload("res://scripts/hybrid/wolf_atmosphere.gdshader")
const MOOD_NAMES := ["Mist", "Rain", "Night"]

const SFX_FILES := {
	"clash": "res://assets/audio/clash.wav",
	"crit_cleave": "res://assets/audio/crit_cleave.wav",
	"disengage": "res://assets/audio/disengage.wav",
	"horn": "res://assets/audio/horn.wav",
	"invalid": "res://assets/audio/invalid.wav",
	"kill_drop": "res://assets/audio/kill_drop.wav",
	"loot": "res://assets/audio/loot.wav",
	"order": "res://assets/audio/order.wav",
	"order_done": "res://assets/audio/order_done.wav",
	"rally": "res://assets/audio/rally.wav",
	"rout": "res://assets/audio/rout.wav",
	"shield_block": "res://assets/audio/shield_block.wav",
	"sling": "res://assets/audio/sling.wav",
	"trap_snap": "res://assets/audio/trap_snap.wav",
}

## Campaign integration border (V0.6/V0.7 contract): set `campaign_request` and `campaign_rules` before adding
## HybridMain to the scene tree. `encounter_finished` carries canonical `sentinel.encounter.result` v1 once.
signal encounter_finished(result: Dictionary)
signal encounter_failed(reasons: Array)
signal returned()

var campaign_request: Dictionary = {}
var campaign_rules: Dictionary = {}
var _campaign_seed := 0
var _campaign_finished_sent := false

var map: EaglesRoadMap
var nav: Nav2D
var sim: HybridSim
var map_renderer: MapRenderer2D
var battle_renderer: HybridRenderer
var cam: TacticalCamera2D
var hud: HybridHud

var current_scenario_id := "o-vau"
var current_encounter := {}

var _atmo_layer: CanvasLayer
var _atmo_mat: ShaderMaterial
var _atmo_t := 0.0
var _hurt_v := 0.0
var _pause_v := 0.0
var _sky_idx := 0

var _sfx_streams := {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var _sfx_last_ms := {}

var _started := false
var _paused := false
var _acc := 0.0
var _hitstop_t := 0.0

var _lmb_down := false
var _lmb_start := Vector2.ZERO
var _rmb_down := false
var _rmb_start := Vector2.ZERO

func _ready() -> void:
	cam = TacticalCamera2D.new()
	cam.name = "TacticalCamera2D"
	add_child(cam)

	_build_wolf_atmosphere()

	hud = HybridHud.new()
	hud.name = "HybridHud"
	add_child(hud)
	hud.scenario_chosen.connect(_on_scenario_preview_selected)
	hud.mode_chosen.connect(_start_battle)
	hud.mode_switched.connect(_switch_mode_live)
	hud.pause_toggled.connect(_toggle_pause)
	hud.sky_cycled.connect(_cycle_sky)
	hud.squad_clicked.connect(_on_squad_btn)
	hud.quick_order_clicked.connect(_on_quick_order)
	hud.replay_requested.connect(_start_battle)
	hud.scenario_switch_requested.connect(_open_scenario_picker)
	hud.quit_requested.connect(func():
		if campaign_request.is_empty():
			get_tree().quit()
		else:
			if not _campaign_finished_sent and sim != null:
				_campaign_finished_sent = true
				encounter_finished.emit(HybridEncounterAdapter.to_campaign_result(sim, campaign_request, campaign_rules))
			returned.emit())

	_init_audio()

	if not campaign_request.is_empty():
		_load_campaign_encounter()
		return

	# Check optional CLI scenario & mode overrides (`--scenario=duel|skirmish|o-vau|mountain-pass`, `--mode=a|b`)
	var cli_sc := "o-vau"
	var cli_mode := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			cli_sc = arg.substr("--scenario=".length()).strip_edges()
		elif arg.begins_with("--mode="):
			cli_mode = arg.substr("--mode=".length()).strip_edges().to_lower()

	load_scenario(cli_sc)
	hud.set_sky_name(MOOD_NAMES[_sky_idx])
	if cli_mode == "a":
		_start_battle(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	elif cli_mode == "b":
		_start_battle(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	else:
		hud.show_start_picker()

func _load_campaign_encounter() -> void:
	_teardown_world()
	_campaign_finished_sent = false
	map = EaglesRoadMap.new()
	var adapted := HybridEncounterAdapter.from_campaign_request(campaign_request, campaign_rules, map)
	if not bool(adapted.get("ok", false)):
		push_error("HybridMain refused campaign request: %s" % str(adapted.get("errors", [])))
		encounter_failed.emit.call_deferred(adapted.get("errors", ["invalid_request"]))
		return
	current_encounter = adapted["encounter"]
	current_scenario_id = str(adapted.get("battlefield_id", "o_vau"))
	_campaign_seed = int(campaign_request.get("seed", 147))
	var sky_v := int(adapted.get("sky", VauArt.SKY_DAY))
	_sky_idx = 2 if sky_v == VauArt.SKY_NIGHT else (1 if sky_v == VauArt.SKY_RAIN else 0)
	_atmo_mat.set_shader_parameter("mood", _sky_idx)
	hud.set_sky_name(MOOD_NAMES[_sky_idx])

	nav = Nav2D.new(map)
	sim = HybridSim.new(map, nav)
	sim.sfx_requested.connect(_on_sfx)
	sim.fx_requested.connect(_on_fx)
	sim.order_issued.connect(_on_order_issued)
	sim.battle_ended.connect(_on_battle_ended)

	map_renderer = MapRenderer2D.new()
	map_renderer.name = "MapRenderer2D"
	add_child(map_renderer)
	move_child(map_renderer, 0)
	map_renderer.setup(map)
	map_renderer.set_sky(_sky_idx)

	battle_renderer = HybridRenderer.new()
	battle_renderer.name = "HybridRenderer"
	add_child(battle_renderer)
	move_child(battle_renderer, 1)

	var vres := sim.start_encounter(current_encounter, HybridSim.ControlMode.MODE_B_HYBRID, _campaign_seed)
	if not bool(vres.get("ok", false)):
		push_error("HybridMain encounter validation failed: %s" % str(vres.get("errors", [])))
		encounter_failed.emit.call_deferred(vres.get("errors", ["validation_failed"]))
		return
	battle_renderer.setup(sim, map_renderer)
	var focus: Vector2 = current_encounter.get("camera_focus", sim.hero.pos)
	cam.frame(focus, float(current_encounter.get("camera_zoom", 2.05)))
	hud.sync(sim)
	hud.show_start_picker()

## Loads `"duel"`, `"skirmish"`, `"o-vau"`, or `"mountain-pass"` and rebuilds map/sim/renderer cleanly.
func load_scenario(scenario_id: String, p_mode := HybridSim.ControlMode.MODE_B_HYBRID, p_seed := 147) -> bool:
	current_scenario_id = scenario_id if scenario_id in ["duel", "skirmish", "o-vau", "mountain-pass"] else "o-vau"
	_teardown_world()

	map = EaglesRoadMap.new()
	if current_scenario_id == "mountain-pass":
		var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
		if not bool(loaded.get("ok", false)):
			push_error("Failed to load Mountain Pass: %s" % str(loaded.get("errors", [])))
			return false
		current_encounter = loaded["encounter"]
	elif current_scenario_id == "duel":
		current_encounter = HybridEncounterAdapter.duel_encounter(map)
	elif current_scenario_id == "skirmish":
		current_encounter = HybridEncounterAdapter.small_skirmish_encounter(map)
	else:
		current_encounter = HybridEncounterAdapter.o_vau_encounter(map)

	nav = Nav2D.new(map)
	sim = HybridSim.new(map, nav)
	sim.sfx_requested.connect(_on_sfx)
	sim.fx_requested.connect(_on_fx)
	sim.order_issued.connect(_on_order_issued)
	sim.battle_ended.connect(_on_battle_ended)

	map_renderer = MapRenderer2D.new()
	map_renderer.name = "MapRenderer2D"
	add_child(map_renderer)
	move_child(map_renderer, 0)
	map_renderer.setup(map)
	map_renderer.set_sky(_sky_idx)

	battle_renderer = HybridRenderer.new()
	battle_renderer.name = "HybridRenderer"
	add_child(battle_renderer)
	move_child(battle_renderer, 1)

	var res := sim.start_encounter(current_encounter, p_mode, p_seed)
	if not bool(res.get("ok", false)):
		push_error("Encounter validation failed for %s: %s" % [current_scenario_id, str(res.get("errors", []))])
		return false

	battle_renderer.setup(sim, map_renderer)
	var focus: Vector2 = current_encounter.get("camera_focus", sim.hero.pos)
	var zoom_v := float(current_encounter.get("camera_zoom", 2.05))
	cam.frame(focus, zoom_v)
	hud.set_selected_scenario(current_scenario_id)
	hud.sync(sim)
	return true

func _teardown_world() -> void:
	if sim != null:
		sim.dispose()
		sim = null
	if is_instance_valid(battle_renderer):
		battle_renderer.queue_free()
		battle_renderer = null
	if is_instance_valid(map_renderer):
		map_renderer.queue_free()
		map_renderer = null

func _on_scenario_preview_selected(sc_id: String) -> void:
	load_scenario(sc_id)

func _open_scenario_picker() -> void:
	_started = false
	_paused = false
	hud.set_paused_ui(false)
	hud.show_start_picker()

func _build_wolf_atmosphere() -> void:
	_atmo_layer = CanvasLayer.new()
	_atmo_layer.name = "WolfAtmosphere"
	_atmo_layer.layer = 5
	add_child(_atmo_layer)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmo_mat = ShaderMaterial.new()
	_atmo_mat.shader = WOLF_SHADER
	_atmo_mat.set_shader_parameter("mood", 0)
	_atmo_mat.set_shader_parameter("time", 0.0)
	_atmo_mat.set_shader_parameter("hurt", 0.0)
	_atmo_mat.set_shader_parameter("paused", 0.0)
	rect.material = _atmo_mat
	_atmo_layer.add_child(rect)

func _init_audio() -> void:
	for k in SFX_FILES:
		var st := load(SFX_FILES[k])
		if st != null:
			_sfx_streams[k] = st
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.5
		add_child(p)
		_sfx_players.append(p)

func _exit_tree() -> void:
	if sim != null:
		sim.dispose()

func start_skirmish_mode(p_mode: int, p_seed := 147, scenario_id := "") -> void:
	if not scenario_id.is_empty() and scenario_id != current_scenario_id:
		load_scenario(scenario_id, p_mode, p_seed)
	_start_battle(p_mode, p_seed)

func _start_battle(p_mode: int, p_seed := 147) -> void:
	if _campaign_seed > 0:
		p_seed = _campaign_seed
	_started = true
	_paused = false
	_acc = 0.0
	_hitstop_t = 0.0
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())

	sim.start_encounter(current_encounter, p_mode, p_seed)
	battle_renderer.rebuild_world_nodes()
	hud.hide_start_picker()
	hud.set_paused_ui(false)
	hud.sync(sim)

	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null:
		cam.frame(sim.hero.pos + Vector2(36, 8), 2.55)
	else:
		var focus: Vector2 = current_encounter.get("camera_focus", sim.hero.pos)
		cam.frame(focus, float(current_encounter.get("camera_zoom", 2.0)))

func _switch_mode_live(p_mode: int) -> void:
	if not _started: return
	if sim.control_mode == p_mode: return
	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID and (sim.hero == null or not sim.hero.alive):
		_on_sfx("invalid", Vector2.ZERO)
		return
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())
	sim.set_control_mode(p_mode)
	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID:
		cam.goal_zoom = 2.55
		cam.goal_pos = sim.hero.pos
	else:
		cam.goal_zoom = 2.0
	_on_sfx("order", sim.hero.pos if sim.hero != null else Vector2.ZERO)
	hud.sync(sim)

func _toggle_pause() -> void:
	if not _started or sim.ended: return
	_paused = not _paused
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())
	hud.set_paused_ui(_paused)
	_on_sfx("order", sim.hero.pos if sim.hero != null else Vector2.ZERO)

func _cycle_sky() -> void:
	_sky_idx = (_sky_idx + 1) % 3
	if map_renderer != null:
		map_renderer.set_sky(_sky_idx)
	_atmo_mat.set_shader_parameter("mood", _sky_idx)
	hud.set_sky_name(MOOD_NAMES[_sky_idx])

func _is_direct_active() -> bool:
	return _started and not _paused and not sim.ended and not hud.is_overlay_open() and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null and sim.hero.alive and not sim.hero.extracted

func _is_tactical_mouse_active() -> bool:
	return _started and not sim.ended and not hud.is_overlay_open() and (sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL or _paused)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var kc := (ev as InputEventKey).keycode
		if kc == KEY_F1:
			hud.toggle_help()
			return
		if kc == KEY_ESCAPE:
			hud.close_help()
			return
		if not _started or hud.is_overlay_open():
			return
		if kc == KEY_SPACE:
			_toggle_pause()
			return
		if kc == KEY_N:
			_cycle_sky()
			return
		if kc == KEY_M:
			var nxt := HybridSim.ControlMode.MODE_A_TACTICAL if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID else HybridSim.ControlMode.MODE_B_HYBRID
			_switch_mode_live(nxt)
			return

		var additive := Input.is_key_pressed(KEY_SHIFT)
		if kc == KEY_1: sim.select_squad_key(1, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_2: sim.select_squad_key(2, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_3: sim.select_squad_key(3, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_4: sim.select_squad_key(4, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_5: sim.select_squad_key(5, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_QUOTELEFT: sim.select_all(); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_0 and sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL:
			sim.select_squad_key(0, additive); hud.sync(sim); return

		var sel := sim.selected_squads()
		var cur_world := cam.screen_to_world(get_viewport().get_mouse_position())
		if kc == KEY_Z:
			sim.cmd_follow_hero(sel); hud.sync(sim); return
		if kc == KEY_X:
			sim.cmd_move_or_defend(sel, cur_world, NAN, true); hud.sync(sim); return
		if kc == KEY_C:
			sim.cmd_attack_area(sel, cur_world); hud.sync(sim); return
		if kc == KEY_V or kc == KEY_R:
			sim.cmd_retreat(sel); hud.sync(sim); return
		if kc == KEY_TAB:
			sim.cycle_formation(sel); hud.sync(sim); return

		if _is_direct_active():
			if kc == KEY_Q:
				sim.toggle_hero_weapon(); hud.sync(sim); return
			if kc == KEY_F:
				sim.queue_hero_throw(); return
			if kc == KEY_E:
				sim.queue_hero_interact(); return
			if kc == KEY_CTRL:
				sim.queue_hero_dodge(); return
		elif kc == KEY_E:
			sim.try_squad_interact(sel)
			return

	if not _started or hud.is_overlay_open():
		return

	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if cam.handle_input(ev):
				return

	if _is_direct_active():
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				sim.input_aim_world = cam.screen_to_world(mb.position)
				sim.queue_hero_attack()
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				sim.input_aim_world = cam.screen_to_world(mb.position)
				sim.input_block = mb.pressed
				return
		return

	if _is_tactical_mouse_active():
		if cam.handle_input(ev):
			return
		_handle_tactical_mouse(ev)

func _handle_tactical_mouse(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		var w := cam.screen_to_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_lmb_down = true
				_lmb_start = w
				battle_renderer.set_box(true, Rect2(w, Vector2.ZERO))
			elif _lmb_down:
				_lmb_down = false
				battle_renderer.set_box(false, Rect2())
				_finish_select(_lmb_start, w, Input.is_key_pressed(KEY_SHIFT))
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_down = true
				_rmb_start = w
			elif _rmb_down:
				_rmb_down = false
				battle_renderer.set_preview([])
				_finish_right_order(_rmb_start, w)
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		var w := cam.screen_to_world(mm.position)
		if _lmb_down:
			var r := Rect2(_lmb_start, w - _lmb_start).abs()
			battle_renderer.set_box(true, r)
		elif _rmb_down:
			var sel := sim.selected_squads()
			if not sel.is_empty():
				var dv := w - _rmb_start
				var h := atan2(dv.y, dv.x) if dv.length() > 10.0 else sel[0].heading
				battle_renderer.set_preview(sim.preview_formation(sel, _rmb_start, h))

func _finish_select(a: Vector2, b: Vector2, additive: bool) -> void:
	var cands: Array[HybridSim.Squad] = []
	if sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL and sim.hero_squad != null:
		cands.append(sim.hero_squad)
	for sq in sim.lus_squads:
		cands.append(sq)

	if not additive:
		for sq in cands: sq.selected = false

	if a.distance_to(b) < 10.0:
		var best: HybridSim.Squad = null
		var bd := 36.0
		for sq in cands:
			for m in sq.alive_members():
				var d := m.pos.distance_to(b)
				if d < bd:
					bd = d; best = sq
		if best != null:
			best.selected = not best.selected if additive else true
	else:
		var rect := Rect2(a, b - a).abs()
		for sq in cands:
			for m in sq.alive_members():
				if rect.has_point(m.pos):
					sq.selected = true
					break
	hud.sync(sim)

func _finish_right_order(start_w: Vector2, end_w: Vector2) -> void:
	var sel := sim.selected_squads()
	if sel.is_empty(): return
	if start_w.distance_to(end_w) < 12.0:
		for rsq in sim.rom_squads:
			if rsq.routed or rsq.alive_count() == 0: continue
			if rsq.centroid().distance_to(start_w) < 44.0:
				sim.cmd_attack_area(sel, start_w)
				hud.sync(sim)
				return
		sim.cmd_move_or_defend(sel, start_w, NAN, false)
	else:
		var dv := end_w - start_w
		var h := atan2(dv.y, dv.x)
		sim.cmd_move_or_defend(sel, start_w, h, true)
	hud.sync(sim)

func _pulse_selected() -> void:
	for sq in sim.selected_squads():
		for m in sq.alive_members():
			m.order_ack_t = 0.42

func _on_squad_btn(k: int) -> void:
	sim.select_squad_key(k, Input.is_key_pressed(KEY_SHIFT))
	_pulse_selected()
	hud.sync(sim)

func _on_quick_order(kind: String) -> void:
	var sel := sim.selected_squads()
	if sel.is_empty():
		sim.select_all()
		sel = sim.selected_squads()
	var ref_p := sim.hero.pos + sim.hero.aim_dir * 64.0 if sim.hero != null and sim.hero.alive else cam.position
	match kind:
		"follow": sim.cmd_follow_hero(sel)
		"defend": sim.cmd_move_or_defend(sel, ref_p, NAN, true)
		"attack": sim.cmd_attack_area(sel, ref_p)
		"retreat": sim.cmd_retreat(sel)
		"form": sim.cycle_formation(sel)
	hud.sync(sim)

func _process(dt: float) -> void:
	if sim == null or map_renderer == null or battle_renderer == null: return
	var clamped_dt := minf(dt, 0.05)
	_atmo_t += clamped_dt

	var target_hurt := 0.0
	if sim.hero != null and sim.hero.alive and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID:
		var hp_f := sim.hero.hp / maxf(sim.hero.max_hp, 1.0)
		if sim.hero.hit_flash_t > 0.0: target_hurt = 0.72
		elif hp_f < 0.36: target_hurt = 0.25 + sin(_atmo_t * 4.5) * 0.12
	_hurt_v = lerpf(_hurt_v, target_hurt, 1.0 - exp(-clamped_dt * 9.0))
	_pause_v = lerpf(_pause_v, 1.0 if _paused else 0.0, 1.0 - exp(-clamped_dt * 10.0))
	_atmo_mat.set_shader_parameter("time", _atmo_t)
	_atmo_mat.set_shader_parameter("hurt", _hurt_v)
	_atmo_mat.set_shader_parameter("paused", _pause_v)

	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - clamped_dt)
		cam.step(clamped_dt, Vector2.ZERO, false)
		battle_renderer.step_visuals(clamped_dt * 0.25)
		return

	var wasd := Vector2.ZERO
	if not hud.is_overlay_open():
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): wasd.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): wasd.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): wasd.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): wasd.y += 1.0

	if _is_direct_active():
		sim.input_move = wasd
		sim.input_sprint = Input.is_key_pressed(KEY_SHIFT)
		sim.input_block = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		var mouse_w := cam.screen_to_world(get_viewport().get_mouse_position())
		sim.input_aim_world = mouse_w
		var look_ahead := (mouse_w - sim.hero.pos).limit_length(46.0) * 0.34
		cam.goal_pos = cam._clamp_pos(sim.hero.pos + look_ahead, cam.goal_zoom)
		cam.step(clamped_dt, Vector2.ZERO, false)
	else:
		sim.input_move = Vector2.ZERO
		sim.input_block = false
		cam.step(clamped_dt, wasd if _started else Vector2.ZERO, Input.is_key_pressed(KEY_SHIFT))

	if _started and not _paused and not sim.ended:
		_acc = minf(_acc + clamped_dt, HybridSim.FIXED_DT * 4.0)
		while _acc >= HybridSim.FIXED_DT:
			sim.step(HybridSim.FIXED_DT)
			_acc -= HybridSim.FIXED_DT

	var unit_pos: Array = []
	for f in sim.fighters:
		if f.alive and not f.extracted:
			unit_pos.append(f.pos)
	map_renderer.update_visuals(clamped_dt, unit_pos)
	battle_renderer.show_interact_prompt = _is_direct_active()
	battle_renderer.is_paused_view = _paused
	battle_renderer.step_visuals(clamped_dt)
	hud.sync(sim)

func _on_fx(ev: Dictionary) -> void:
	battle_renderer.add_fx(ev)
	var k := str(ev.get("kind", ""))
	if k == "parry":
		_hitstop_t = 0.065
		cam.add_shake(0.36)
	elif k == "hero_heavy":
		_hitstop_t = 0.038
		cam.add_shake(0.24)
	elif k == "kill":
		if float(ev.get("scale", 1.0)) > 1.1:
			_hitstop_t = 0.048
		cam.add_shake(0.20)
	elif k in ["trap_trigger", "rock_avalanche"]:
		_hitstop_t = 0.055
		cam.add_shake(0.50)

func _on_order_issued(ev: Dictionary) -> void:
	battle_renderer.add_order_event(ev)

func _on_battle_ended(res: Dictionary) -> void:
	if not campaign_request.is_empty() and not _campaign_finished_sent:
		_campaign_finished_sent = true
		encounter_finished.emit(HybridEncounterAdapter.to_campaign_result(sim, campaign_request, campaign_rules))
	hud.show_end_screen(res, sim.control_mode)

func _on_sfx(kind: String, _pos: Vector2) -> void:
	if not _sfx_streams.has(kind) or _sfx_players.is_empty(): return
	var now := Time.get_ticks_msec()
	if now - int(_sfx_last_ms.get(kind, 0)) < 55: return
	_sfx_last_ms[kind] = now
	var p := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	p.stream = _sfx_streams[kind]
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()
