class_name TacticalMain
extends Node2D
## SENTINEL V2 — Main Scene Coordinator.
## Wires 3 data-driven encounters, V2 visceral combat juice (micro-hitstop, camera punch, 15 SFX cues),
## tactical Disengage (E) & Carnyx Rally (B), and structured EncounterResult2D campaign output.

## Campaign mode: set `campaign_request` (a canonical `sentinel.encounter.request` v1) and `campaign_rules` (the
## campaign's world_rules.json) before add_child. The battle then plays that encounter with the campaign's own
## warriors, emits `encounter_finished` with the canonical result when the fighting ends, and `returned` when the player
## leaves the aftermath screen. Without a request this is the standalone tactical prototype (scenario menu and all).
signal encounter_finished(result: Dictionary)
signal encounter_failed(reasons: Array)
signal returned()
## Standalone playtest: set `imported_scenario_path` in the scene to play a toolkit export instead of a built-in scenario.
@export_file("*.json") var imported_scenario_path := ""
var _imported_data: Dictionary = {}
var campaign_request: Dictionary = {}
var campaign_rules: Dictionary = {}
var _campaign := false
var _canonical: Dictionary = {}

var map: EaglesRoadMap
var nav: Nav2D
var planner: G4Planner2D
var sim: BattleSim2D

var map_renderer: MapRenderer2D
var battle_renderer: BattleRenderer2D
var cam: TacticalCamera2D
var hud: TacticalHud2D

var paused := false
var sim_speed := 1.0
var _sim_acc := 0.0
var _seed := 147
var _scenario_id := "convoy_ambush"
var _hitstop_t := 0.0          # Purely visual micro-pause on crits/officer kills (zero sim determinism impact!)

# Input state
var _lmb_down := false
var _lmb_start := Vector2.ZERO
var _lmb_marquee := false
var _rmb_down := false
var _rmb_anchor := Vector2.ZERO
var _rmb_heading := NAN
var _rmb_dragging := false

var _sfx_players := {}
var _sfx_cd := {}

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.075, 0.082, 0.072))
	map = EaglesRoadMap.new()
	nav = Nav2D.new(map)
	planner = G4Planner2D.new(map)
	var scenario_path := imported_scenario_path
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			scenario_path = arg.get_slice("=", 1)
	if not scenario_path.is_empty():
		_imported_data = ScenarioMapLoader.load_file(scenario_path)
		var report := ScenarioMapLoader.apply(map, _imported_data)
		if bool(report["ok"]):
			print("Imported scenario: %s (%d props, %d anchors)" % [scenario_path, map.props.size(), map.prep_anchors.size()])
		else:
			push_error("Imported scenario refused: %s" % str(report["errors"]))
			_imported_data = {}
	sim = BattleSim2D.new(map, nav, planner)
	sim.event_fired.connect(_on_sim_event)
	sim.battle_ended.connect(_on_battle_ended)

	map_renderer = MapRenderer2D.new()
	map_renderer.name = "MapRenderer2D"
	add_child(map_renderer)
	map_renderer.setup(map)

	battle_renderer = BattleRenderer2D.new()
	battle_renderer.name = "BattleRenderer2D"
	add_child(battle_renderer)
	battle_renderer.setup(sim, map, planner, map_renderer)

	cam = TacticalCamera2D.new()
	cam.name = "TacticalCamera2D"
	add_child(cam)

	hud = TacticalHud2D.new()
	hud.name = "TacticalHud2D"
	add_child(hud)
	hud.setup(map)
	_connect_hud()
	_setup_audio()

	_apply_launch_options()
	if not _imported_data.is_empty():
		start_custom_scenario(ScenarioSource2D.battle_scenario(_imported_data, map), _seed)
		hud.show_menu(false)
		hud.show_toast(str(sim.scenario.get("briefing", "")), 6.0)
	elif campaign_request.is_empty():
		start_scenario(_scenario_id, _seed, false)
		hud.show_menu(true)
	else:
		_begin_campaign()

