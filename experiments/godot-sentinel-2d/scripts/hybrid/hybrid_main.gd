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

## Campaign mode (EXPERIMENTAL provider, chosen by the player on the encounter card): set `campaign_request` (canonical
## `sentinel.encounter.request` v1) and `campaign_rules` (world_rules.json) before adding the node. The real company
## fights; `encounter_finished` carries the canonical result once, `returned` closes the battle.
signal encounter_finished(result: Dictionary)
signal encounter_failed(reasons: Array)
signal returned()
const AFTERMATH_S := 60.0  ## R6A.1: s a won field stays live, unless the player ends the battle before
const OUTCOME_S := 2.8     ## s the word of how it ended stands over the field before the report
var campaign_request: Dictionary = {}
var dev := true   ## false in the campaign without --dev: no modes A/B, no light study
var campaign_approach := ""   ## V0.9b: "raid" when the player chose the night raid on the campaign card
var campaign_rules: Dictionary = {}
var _campaign_seed := 0

var map: EaglesRoadMap
var nav: Nav2D
var sim: HybridSim
var map_renderer: MapRenderer2D
var battle_renderer: HybridRenderer
var cam: TacticalCamera2D
var hud: HybridHud

var current_scenario_id := "o-vau"
var current_encounter := {}
var field_report := {}   ## R5A: how the generated ground came out (family, attempts, fallback, size)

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
var _trap_selection := ""
var _trap_preview_tile := Vector2i(-999, -999)
var _trap_angle := NAN     ## how the palisade in hand is turned; NAN = across the nearest road
var _show_trap_markers := false
var _cursor := Vector2.INF
var _leader_down := false
var _outcome_t := 0.0      ## counts down to the report once the battle is over
var _outcome_res := {}
var _placing_move := false ## R5C: the Move button was pressed and the next click says where
var _carrying := false     ## R5E: the chosen bands hang on the pointer until the button is let go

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
	hud.mode_chosen.connect(func(mode: int): _start_battle(mode, 147, true))
	hud.mode_switched.connect(_switch_mode_live)
	hud.pause_toggled.connect(_toggle_pause)
	hud.trap_selected.connect(_select_trap)
	hud.raid_priority_chosen.connect(func(id: String):
		if sim != null and sim.raid != null and sim.raid.set_priority(id):
			hud.set_raid_plan_ui(sim.raid)
			hud.sync(sim))
	hud.trap_removed.connect(_remove_trap)
	hud.trap_turned.connect(_turn_trap)
	hud.deploy_action.connect(_on_deploy_action)
	hud.trap_markers_toggled.connect(func(enabled: bool):
		_show_trap_markers = enabled
		if battle_renderer != null: battle_renderer.show_trap_markers = enabled)
	hud.sky_cycled.connect(_cycle_sky)
	hud.squad_clicked.connect(_on_squad_btn)
	hud.quick_order_clicked.connect(_on_quick_order)
	hud.replay_requested.connect(func(mode: int): _start_battle(mode, 147, true))
	hud.scenario_switch_requested.connect(_open_scenario_picker)
	hud.end_requested.connect(_end_battle)
	hud.quit_requested.connect(func() -> void:
		if campaign_request.is_empty():
			get_tree().quit()
		else:
			returned.emit())

	_init_audio()

	# Check optional CLI scenario override (`--scenario=mountain-pass` or `--scenario=o-vau`)
	var cli_sc := "o-vau"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			cli_sc = arg.substr("--scenario=".length()).strip_edges()

	if not campaign_request.is_empty():
		_start_campaign()
		return
	load_scenario(cli_sc)
	hud.set_sky_name(MOOD_NAMES[_sky_idx])
	hud.show_start_picker()