## Presentation options (never read by the simulation): 0 day · 1 rain · 2 night, and 24/32 px soldiers.
func set_sky(value: int) -> void:
	map_renderer.set_sky(value)
	hud.show_toast("Atmosphere: %s (F6)" % VauArt.SKY_NAMES[map_renderer.sky], 1.6)

func set_sprite_px(px: int) -> void:
	battle_renderer.set_sprite_size(px)
	hud.show_toast("Soldier sprites: %d px (F7)" % battle_renderer.sprite_px, 1.6)

func _apply_launch_options() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky="):
			map_renderer.set_sky(int(arg.get_slice("=", 1)))
		elif arg.begins_with("--px="):
			battle_renderer.set_sprite_size(int(arg.get_slice("=", 1)))

func _exit_tree() -> void:
	if battle_renderer != null:
		battle_renderer.hovered_rom_group = null
		battle_renderer.hovered_cart = null
		battle_renderer.hovered_cache = null
		battle_renderer.hovered_pen = null
		battle_renderer.preview_layouts.clear()
	if sim != null:
		sim.dispose()

func _connect_hud() -> void:
	hud.scenario_play_clicked.connect(func(sid: String) -> void:
		start_scenario(sid, _seed, false)
		paused = false
		hud.show_toast(str(sim.scenario.get("subtitle", "Prepare traps, then press Enter!")), 4.2)
	)
	hud.quit_clicked.connect(func() -> void: get_tree().quit())
	hud.start_ambush_clicked.connect(_begin_ambush)
	hud.prep_toggled.connect(_toggle_prep)
	hud.preset_clicked.connect(_apply_preset)
	hud.group_card_clicked.connect(func(gid: int, additive: bool) -> void: select_group_by_id(gid, additive))
	hud.select_all_clicked.connect(select_all)
	hud.hold_clicked.connect(func() -> void:
		var sel := selected_groups()
		if not sel.is_empty(): sim.cmd_hold(sel); _play_sfx("order")
	)
	hud.disengage_clicked.connect(_do_disengage)
	hud.withdraw_clicked.connect(func() -> void:
		var sel := selected_groups()
		if not sel.is_empty(): sim.cmd_withdraw(sel); _play_sfx("order")
	)
	hud.cancel_clicked.connect(func() -> void:
		var sel := selected_groups()
		if not sel.is_empty(): sim.cmd_cancel(sel); _play_sfx("order")
	)
	hud.toggle_gait_clicked.connect(_toggle_gait)
	hud.cycle_formation_clicked.connect(_cycle_formation)
	hud.spring_ambush_clicked.connect(_spring_ambush)
	hud.pause_toggled.connect(func() -> void: set_paused(not paused))
	hud.speed_cycled.connect(_cycle_speed)
	hud.end_raid_clicked.connect(func() -> void: sim.finish_raid_early())
	hud.replay_clicked.connect(func(new_s: bool) -> void:
		if new_s: _seed += 37
		start_scenario(_scenario_id, _seed, false)
		hud.show_menu(false)
		hud.show_toast("Seed %d ready — plan your battle!" % _seed, 3.0)
	)
	hud.next_scenario_clicked.connect(func() -> void:
		var ids := ScenarioConfig2D.list_ids()
		var idx := (ids.find(_scenario_id) + 1) % ids.size()
		start_scenario(ids[idx], _seed, false)
		hud.show_menu(false)
		hud.show_toast(str(sim.scenario.get("title", "")), 3.6)
	)
	hud.resume_clicked.connect(func() -> void: set_paused(false))
	hud.campaign_return_clicked.connect(func() -> void: returned.emit())
	hud.campaign_abandon_clicked.connect(func() -> void: sim.finish_raid_early())

func _setup_audio() -> void:
	var cues := [
		"order", "order_done", "horn", "rally", "clash", "shield_block",
		"crit_cleave", "kill_drop", "rout", "disengage", "trap_snap",
		"free_prisoner", "sling", "loot", "invalid",
	]
	for k in cues:
		var path := "res://assets/audio/%s.wav" % k
		if not ResourceLoader.exists(path): continue
		var ap := AudioStreamPlayer.new()
		ap.stream = load(path)
		ap.volume_db = -10.0 if k in ["clash", "sling", "shield_block"] else (-7.5 if k in ["crit_cleave", "kill_drop"] else -5.5)
		add_child(ap)
		_sfx_players[k] = ap
		_sfx_cd[k] = 0.0

func _play_sfx(kind: String) -> void:
	if not _sfx_players.has(kind): return
	var min_cd := 0.13 if kind in ["clash", "sling", "shield_block", "crit_cleave", "kill_drop"] else 0.05
	if float(_sfx_cd.get(kind, 0.0)) > 0.0: return
	_sfx_cd[kind] = min_cd
	var ap: AudioStreamPlayer = _sfx_players[kind]
	ap.pitch_scale = randf_range(0.93, 1.08)
	ap.play()

func start_with_seed(p_seed: int, keep_preps := false) -> void:
	start_scenario(_scenario_id, p_seed, keep_preps)

## BENCHMARK ONLY: the convoy ambush at 25 / 75 / 150 people (performance runs and sprite/unit tests).
func start_benchmark(people: int, p_seed := 147) -> void:
	_seed = p_seed
	_scenario_id = "convoy_ambush"
	paused = false
	sim_speed = 1.0
	_sim_acc = 0.0
	sim.start_new(_seed, false, "", ScenarioConfig2D.benchmark(map, people))
	map_renderer.sync_preparations(planner.selected)
	battle_renderer.clear_battlefield_fx()
	hud.rebuild_prep_drawer(sim.scenario, planner)
	select_group_by_id(1, false)

func start_scenario(p_scenario_id: String, p_seed: int, keep_preps := false) -> void:
	if not _imported_data.is_empty() and p_scenario_id == str(_imported_data.get("id", "")):
		start_custom_scenario(ScenarioSource2D.battle_scenario(_imported_data, map), p_seed)
		return
	_scenario_id = p_scenario_id
	_seed = p_seed
	paused = false
	sim_speed = 1.0
	_sim_acc = 0.0
	_hitstop_t = 0.0
	sim.start_new(_seed, keep_preps, _scenario_id)
	_after_scenario_start()

## Imports a toolkit scenario. The map data is already applied in _ready; this only rebuilds the battle.
func start_custom_scenario(p_scenario: Dictionary, p_seed := 147) -> void:
	_scenario_id = str(p_scenario.get("id", "imported"))
	_seed = p_seed
	paused = false
	sim_speed = 1.0
	_sim_acc = 0.0
	_hitstop_t = 0.0
	sim.start_new(_seed, false, "", p_scenario)
	_after_scenario_start()

func _after_scenario_start() -> void:
	map_renderer.sync_preparations(planner.selected)
	battle_renderer.clear_battlefield_fx()
	if hud != null:
		hud.hide_end_screen()
	hud.rebuild_prep_drawer(sim.scenario, planner)
	cam.frame(sim.scenario.get("camera_focus", Vector2(EaglesRoadMap.W_PX * 0.45, EaglesRoadMap.H_PX * 0.5)), float(sim.scenario.get("camera_zoom", 2.1)))
	select_group_by_id(1, false)