## Loads either `"o-vau"` (native) or `"mountain-pass"` (via ScenarioMapLoader) and rebuilds map/sim/renderer cleanly.
func load_scenario(scenario_id: String, p_mode := HybridSim.ControlMode.MODE_B_HYBRID, p_seed := 147) -> bool:
	current_scenario_id = scenario_id if scenario_id in ["o-vau", "mountain-pass", "o-vau-equites", "o-vau-raid", "mountain-hold", "roman-camp", "roman-camp-raid", "field", "village", "roman-fort"] else "o-vau"
	_teardown_world()

	var village := {}     # R5B: the plan and the look of the village fought in
	map = EaglesRoadMap.new()
	if current_scenario_id in ["roman-camp", "roman-camp-raid"]:
		var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map)
		if not bool(loaded.get("ok", false)):
			push_error("Failed to load Roman camp: %s" % str(loaded.get("errors", [])))
			return false
		current_encounter = loaded["encounter"]
		if current_scenario_id == "roman-camp-raid":
			current_encounter = HybridEncounterAdapter.apply_raid(current_encounter, HybridEncounterAdapter.load_raid_data())
			_sky_idx = 2   # the raid is a night action; reuse the existing night grade
			_atmo_mat.set_shader_parameter("mood", _sky_idx)
			hud.set_sky_name(MOOD_NAMES[_sky_idx])
	elif current_scenario_id in ["mountain-pass", "mountain-hold"]:
		var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
		if not bool(loaded.get("ok", false)):
			push_error("Failed to load Mountain Pass: %s" % str(loaded.get("errors", [])))
			return false
		current_encounter = HybridEncounterAdapter.mountain_hold_encounter(loaded["encounter"]) if current_scenario_id == "mountain-hold" else loaded["encounter"]
	elif current_scenario_id == "o-vau-raid":
		current_encounter = HybridEncounterAdapter.o_vau_raid_encounter(map)
	elif current_scenario_id == "o-vau-equites":
		current_encounter = HybridEncounterAdapter.o_vau_equites_encounter(map)
	elif current_scenario_id == "field":     # R5A: the ground where the campaign's two parties met
		var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(campaign_request))
		map = made.map
		current_encounter = made.encounter
		field_report = made.report
	elif current_scenario_id == "village":     # R5B: the village the raiders came for, laid out as it is when visited
		var v: Dictionary = campaign_request.site.village if not campaign_request.is_empty() else VillageWatch.sample("tribute" if "--tribute" in OS.get_cmdline_user_args() else "punish")
		var men: Array = campaign_request.sides[1].groups if not campaign_request.is_empty() else [{"role": "legionario", "men": 11}, {"role": "velite", "men": 5}]
		var made := VillageWatch.build(v, VillageWatch.bands(men), 13)
		map = made.map
		current_encounter = made.encounter
		village = {"plan": made.plan, "look": v.look}
	elif current_scenario_id == "roman-fort":     # R5B: a marching camp with a garrison in it
		var v: Dictionary = campaign_request.site.fort if not campaign_request.is_empty() else FortWatch.sample()
		var men: Array = campaign_request.sides[1].groups if not campaign_request.is_empty() else [{"role": "legionario", "men": 14}, {"role": "velite", "men": 6}]
		var made := FortWatch.build(v, men, 13)
		map = made.map
		current_encounter = made.encounter
	else:
		current_encounter = HybridEncounterAdapter.o_vau_encounter(map)
	cam.world_size = Vector2(map.width_px, map.height_px)
	cam.min_zoom = 1.1      # R5C: enough to see a battle of a hundred men whole

	nav = Nav2D.new(map)
	sim = HybridSim.new(map, nav)
	sim.sfx_requested.connect(_on_sfx)
	sim.fx_requested.connect(_on_fx)
	sim.order_issued.connect(_on_order_issued)
	sim.order_refused.connect(_on_order_refused)
	sim.battle_ended.connect(_on_battle_ended)
	sim.field_won.connect(_on_field_won)

	map_renderer = MapRenderer2D.new()
	map_renderer.battle_lighting = true
	map_renderer.open_country = not village.is_empty()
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
	cam.view_margin = 128.0 if not village.is_empty() else 24.0
	cam.terrain_apron = 128 if not village.is_empty() else 0
	if sim.place != null:
		var view := PlaceView.new()
		map_renderer.add_child(view)
		if not village.is_empty():
			map_renderer.landscape.road = PackedVector2Array()     # the village draws its own worn ways
			map_renderer.landscape.trails = []
		view.setup(sim, map_renderer, village.get("plan", {}), village.get("look", {}))
	battle_renderer.show_trap_markers = _show_trap_markers
	var focus: Vector2 = current_encounter.get("camera_focus", sim.hero.pos)
	var zoom_v := float(current_encounter.get("camera_zoom", 2.05))
	cam.frame(focus, zoom_v)
	hud.set_selected_scenario(current_scenario_id)
	hud.sync(sim)
	return true

## Campaign battle: the ground the request names, with the company and the request's Romans on its posts. A ground
## this provider cannot play, or a request it cannot read, fails the encounter: it is never fought elsewhere.
func _start_campaign() -> void:
	var time: Dictionary = campaign_request.get("world_time", {})
	var weather: Dictionary = campaign_request.get("weather", {})
	_sky_idx = 2 if bool(time.get("night", false)) else (1 if weather.get("id", "") == "rain" else 0)
	_atmo_mat.set_shader_parameter("mood", _sky_idx)
	var ground := HybridCampaignAdapter.ground_of(campaign_request)
	if ground == "" or not load_scenario(ground):
		encounter_failed.emit.call_deferred(["battlefield"])
		return
	if campaign_approach == "raid" and HybridCampaignAdapter.raid_possible(campaign_request):
		current_encounter = HybridEncounterAdapter.apply_raid(current_encounter, HybridEncounterAdapter.load_raid_data(), HybridCampaignAdapter.raid_options(campaign_request))
	var adapted := HybridCampaignAdapter.to_encounter(campaign_request, campaign_rules, current_encounter, campaign_approach)
	if not adapted.ok:
		push_error("encounter refused by the hybrid adapter: %s" % str(adapted.errors))
		encounter_failed.emit.call_deferred(adapted.errors)
		return
	current_encounter = adapted.encounter
	_campaign_seed = int(campaign_request.seed)
	var started := sim.start_encounter(current_encounter, HybridSim.ControlMode.MODE_B_HYBRID, _campaign_seed)
	if not started.ok:
		encounter_failed.emit.call_deferred(started.errors)
		return
	battle_renderer.rebuild_world_nodes()
	hud.set_campaign(int(sim.stats.lus_alive), 0 if sim.place is FortWatch else int(sim.stats.rom_alive), str(current_encounter.get("title", ground)), sim.mission_briefing(), dev, sim.wild)
	hud.set_terms(_terms())
	hud.sync(sim)
	hud.set_sky_name(MOOD_NAMES[_sky_idx])
	if not dev and _terms().mode != "none":     # R6A.1: the card on the map has said all this; the forming up waits for the player by itself
		_start_battle(HybridSim.ControlMode.MODE_B_HYBRID, _campaign_seed, true)
		return
	hud.show_start_picker()

func _teardown_world() -> void:
	if sim != null:
		sim.dispose()
		sim = null
	if is_instance_valid(battle_renderer):
		battle_renderer.queue_free()
		battle_renderer = null
	if is_instance_valid(map_renderer):
		map_renderer.hide()
		map_renderer.queue_free()
		map_renderer = null

func _on_scenario_preview_selected(sc_id: String) -> void:
	load_scenario(sc_id)

func _open_scenario_picker() -> void:
	_started = false
	_paused = false
	_trap_selection = ""
	if battle_renderer != null: battle_renderer.trap_preview = {}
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

func _start_battle(p_mode: int, p_seed := 147, interactive := false) -> void:
	if _campaign_seed > 0:
		p_seed = _campaign_seed     # the campaign's seed, never the experiment's fixed one
	_started = true
	_paused = false
	_acc = 0.0
	_hitstop_t = 0.0
	_lmb_down = false
	_rmb_down = false
	_trap_selection = ""
	_placing_move = false; _leader_down = false; _carrying = false
	_trap_preview_tile = Vector2i(-999, -999)
	battle_renderer.trap_preview = {}
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())

	sim.start_encounter(current_encounter, p_mode, p_seed)
	var terms := _terms()
	interactive = interactive or "--prepare-rockfall" in OS.get_cmdline_user_args()
	sim.linger = AFTERMATH_S if interactive else 0.0
	_outcome_t = 0.0
	hud.hide_outcome()
	if interactive and not sim.ended and sim.raid == null and terms.mode != "none":
		sim.deployment = Deployment.new(sim, terms)
	battle_renderer.rebuild_world_nodes()
	hud.hide_start_picker()
	hud.set_paused_ui(false)
	hud.sync(sim)

	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null:
		cam.frame(sim.hero.pos + Vector2(36, 8), _hero_zoom())
	else:
		var focus: Vector2 = current_encounter.get("camera_focus", sim.hero.pos)
		cam.frame(focus, float(current_encounter.get("camera_zoom", 2.0)))
	battle_renderer.set_zone(sim.deployment)
	cam.panel_px = 280.0 if sim.deployment != null else 0.0
	# A start by hand opens on the forming up (R5E). Scripted and headless starts fight at once, as they always did.
	if sim.raid != null and not sim.ended and interactive:
		_toggle_pause()   # the raid opens on its plan: pick a priority from what the band knows, then go
	if sim.deployment != null:
		_paused = true
		hud.set_paused_ui(true)
		cam.frame(current_encounter.get("camera_focus", sim.hero.pos), 1.35)
		_refresh_preparation("" if terms.mode == "full" else PREP_LIMITED)
	elif interactive and sim.raid == null:
		_notice(tr("NO TIME TO FORM UP") + "\n" + tr(HybridHud.TERMS[terms.why]))
	if sim.deployment == null and current_encounter.has("shock"):
		_notice(tr("SURPRISE    /    −%d enemy morale" if sim.wild else "SURPRISE    /    −%d Roman morale") % current_encounter.shock)

## A few words over the field, gone by themselves.
func _notice(text: String) -> void:
	var notice := Label.new()
	notice.text = text
	notice.add_theme_color_override("font_color", Color("ffe199"))
	notice.add_theme_constant_override("outline_size", 6)
	notice.add_theme_font_size_override("font_size", 19)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.position = Vector2(460, 66)
	notice.size = Vector2(680, 36)
	hud.add_child(notice)
	var fade := notice.create_tween()
	fade.tween_interval(1.4 + 0.02 * text.length())
	fade.tween_property(notice, "modulate:a", 0.0, 0.6)
	fade.tween_callback(notice.queue_free)