## Plays the frozen encounter: scenario from the request, the company's warriors as soldiers, sky from the world.
func _begin_campaign() -> void:
	var adapted := BattleRequestAdapter.to_scenario(campaign_request, map)
	if not adapted["ok"]:
		push_error("encounter refused by the battle adapter: %s" % str(adapted["errors"]))
		encounter_failed.emit(adapted["errors"])
		return
	_campaign = true
	_seed = int(campaign_request.seed)
	_scenario_id = str(adapted["scenario"]["id"])
	paused = false
	sim_speed = 1.0
	_sim_acc = 0.0
	_hitstop_t = 0.0
	sim.start_new(_seed, false, "", adapted["scenario"])
	if campaign_rules.has("valley") and campaign_request.initiative == "prepared":
		for group in sim.rom_groups:
			group.morale = maxf(0, group.morale - float(campaign_rules.valley.shock))
	map_renderer.set_sky(int(adapted["sky"]))
	map_renderer.sync_preparations(planner.selected)
	battle_renderer.clear_battlefield_fx()
	hud.set_campaign_mode(true)
	hud.show_menu(false)
	hud.hide_end_screen()
	hud.rebuild_prep_drawer(sim.scenario, planner)
	cam.frame(sim.scenario.get("camera_focus", Vector2(EaglesRoadMap.W_PX * 0.45, EaglesRoadMap.H_PX * 0.5)), float(sim.scenario.get("camera_zoom", 2.1)))
	select_group_by_id(1, false)
	hud.show_toast(str(sim.scenario.get("subtitle", "")), 4.0)
	if not bool(adapted["prep_allowed"]):
		_begin_ambush()

func _begin_ambush() -> void:
	if sim.mode != "prep": return
	paused = false
	sim.begin_battle()
	if campaign_rules.has("valley") and campaign_request.initiative == "prepared":
		hud.show_toast("Surprise!   −%d Roman morale" % campaign_rules.valley.shock, 3.0)
	_play_sfx("horn")
	cam.add_shake(0.28)

func _toggle_prep(anchor_id: String) -> void:
	if sim.mode != "prep": return
	var res := planner.toggle(anchor_id)
	map_renderer.sync_preparations(planner.selected)
	sim._update_concealment()
	_play_sfx("order" if res["ok"] else "invalid")
	hud.show_toast(str(res["reason"]), 2.4)

func _apply_preset(ids: Array) -> void:
	if sim.mode != "prep": return
	planner.apply_ids(ids)
	map_renderer.sync_preparations(planner.selected)
	sim._update_concealment()
	_play_sfx("order")
	hud.show_toast("Tactical plan loaded (%d/%d pts used)." % [planner.spent(), G4Planner2D.BUDGET], 2.5)

func _spring_ambush() -> void:
	if sim.spring_ambush():
		_play_sfx("rally" if sim.rally_cd > 12.0 else "horn")
		cam.add_shake(0.42)

func _do_disengage() -> void:
	var sel := selected_groups()
	if not sel.is_empty() and sim.cmd_disengage(sel):
		_play_sfx("disengage")

func _toggle_gait() -> void:
	var sel := selected_groups()
	if sel.is_empty(): return
	var any_walk := false
	for g in sel:
		if not g.gait_run: any_walk = true
	for g in sel:
		g.gait_run = any_walk
	_play_sfx("order")

func _cycle_formation() -> void:
	var sel := selected_groups()
	if sel.is_empty(): return
	var nxt := (int(sel[0].formation) + 1) % 3
	for g in sel:
		g.formation = nxt
	_play_sfx("order")
	var mods := Formation2D.formation_mods(nxt)
	hud.show_toast("%s — %s" % [Formation2D.formation_name(nxt), str(mods["short_desc"])], 2.4)

func _cycle_speed() -> void:
	if is_equal_approx(sim_speed, 1.0): sim_speed = 2.0
	elif is_equal_approx(sim_speed, 2.0): sim_speed = 0.5
	else: sim_speed = 1.0

func set_paused(p: bool) -> void:
	paused = p

# ─────────────────────────── Selection Helpers ───────────────────────────

func selected_groups() -> Array[BattleSim2D.Group2D]:
	var out: Array[BattleSim2D.Group2D] = []
	for g in sim.lus_groups:
		if g.selected and g.alive_count() > 0:
			out.append(g)
	return out

func select_group_by_id(gid: int, additive: bool) -> void:
	for g in sim.lus_groups:
		if g.id == gid:
			if additive: g.selected = not g.selected
			else:
				for o in sim.lus_groups: o.selected = false
				g.selected = true
			return

func select_all() -> void:
	for g in sim.lus_groups:
		g.selected = (g.alive_count() > 0)

func deselect_all() -> void:
	for g in sim.lus_groups:
		g.selected = false