## R5E: how far this battle may be prepared, and why: what the campaign says of it, or what a free one stands for.
func _terms() -> Dictionary:
	if sim.raid != null: return {"mode": "none", "why": "raid"}
	if current_encounter.has("deployment"): return current_encounter.deployment
	match sim.mission_kind:
		"village_defence":
			var warned := bool(current_encounter.get("village", {}).get("warned", false))
			return {"mode": "full", "why": "village"} if warned else {"mode": "none", "why": "late"}
		"fort_assault", "camp_assault": return {"mode": "full", "why": "assault"}
	return {"mode": "full", "why": "ambush"}

## R5C: the more men on the field, the more of it the camera shows.
func _hero_zoom() -> float:
	return lerpf(2.55, 1.85, clampf((sim.fighters.size() - 25) / 60.0, 0.0, 1.0))

func _switch_mode_live(p_mode: int) -> void:
	if not _started: return
	if sim.control_mode == p_mode: return
	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID and (sim.hero == null or not sim.hero.alive or sim.hero.extracted):
		_on_sfx("invalid", Vector2.ZERO)
		return
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())
	sim.set_control_mode(p_mode)
	if p_mode == HybridSim.ControlMode.MODE_B_HYBRID:
		cam.goal_zoom = _hero_zoom()
		cam.goal_pos = sim.hero.pos
	else:
		cam.goal_zoom = 2.0
	_on_sfx("order", sim.hero.pos if sim.hero != null else Vector2.ZERO)
	hud.sync(sim)

## R5E: from where everybody stands now. There is no way back to the forming up.
func _begin_battle() -> void:
	if not _can_prepare() or not sim.deployment.begin(): return
	battle_renderer.set_zone(null)
	cam.panel_px = 0.0
	_carrying = false
	_toggle_pause()
	if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID:
		cam.goal_zoom = _hero_zoom()
	if current_encounter.has("shock"):
		_notice(tr("SURPRISE    /    −%d enemy morale" if sim.wild else "SURPRISE    /    −%d Roman morale") % current_encounter.shock)

func _toggle_pause() -> void:
	if not _started or sim.ended: return
	if sim.deployment != null:
		_begin_battle()
		return
	_paused = not _paused
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_preview([])
	battle_renderer.set_box(false, Rect2())
	hud.set_paused_ui(_paused)
	_trap_selection = ""
	_trap_preview_tile = Vector2i(-999, -999)
	battle_renderer.trap_preview = {}
	if _paused and sim.raid != null:
		hud.set_raid_plan_ui(sim.raid)   # adapt the plan on any pause
	_on_sfx("order", sim.hero.pos if sim.hero != null else Vector2.ZERO)

## R5E: the company is forming up.
func _can_prepare() -> bool:
	return _started and sim != null and sim.deployment != null and not sim.ended

const PREP_LIMITED := "They are nearly here: a few steps, no more."
const PREP_HAND := {
	"stakes": "Left click sets it down. Q and E turn it.",
	"fire_roll": "Point at the ground they will cross.",
}

func _refresh_preparation(status: String) -> void:
	hud.set_preparation_ui(status, sim, _trap_selection)

func _select_trap(kind: String) -> void:
	if not _can_prepare(): return
	if kind != "" and (int(sim.works.get(kind, 0)) <= 0 or sim.deployment.mode != "full"):
		_on_sfx("invalid", cam.position)
		_refresh_preparation("" if sim.deployment.mode != "full" else "You carry none of those. They are made on the campaign map, in Stores.")
		return
	_trap_selection = kind
	if kind != "": _choose([])
	_trap_angle = NAN
	_placing_move = false
	_trap_preview_tile = Vector2i(-999, -999)
	battle_renderer.trap_preview = {}
	_lmb_down = false
	_rmb_down = false
	battle_renderer.set_box(false, Rect2())
	battle_renderer.set_preview([])
	_refresh_preparation(PREP_HAND.get(kind, ""))

func _remove_trap(o: HybridSim.WorldObject = null) -> void:
	if not _can_prepare(): return
	if sim.remove_preparation(o):
		battle_renderer.rebuild_world_nodes()
		_on_sfx("order", cam.position)
		_select_trap("")
		_refresh_preparation("")

## Fifteen degrees at a time: the palisade in hand, the chosen bands (R5E), or the palisade last set down.
func _turn_trap(way: int) -> void:
	if not _can_prepare(): return
	var standing := sim.prepared_trap()
	if _trap_selection == "" and not sim.deployment.chosen().is_empty():
		_place(sim.deployment.turned(sim.deployment.chosen(), way * PI / 12.0))
		return
	if _trap_selection == "stakes":
		var preview := battle_renderer.trap_preview
		var at: Vector2 = preview.target if not preview.is_empty() else cam.position
		_trap_angle = sim.stake_axis(at, _trap_angle).angle() + way * PI / 12.0
		if not preview.is_empty(): _show_trap_preview(at, true)
	elif standing != null and standing.kind == "stakes":
		var axis: Vector2 = standing.effect.axis
		if sim.prepare_guerrilla("stakes", standing.pos, axis.angle() + way * PI / 12.0, standing):
			battle_renderer.rebuild_world_nodes()
			_on_sfx("order", standing.pos)
			_refresh_preparation(_placed())
		else:
			_on_sfx("invalid", standing.pos)
			_refresh_preparation(sim.prep_problem)

func _update_trap_preview(screen_point: Vector2) -> void:
	if _can_prepare() and _trap_selection != "" and hud.pointer_over_battle_ui(screen_point):
		return     # on the way to the turn buttons it stays where it was
	if not _can_prepare() or _trap_selection == "" or hud.is_overlay_open():
		battle_renderer.trap_preview = {}
		_trap_preview_tile = Vector2i(-999, -999)
		return
	var world := cam.screen_to_world(screen_point)
	var tile := map.world_to_tile(world)
	var in_map := world.x >= 0.0 and world.y >= 0.0 and world.x < map.width_px and world.y < map.height_px
	if in_map and tile == _trap_preview_tile and not battle_renderer.trap_preview.is_empty(): return
	var target := map.tile_to_world(tile.x, tile.y) if in_map else world
	_trap_preview_tile = tile if in_map else Vector2i(-999, -999)
	_show_trap_preview(target, in_map)

func _show_trap_preview(target: Vector2, in_map: bool) -> void:
	var trigger := sim.preparation_trigger(_trap_selection, target, _trap_angle) if in_map else Vector2.INF
	var problem := "" if trigger != Vector2.INF else (sim.prep_problem if in_map else "That is off the field.")
	battle_renderer.trap_preview = {"kind": _trap_selection, "target": target, "trigger": trigger, "angle": _trap_angle, "problem": problem}
	if problem != "":
		_refresh_preparation(problem)
	else:
		_refresh_preparation(PREP_HAND[_trap_selection])

func _confirm_trap(screen_point: Vector2) -> void:
	_update_trap_preview(screen_point)
	var preview := battle_renderer.trap_preview
	if preview.is_empty() or preview.trigger == Vector2.INF:
		_on_sfx("invalid", cam.position)
		return
	var point: Vector2 = preview.target
	if sim.prepare_guerrilla(_trap_selection, point, _trap_angle):
		battle_renderer.rebuild_world_nodes()
		_on_sfx("order", point)
		_select_trap("")
		_refresh_preparation(_placed())

## What the work last set down will do there.
func _placed() -> String:
	var o := sim.prepared_trap()
	if o.kind == "stakes" and sim.place is VillageWatch and (sim.place as VillageWatch).covers(o):
		return "It covers what they came for: they must tear it down first."
	return PLACED[o.kind]

const PLACED := {
	"stakes": "Nobody passes or strikes through it. Missiles fly over. Right click takes it back.",
	"fire_roll": "In battle, go to the E mark and press E. It burns your men too.",
}

# --- R5E: forming up ------------------------------------------------------------------------------------------------

func _choose(squads: Array) -> void:
	for sq in sim.deployment.bands(): sq.selected = squads.has(sq)
	_pulse_selected()
	hud.sync(sim)

## Everybody goes there, or nobody does and the panel says why.
func _place(moves: Array) -> void:
	if moves.is_empty():
		_on_sfx("invalid", cam.position)
		_refresh_preparation("Choose a band first: click on it, or press its number.")
		return
	var why := sim.deployment.problem(moves)
	if sim.deployment.place(moves):
		_on_sfx("order", moves[0].at)
		_pulse_selected()
		_refresh_preparation("")
	else:
		_on_sfx("invalid", moves[0].at)
		_refresh_preparation(why)

## What the pointer would do, drawn where it would be done.
func _show_moves(moves: Array) -> void:
	var out: Array[Dictionary] = []
	var why := sim.deployment.problem(moves)
	for m in moves:
		out.append({"valid": why == "", "slots": m.slots, "anchor": m.at, "heading": m.heading, "origin": m.squad.centroid(), "path": PackedVector2Array([m.at]), "squad": m.squad, "files": sim.files_of(m.slots.size(), m.form, m.files),
			"problem": why if m == moves[0] else ""})
	battle_renderer.set_preview(out)

func _on_deploy_action(kind: String) -> void:
	if not _can_prepare(): return
	var dep := sim.deployment
	match kind:
		"line", "compact", "loose": _place(dep.reformed(dep.chosen(), ["line", "compact", "loose"].find(kind)))
		"wider": _place(dep.widened(dep.chosen(), 1))
		"narrower": _place(dep.widened(dep.chosen(), -1))
		"hero":
			_choose([sim.hero_squad])
			cam.goal_pos = cam._clamp_pos(sim.hero.pos, cam.goal_zoom)
		"band":
			var at: Array = dep.chosen() if not dep.chosen().is_empty() else dep.bands()
			cam.goal_pos = cam._clamp_pos(at.reduce(func(sum, q): return sum + q.anchor, Vector2.ZERO) / at.size(), cam.goal_zoom)
		"field":
			cam.goal_zoom = cam._clamp_zoom(1.1)
			cam.goal_pos = cam._clamp_pos(current_encounter.get("camera_focus", sim.hero.pos), cam.goal_zoom)
		"auto":
			var moves := dep.arranged()
			if moves.is_empty():
				_on_sfx("invalid", cam.position)
				_refresh_preparation("There is no better way to draw them up here.")
			else:
				_place(moves)
		"reset":
			dep.reset()
			battle_renderer.rebuild_world_nodes()
			_on_sfx("order", sim.hero.pos)
			_select_trap("")
			_refresh_preparation("")
	hud.sync(sim)