# ─────────────────────────── Simulation Events & Game Feel ───────────────────────────

func _on_sim_event(kind: String, pos: Vector2, text: String) -> void:
	match kind:
		"order": _play_sfx("order")
		"order_done": _play_sfx("order_done")
		"horn":
			_play_sfx("horn")
			cam.add_shake(0.32)
			var short_h := "AMBUSH!" if text.contains("AMBUSH") else ("RELIEF!" if text.contains("RELIEF") else "ALARM!")
			battle_renderer.add_floater(pos, short_h, Color(0.98, 0.80, 0.36))
			hud.show_toast(text, 3.6)
		"rally":
			_play_sfx("rally")
			cam.add_shake(0.28)
			battle_renderer.add_floater(pos, "RALLY!", Color(0.98, 0.86, 0.40))
			hud.show_toast(text, 3.4)
		"disengage":
			_play_sfx("disengage")
			battle_renderer.add_floater(pos, "BREAK AWAY!", Color(0.76, 0.92, 0.78))
			hud.show_toast(text, 2.4)
		"clash": _play_sfx("clash")
		"shield_block": _play_sfx("shield_block")
		"crit_cleave":
			_play_sfx("crit_cleave")
			cam.add_shake(0.14)
			if _hitstop_t <= 0.0:
				_hitstop_t = 0.024
		"kill_drop": _play_sfx("kill_drop")
		"sling": _play_sfx("sling")
		"loot":
			_play_sfx("loot")
			var short_l := "SECURED!" if text.contains("secured") else ("+1 ARMS!" if text.contains("Arms") else "+1 PROVISION!")
			battle_renderer.add_floater(pos, short_l, Color(0.98, 0.88, 0.38))
			hud.show_toast(text, 3.0)
		"free_prisoner":
			_play_sfx("free_prisoner")
			cam.add_shake(0.22)
			battle_renderer.add_floater(pos, "CAPTIVES FREED!", Color(0.56, 0.96, 0.62))
			hud.show_toast(text, 3.6)
		"trap":
			_play_sfx("trap_snap")
			cam.add_shake(0.30)
			var short_t := "LURED!" if text.contains("lured") else "STALLED!"
			battle_renderer.add_floater(pos, short_t, Color(0.96, 0.72, 0.32))
			hud.show_toast(text, 3.4)
		"rout":
			_play_sfx("rout")
			cam.add_shake(0.28)
			if text.contains("Centurion"):
				_hitstop_t = 0.045
				battle_renderer.add_floater(pos, "OFFICER SLAIN!", Color(0.98, 0.74, 0.26))
			else:
				battle_renderer.add_floater(pos, "ROUTED!", Color(0.62, 0.94, 0.64))
			hud.show_toast(text, 3.2)
		"warn":
			_play_sfx("invalid")
			cam.add_shake(0.35)
			var short_w := "VIRIATO FALLEN!" if text.contains("Viriato") else ("BURNED!" if text.contains("burned") else "ESCAPED!")
			battle_renderer.add_floater(pos, short_w, Color(0.96, 0.42, 0.34))
			hud.show_toast(text, 3.6)
		"info", "battle_start":
			if not text.is_empty():
				hud.show_toast(text, 3.4)

func _on_battle_ended(result: Dictionary) -> void:
	paused = false
	if _campaign:
		_canonical = BattleResultAdapter.to_result(sim, campaign_request, campaign_rules)
		_enrich_end_screen(result, _canonical)
		hud.show_end_screen(result)
		encounter_finished.emit(_canonical)     # the campaign applies it once and saves; the screen below is only a report
		return
	hud.show_end_screen(result)