func _band_at(p: Vector2) -> HybridSim.Squad:
	var best: HybridSim.Squad = null
	var near := 20.0
	for sq in sim.deployment.bands():
		for m in sq.alive_members():
			var d: float = m.pos.distance_to(p + Vector2(0, 6))
			if d < near:
				near = d
				best = sq
	return best

func _handle_deployment_mouse(ev: InputEvent) -> void:
	var dep := sim.deployment
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		var w := cam.screen_to_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var sq := _band_at(w)
			_lmb_start = w
			if sq == null:
				_lmb_down = true
				battle_renderer.set_box(true, Rect2(w, Vector2.ZERO))
				return
			if Input.is_key_pressed(KEY_SHIFT): _choose(dep.chosen() + [sq] if not sq.selected else dep.chosen().filter(func(q): return q != sq))
			elif not sq.selected: _choose([sq])
			_carrying = sq.selected
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if _carrying:
				_carrying = false
				battle_renderer.set_preview([])
				if w.distance_to(_lmb_start) > 6.0: _place(dep.shifted(dep.chosen(), w - _lmb_start))
			elif _lmb_down:
				_lmb_down = false
				battle_renderer.set_box(false, Rect2())
				_finish_select(_lmb_start, w, Input.is_key_pressed(KEY_SHIFT))
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			for o in sim.prepared_works():
				if o.pos.distance_to(w) < 18.0:
					_remove_trap(o)
					return
			_rmb_down = true
			_rmb_start = w
			if not dep.chosen().is_empty(): _show_moves(dep.abreast(dep.chosen(), w, dep.chosen()[0].heading))
		elif mb.button_index == MOUSE_BUTTON_RIGHT and _rmb_down:
			_rmb_down = false
			battle_renderer.set_preview([])
			_place(_right_drag(w))
	elif ev is InputEventMouseMotion:
		var w := cam.screen_to_world((ev as InputEventMouseMotion).position)
		if _carrying: _show_moves(dep.shifted(dep.chosen(), w - _lmb_start))
		elif _lmb_down: battle_renderer.set_box(true, Rect2(_lmb_start, w - _lmb_start).abs())
		elif _rmb_down and not dep.chosen().is_empty(): _show_moves(_right_drag(w))

func _right_drag(w: Vector2) -> Array:
	var chosen := sim.deployment.chosen()
	if chosen.is_empty(): return []
	return sim.deployment.abreast(chosen, _rmb_start, (w - _rmb_start).angle() if w.distance_to(_rmb_start) > 10.0 else chosen[0].heading)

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

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouse: _cursor = (ev as InputEventMouse).position