## The end screen must show what the campaign will really apply (its XP, its loot), not the prototype's own tallies.
func _enrich_end_screen(res: Dictionary, canon: Dictionary) -> void:
	var by_wid := {}
	for w: Dictionary in canon["warriors"]:
		by_wid[w["id"]] = w
	var wid_of := {}
	var xp_before := {}
	var rank_before := {}
	for u in sim.units:
		if u.warrior_id != "":
			wid_of[u.id] = u.warrior_id
	for w: Dictionary in campaign_request.sides[0].warriors:
		xp_before[w.id] = int(w.xp)
	var ranks: Array = campaign_rules.xp.ranks
	var rank_of := func(xp: int) -> String:
		var best: String = ranks[0].id
		for r: Dictionary in ranks:
			if xp >= int(r.xp):
				best = r.id
		return best
	var leveled := 0
	for row: Dictionary in res.get("roster_aftermath", []):
		var wid: String = wid_of.get(int(row["id"]), "")
		if wid == "" or not by_wid.has(wid):
			continue
		var cw: Dictionary = by_wid[wid]
		row["xp_gained"] = int(cw["xp_gained"])
		row["status"] = {"fit": "alive", "wounded": "wounded", "dead": "fallen"}[cw["status"]]
		var before := int(xp_before.get(wid, 0))
		var up: bool = cw["status"] != "dead" and rank_of.call(before + int(cw["xp_gained"])) != rank_of.call(before)
		row["leveled_up"] = up
		row["veterancy"] = rank_of.call(before + int(cw["xp_gained"]))
		if up: leveled += 1
	var dead := 0
	var hurt := 0
	var xp := 0
	for w: Dictionary in canon["warriors"]:
		dead += 1 if w["status"] == "dead" else 0
		hurt += 1 if w["status"] == "wounded" else 0
		xp += int(w["xp_gained"])
	var killed := 0
	for g: Dictionary in canon["roman_groups"]:
		killed += int(g["dead"])
	var loot := {}
	for l: Dictionary in canon["loot"]:
		loot[l["kind"]] = int(loot.get(l["kind"], 0)) + 1
	var loot_text := "none"
	if not loot.is_empty():
		var parts := []
		for k in loot:
			parts.append("%d %s" % [loot[k], k])
		loot_text = ", ".join(parts)
	var cargo_text := ""
	if str(canon["cargo"]["disposition"]) == "captured":
		cargo_text = "   ·   Cargo carried off: %d of %d loads" % [int(canon["telemetry"]["loads_secured"]), int(canon["telemetry"]["loads_total"])]
	res["campaign_text"] = "Outcome for the campaign: %s   ·   Romans killed: %d%s
Fallen: %d   ·   Wounded: %d   ·   Experience: +%d (%d promoted)   ·   Spoils: %s" % [
		str(canon["outcome"]).to_upper(), killed, cargo_text, dead, hurt, xp, leveled, loot_text]

# ─────────────────────────── Main Loop ───────────────────────────

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	for k in _sfx_cd:
		if float(_sfx_cd[k]) > 0.0:
			_sfx_cd[k] = maxf(0.0, float(_sfx_cd[k]) - dt)

	var pan := Vector2.ZERO
	if not hud.is_menu_open():
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan.x += 1.0
	cam.step(dt, pan, Input.is_key_pressed(KEY_SHIFT))

	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - dt)
	elif sim.mode == "battle" and not paused and not hud.is_menu_open():
		_sim_acc += dt * sim_speed
		var steps := 0
		while _sim_acc >= BattleSim2D.FIXED_DT and steps < 8:
			sim.step(BattleSim2D.FIXED_DT)
			_sim_acc -= BattleSim2D.FIXED_DT
			steps += 1

	_update_hover()
	var upos: Array = []
	for s in sim.units:
		if s.alive and not s.extracted: upos.append(s.pos)
	map_renderer.update_visuals(dt, upos)
	battle_renderer.tick(dt)
	hud.sync(sim, planner, paused, sim_speed, dt)