## Where the pointer last was, in this window.
func _pointer() -> Vector2:
	return _cursor if _cursor != Vector2.INF else get_viewport().get_mouse_position()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var kc := (ev as InputEventKey).keycode
		if kc == KEY_F1:
			hud.toggle_help()
			return
		if kc == KEY_ESCAPE:
			if _trap_selection != "" and not hud.is_overlay_open():
				_select_trap("")
				return
			if _placing_move:
				_set_placing_move(false)
				return
			hud.close_help()
			return
		if not _started or hud.is_overlay_open():
			return
		if kc in [KEY_ENTER, KEY_KP_ENTER] and (not sim.aftermath.is_empty() or _outcome_t > 0.0):
			_end_battle()
			return
		if kc == KEY_SPACE:
			_toggle_pause()
			return
		if kc == KEY_N and sim.place is VillageWatch:
			_on_quick_order("people")
			return
		if kc == KEY_N and dev:
			_cycle_sky()
			return
		if kc == KEY_M and dev:
			var nxt := HybridSim.ControlMode.MODE_A_TACTICAL if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID else HybridSim.ControlMode.MODE_B_HYBRID
			_switch_mode_live(nxt)
			return

		if kc in [KEY_P, KEY_B] and _can_prepare():
			_select_trap("stakes" if kc == KEY_P else "fire_roll")
			return
		if kc in [KEY_Q, KEY_E] and _can_prepare():
			_turn_trap(-1 if kc == KEY_Q else 1)
			return
		if kc == KEY_H:
			_use_war_horn()
			return
		if _can_prepare() and kc in [KEY_0, KEY_F, KEY_T, KEY_TAB, KEY_MINUS, KEY_EQUAL, KEY_X, KEY_R]:
			match kc:
				KEY_0: _on_deploy_action("hero")
				KEY_F: _on_deploy_action("band")
				KEY_T: _on_deploy_action("auto")
				KEY_TAB: _on_quick_order("form")
				KEY_MINUS: _on_deploy_action("narrower")
				KEY_EQUAL: _on_deploy_action("wider")
				KEY_X: _on_quick_order("move")
				KEY_R: _on_quick_order("retreat")
			return

		var additive := Input.is_key_pressed(KEY_SHIFT)
		if kc == KEY_1: sim.select_squad_key(1, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_2: sim.select_squad_key(2, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_3: sim.select_squad_key(3, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_4: sim.select_squad_key(4, additive); _pulse_selected(); hud.sync(sim); return
		if kc == KEY_5: sim.select_squad_key(5, additive); _pulse_selected(); hud.sync(sim); return
		if kc in [KEY_6, KEY_7]: _on_squad_btn(-2 if kc == KEY_6 else -3); return
		if kc == KEY_QUOTELEFT: _on_squad_btn(-1); return
		if kc == KEY_0 and sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL:
			sim.select_squad_key(0, additive); hud.sync(sim); return

		var sel := sim.selected_squads()
		var cur_world := cam.screen_to_world(_pointer())
		if kc == KEY_G:
			_on_quick_order("ambush"); return
		if kc == KEY_T:
			_on_quick_order("stealth"); return
		if kc == KEY_Z:
			sim.cmd_follow_hero(sel); hud.sync(sim); return
		if kc == KEY_X:
			_set_placing_move(false)
			sim.cmd_move(sel, cur_world); hud.sync(sim); return
		if kc == KEY_C:
			sim.cmd_attack_area(sel, cur_world); hud.sync(sim); return
		if kc == KEY_V:
			sim.cmd_hold(sel); hud.sync(sim); return
		if kc == KEY_R:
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
		if _can_prepare() and _trap_selection != "" and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_LEFT: _confirm_trap(mb.position)
				else: _select_trap("")
			return
	if _can_prepare() and _trap_selection != "" and ev is InputEventMouseMotion:
		_update_trap_preview((ev as InputEventMouseMotion).position)
		return

	if _placing_move and ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var mb := ev as InputEventMouseButton
		if mb.pressed:
			_set_placing_move(false)
			if mb.button_index == MOUSE_BUTTON_LEFT: sim.cmd_move(sim.selected_squads(), cam.screen_to_world(mb.position))
			hud.sync(sim)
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
		if _can_prepare(): _handle_deployment_mouse(ev)
		else: _handle_tactical_mouse(ev)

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
				var sel := sim.selected_squads()
				if not sel.is_empty():
					battle_renderer.set_preview(sim.preview_formation(sel, w, sel[0].heading))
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
	if (sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL or sim.deployment != null) and sim.hero_squad != null:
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

const RIGHT_CLICK_R := 30.0

func _finish_right_order(start_w: Vector2, end_w: Vector2) -> void:
	var sel := sim.selected_squads()
	if sel.is_empty(): return
	if start_w.distance_to(end_w) < 12.0:
		# On a Roman, or as good as: an attack. Anywhere else: a march there.
		if sim.roman_squad_at(start_w, RIGHT_CLICK_R) != null:
			sim.cmd_attack_area(sel, start_w)
		else:
			sim.cmd_move(sel, start_w)
	else:
		sim.cmd_move(sel, start_w, (end_w - start_w).angle())
	hud.sync(sim)

func _pulse_selected() -> void:
	for sq in (sim.deployment.chosen() if sim.deployment != null else sim.selected_squads()):
		for m in sq.alive_members():
			m.order_ack_t = 0.42

## -1 everybody, -2 those who fight hand to hand, -3 those who throw.
func _on_squad_btn(k: int) -> void:
	if _can_prepare() and k == -1: _choose(sim.deployment.bands().filter(func(q): return q.ally == ""))     # everybody he answers for
	elif k < -1: sim.select_kind(k == -3)
	else: sim.select_squad_key(k, Input.is_key_pressed(KEY_SHIFT))
	_pulse_selected()
	hud.sync(sim)

func _use_war_horn() -> void:
	if not _started or _paused or sim.ended or hud.is_overlay_open():
		return
	if not sim.try_war_horn():
		_on_sfx("invalid", cam.position)
	hud.sync(sim)

func _on_quick_order(kind: String) -> void:
	if kind == "horn":
		_use_war_horn()
		return
	if kind == "stealth":   # works with no band selected: Viriato sneaks with his own
		if not sim.cmd_toggle_stealth(sim.selected_squads()): _on_sfx("invalid", cam.position)
		hud.sync(sim)
		return
	if kind == "people":   # R5B: the village's people, not a band
		if sim.place is VillageWatch and sim.place.kind == "punish": sim.place.toggle_evacuation()
		hud.sync(sim)
		return
	if _can_prepare() and kind == "form":
		var dep := sim.deployment
		if not dep.chosen().is_empty(): _place(dep.reformed(dep.chosen(), (int(dep.chosen()[0].formation) + 1) % 3))
		return
	if _can_prepare() and kind in ["move", "retreat"]:
		_on_sfx("invalid", cam.position)
		_refresh_preparation("The battle has not begun: drag them to where they should stand.")
		return
	var sel := sim.selected_squads()
	if sel.is_empty():
		_on_sfx("invalid", cam.position)
		_on_order_refused("No band selected.", "")
		return
	match kind:
		"follow": sim.cmd_follow_hero(sel)
		"move": _set_placing_move(not _placing_move)
		"hold": sim.cmd_hold(sel)
		"attack": sim.cmd_attack_nearest(sel)
		"retreat": sim.cmd_retreat(sel)
		"form": sim.cycle_formation(sel)
		"ambush":
			if not sim.cmd_toggle_ambush(sel): _on_sfx("invalid", cam.position)
	hud.sync(sim)

func _set_placing_move(on: bool) -> void:
	_placing_move = on
	if on: hud.say(tr("Click where they should go. Right click cancels."), false)
	else: hud.unsay()
	hud.placing_move = on

func _on_order_refused(reason: String, who: String) -> void:
	hud.say(tr(reason) if who == "" else "%s: %s" % [tr(who), tr(reason)])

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
		sim.input_aim_world = cam.screen_to_world(_pointer())
	else:
		sim.input_move = Vector2.ZERO
		sim.input_block = false

	if _started and not _leader_down and sim.hero != null and not sim.hero.alive and not sim.ended:
		_leader_down = true
		hud.say(tr("%s is down. Win the field or he dies." if sim.campaign and sim.hero.role == "viriato" else "%s is down.") % sim.hero_squad.name, true)
	if _outcome_t > 0.0:
		_outcome_t -= clamped_dt
		if _outcome_t <= 0.0: _report()
	if _started and not _paused and not sim.ended:
		_acc = minf(_acc + clamped_dt, HybridSim.FIXED_DT * 4.0)
		while _acc >= HybridSim.FIXED_DT:
			sim.step(HybridSim.FIXED_DT)
			_acc -= HybridSim.FIXED_DT
	battle_renderer.between = _acc if _started and not sim.ended else 0.0
	if _is_direct_active():     # after the step: the camera looks at where he is drawn in this frame, not at where he was in the last
		var him := battle_renderer.drawn_at(sim.hero)
		# R5C: the view leans to where the pointer is, far enough to see what the bands are doing there, and clear of the bar below.
		var look_ahead := (sim.input_aim_world - him).limit_length(190.0) * 0.4 + Vector2(0, 14)
		cam.goal_pos = cam._clamp_pos(him + look_ahead, cam.goal_zoom)
		wasd = Vector2.ZERO
	cam.step(clamped_dt, wasd if _started else Vector2.ZERO, Input.is_key_pressed(KEY_SHIFT) and not _is_direct_active())

	var unit_pos: Array = []
	for f in sim.fighters:
		if f.alive and not f.extracted:
			unit_pos.append(f.pos)
	map_renderer.update_visuals(clamped_dt, unit_pos)
	battle_renderer.show_interact_prompt = _is_direct_active()
	battle_renderer.is_paused_view = _paused
	if _trap_selection != "":
		_update_trap_preview(_pointer())
	battle_renderer.step_visuals(clamped_dt)
	hud.sync(sim)

func _on_fx(ev: Dictionary) -> void:
	battle_renderer.add_fx(ev)
	var k := str(ev.get("kind", ""))
	if k in ["flank_crit", "charge"]:
		var p: Vector2 = ev.get("pos", cam.position)
		var distance := cam.position.distance_to(p)
		if distance <= 300.0:
			cam.shake((0.20 if k == "flank_crit" else 0.30) * (1.0 - distance / 450.0), 0.14 if k == "flank_crit" else 0.23)
	elif k == "parry":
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

## R6A.1: won. The field stays as it is: he can go after them, look at it, or call it a day.
func _on_field_won(res: Dictionary) -> void:
	_on_sfx("rally", cam.position)
	hud.show_outcome(res, true)

## The player has seen enough.
func _end_battle() -> void:
	if sim == null: return
	if not sim.ended:
		_paused = false
		hud.set_paused_ui(false)
		sim.conclude()
	elif _outcome_t > 0.0:
		_outcome_t = 0.0
		_report()

func _on_battle_ended(res: Dictionary) -> void:
	if not campaign_request.is_empty():
		encounter_finished.emit(HybridCampaignAdapter.to_result(sim, campaign_request, campaign_rules))
	_outcome_res = res
	if sim.linger <= 0.0 or not sim.aftermath.is_empty():
		_report()
		return
	hud.show_outcome(res, false)     # lost, or left: the field stands still under a word of why
	_outcome_t = OUTCOME_S

func _report() -> void:
	hud.hide_outcome()
	hud.show_end_screen(_outcome_res, sim.control_mode)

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