func _update_hover() -> void:
	var mp := get_viewport().get_mouse_position()
	if hud.is_pointer_over_ui(mp):
		battle_renderer.hovered_anchor_id = ""
		battle_renderer.hovered_rom_group = null
		battle_renderer.hovered_cart = null
		battle_renderer.hovered_cache = null
		battle_renderer.hovered_pen = null
		return
	var wp := cam.screen_to_world(mp)
	battle_renderer.hovered_anchor_id = _pick_prep_anchor(wp) if sim.mode == "prep" else ""
	battle_renderer.hovered_cart = _pick_cart(wp)
	battle_renderer.hovered_cache = _pick_cache(wp)
	battle_renderer.hovered_pen = _pick_pen(wp)
	battle_renderer.hovered_rom_group = _pick_roman_group(wp) if (battle_renderer.hovered_cart == null and battle_renderer.hovered_cache == null and battle_renderer.hovered_pen == null) else null

# ─────────────────────────── Input Handling ───────────────────────────

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var kc := (ev as InputEventKey).keycode
		if kc == KEY_F3: hud.toggle_perf(); return
		if kc == KEY_F6:
			set_sky((map_renderer.sky + 1) % 3); return
		if kc == KEY_F7:
			set_sprite_px(24 if battle_renderer.sprite_px == 32 else 32); return
		if kc == KEY_F1: hud.toggle_help(); return
		if hud.is_menu_open():
			if kc == KEY_ESCAPE: hud.toggle_pause_modal()
			return
		match kc:
			KEY_SPACE: set_paused(not paused); return
			KEY_ENTER, KEY_KP_ENTER:
				if sim.mode == "prep": _begin_ambush(); return
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				select_group_by_id(kc - KEY_1 + 1, Input.is_key_pressed(KEY_SHIFT)); return
			KEY_6: select_all(); return
			KEY_B: _spring_ambush(); return
			KEY_E: _do_disengage(); return
			KEY_H:
				var s1 := selected_groups()
				if not s1.is_empty(): sim.cmd_hold(s1); _play_sfx("order")
				return
			KEY_R:
				var s2 := selected_groups()
				if not s2.is_empty(): sim.cmd_withdraw(s2); _play_sfx("order")
				return
			KEY_X, KEY_BACKSPACE:
				var s3 := selected_groups()
				if not s3.is_empty(): sim.cmd_cancel(s3); _play_sfx("order")
				return
			KEY_G: _toggle_gait(); return
			KEY_TAB: _cycle_formation(); return
			KEY_ESCAPE:
				if not selected_groups().is_empty(): deselect_all()
				else: set_paused(true); hud.toggle_pause_modal()
				return

	if hud.is_menu_open(): return
	if cam.handle_input(ev): return

	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and hud.is_pointer_over_ui(mb.position): return
		var wp := cam.screen_to_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_lmb_down = true; _lmb_start = mb.position; _lmb_marquee = false
			elif _lmb_down:
				_lmb_down = false
				if _lmb_marquee: _finish_marquee(_lmb_start, mb.position, Input.is_key_pressed(KEY_SHIFT))
				else: _handle_left_click(wp, Input.is_key_pressed(KEY_SHIFT))
				_lmb_marquee = false; hud.set_marquee(false, Rect2())
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_down = true; _rmb_anchor = wp; _rmb_heading = NAN; _rmb_dragging = false
			elif _rmb_down:
				_rmb_down = false
				_finish_right_order(_rmb_anchor, wp, _rmb_dragging)
				_rmb_dragging = false; battle_renderer.preview_active = false; battle_renderer.preview_layouts.clear()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _lmb_down and mm.position.distance_to(_lmb_start) > 10.0:
			_lmb_marquee = true
			hud.set_marquee(true, Rect2(_lmb_start, mm.position - _lmb_start).abs())
		if _rmb_down and sim.mode == "battle":
			var wp := cam.screen_to_world(mm.position)
			var dv := wp - _rmb_anchor
			if dv.length() > 8.0:
				_rmb_dragging = true
				_rmb_heading = atan2(dv.y, dv.x)
				var sel := selected_groups()
				if not sel.is_empty():
					battle_renderer.preview_active = true
					battle_renderer.preview_layouts = Formation2D.layout_multi_group(sel, _rmb_anchor, _rmb_heading, nav)

func _handle_left_click(wp: Vector2, additive: bool) -> void:
	if sim.mode == "prep":
		var aid := _pick_prep_anchor(wp)
		if aid != "": _toggle_prep(aid); return
	var g := _pick_lus_group(wp)
	if g != null: select_group_by_id(g.id, additive)
	elif not additive: deselect_all()

func _finish_marquee(a: Vector2, b: Vector2, additive: bool) -> void:
	var sr := Rect2(a, b - a).abs()
	if not additive: deselect_all()
	for g in sim.lus_groups:
		if g.alive_count() == 0: continue
		for s in g.alive_members():
			if sr.has_point(cam.world_to_screen(s.pos)):
				g.selected = true; break

func _finish_right_order(anchor: Vector2, release_wp: Vector2, dragged: bool) -> void:
	var sel := selected_groups()
	if sel.is_empty(): return
	if sim.mode == "prep":
		var res := sim.place_group_prep(sel[0], anchor)
		battle_renderer.flash_click(anchor, res["valid"], str(res["reason"]))
		_play_sfx("order" if res["valid"] else "invalid")
		return

	if not dragged:
		var cart := _pick_cart(anchor)
		if cart != null:
			sim.cmd_loot_cart(sel, cart); battle_renderer.flash_click(cart.pos, true); return
		var pen := _pick_pen(anchor)
		if pen != null:
			sim.cmd_free_prisoners(sel, pen); battle_renderer.flash_click(pen.pos, true); return
		var ca := _pick_cache(anchor)
		if ca != null:
			sim.cmd_loot_cache(sel, ca); battle_renderer.flash_click(ca.pos, true); return
		var rg := _pick_roman_group(anchor)
		if rg != null:
			sim.cmd_attack(sel, rg, false); battle_renderer.flash_click(rg.centroid(), true); return
		for ex: Dictionary in map.exits:
			if (ex["rect"] as Rect2).grow(14.0).has_point(anchor):
				sim.cmd_withdraw(sel, ex["center"]); battle_renderer.flash_click(ex["center"], true); return

	var heading := atan2(release_wp.y - anchor.y, release_wp.x - anchor.x) if dragged else NAN
	var queue := Input.is_key_pressed(KEY_CTRL)
	var res := sim.cmd_move(sel, anchor, heading, false, queue)
	battle_renderer.flash_click(anchor, res["ok"], str(res["reason"]))
	if not res["ok"]: _play_sfx("invalid")

# ─────────────────────────── Picking Queries ───────────────────────────

func _pick_prep_anchor(wp: Vector2) -> String:
	var best := ""; var bd := 24.0
	for anc: Dictionary in planner.anchors:
		var d := wp.distance_to(anc["pos"])
		if d < bd: bd = d; best = str(anc["id"])
	return best

func _pick_lus_group(wp: Vector2) -> BattleSim2D.Group2D:
	var best: BattleSim2D.Group2D = null; var bd := 24.0
	for g in sim.lus_groups:
		for s in g.alive_members():
			var d := wp.distance_to(s.pos - Vector2(0, 6))
			if d < bd: bd = d; best = g
	return best

func _pick_roman_group(wp: Vector2) -> BattleSim2D.Group2D:
	var best: BattleSim2D.Group2D = null; var bd := 24.0
	for rg in sim.rom_groups:
		if not rg.spawned: continue
		for s in rg.alive_members():
			var d := wp.distance_to(s.pos - Vector2(0, 6))
			if d < bd: bd = d; best = rg
	return best

func _pick_cart(wp: Vector2) -> BattleSim2D.SupplyCart:
	for c in sim.carts:
		if not c.escaped and wp.distance_to(c.pos - Vector2(0, 6)) < 24.0:
			return c
	return null

func _pick_cache(wp: Vector2) -> BattleSim2D.SupplyCache:
	for ca in sim.caches:
		if ca.bundles > 0 and wp.distance_to(ca.pos) < 22.0:
			return ca
	return null

func _pick_pen(wp: Vector2) -> BattleSim2D.PrisonerPen:
	for pen in sim.prisoner_pens:
		if not pen.freed and wp.distance_to(pen.pos) < 26.0:
			return pen
	return null
