extends SceneTree
## Exercise the same scene, menu Play command and factory used on the PC.
## --verify runs without a GPU. --measure samples the renderer on the local machine.

var game
var failures: Array[String] = []
var data := {}
var path := ""
var setups := 0
var receipts := 0
var finished := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
		push_error(label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--report="): path = arg.trim_prefix("--report=")
	var diagnostic := "--slice-public" in args
	game = load("res://scenes/main.tscn").instantiate()
	game.battlefield_ready.connect(func(): setups += 1)
	root.add_child(game)
	data = {"diagnostic": diagnostic, "roster": game.battlefield_report}
	if setups != 1:
		_check(false, "Initial roster rejected")
		_finish()
		return
	_check(game.shell.screen == GameShell.MENU and game.is_paused(), "Opening menu")
	game.shell.start_play()
	var m: Match = game.match_node
	var report: Dictionary = game.battlefield_report
	_check(setups == 2 and report == data.roster, "Repeatable Play")
	_check(m.seed_v == 3 and m.phase == "place" and not game.is_paused(), "Deployment")
	_check(m.combat_mode == Match.COMBAT_MODE_CORE_CP5 and m.lusitanian_heavy, "CP5 and LH")
	_check(m.agents.size() == 46 and m.cart != null and report.oxen == 2, "Starting convoy and agents")
	for id in game.BattlefieldCheck.REQUIRED:
		_check(report.requested.get(id, 0) > 0, "Roster " + id)
	if diagnostic:
		_check(report.approved.is_empty() and report.issues.has("draft_ox_v1"), "Public diagnostic only")
		for id in game.BattlefieldCheck.REQUIRED:
			_check(report.issues.has(id), "Missing warning for " + id)
	else:
		_check(report.issues.is_empty() and report.requested == report.approved, "Live models")
	if failures.is_empty():
		if "--measure" in args:
			await _measure()
			_check(data.get("views", {}).size() == 3, "Incomplete measurements")
		else:
			_verify()
			_check(finished == 1, "Incomplete playtest checks")
	_finish()

func _verify() -> void:
	var m: Match = game.match_node
	var cart := m.cart
	_check(game.vegetation.blockers.size() == 469, "Granite blockers")
	var source := Vector2(10, game.valley.road_z(10))
	var dest := Vector2(200, game.valley.road_z(200))
	var route: PackedVector2Array = game.nav.find_path(source, dest)
	_check(route.size() > 0 and route[-1].distance_to(dest) < 0.1, "Road crossing")
	for point in route:
		_check(game.nav.passable(point.x, point.y) and game.nav.reachable(point.x, point.y), "Route cell")
	data.road_points = route.size()
	data.camera = _camera()
	m.begin_battle()
	_check(m.phase == "battle" and cart._wheels.size() >= 2 and cart._yoke != null, "Cart")
	var start := cart.station
	var rotation: float = cart._wheels.front().rotation.x
	for state in ["Walk", "Idle"]:
		cart.escort.order = "march" if state == "Walk" else "hold"
		cart.tick(0.1)
		_check(cart.moving == (state == "Walk"), "Motion " + state)
		for ox in cart._oxen:
			var player := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
			_check(player != null and player.current_animation == state, "Ox " + state)
			if not player: continue
			var before := player.current_animation_position
			player.advance(0.1)
			_check(not is_equal_approx(before, player.current_animation_position), "Frozen " + state)
	_check(cart.station > start and not is_equal_approx(rotation, cart._wheels.front().rotation.x), "Wheels")
	# Test signal payloads on this disposable match only. Never log synthetic playtest outcomes.
	game.presentation_events.connect(func(batch):
		receipts += 1
		batch[0]["tick"] = 100)
	var events: Array[CombatEvent] = [CombatEvent.new()]
	m.combat_events_emitted.emit(events)
	_check(receipts == 1 and events[0].tick == 0, "Detached CP5 event")
	game.battle_finished.connect(func(stats, match_seed, mode):
		finished += 1
		_check(match_seed == 3 and mode == Match.COMBAT_MODE_CORE_CP5, "Result metadata")
		stats["secured"] = 42)
	game._logged = true
	for agent in m.agents:
		if agent.side == "lus": agent.gone = true
	m._check_end()
	_check(finished == 1 and m.stats.secured == 0 and m.stats.outcome == ScenarioConfig.OUTCOME_DEFEAT
		and game.hud.end_panel.visible, "Detached defeat result")

func _camera() -> Dictionary:
	# Use the transforms registered at placement. The headless MultiMesh driver returns identities.
	var hero: Agent = game._hero()
	var saved := hero.position
	var cam: Camera3D = game.cam
	var rig: ThirdPerson = game.tp
	rig.hero = hero
	rig.pitch = 0.08
	var counts := {"cork_oak": 0, "iberian_oak": 0, "granite_boulder": 0, "granite_outcrop": 0}
	var seen := {}
	var blocked := 0
	var below := 0
	for entries in game.vegetation.camera_obstacles.cells.values():
		for entry: Dictionary in entries:
			if counts[entry.id] >= 80: continue
			var inv: Transform3D = entry.inv
			var p := inv.affine_inverse().origin
			if seen.has(p) or p.x < 12 or p.x > 226 or p.z < 10 or p.z > 150: continue
			seen[p] = true
			for j in 8:
				rig.yaw = TAU * j / 8.0
				var look := Vector3(sin(rig.yaw), 0, cos(rig.yaw))
				var side := Vector3(-look.z, 0, look.x) * rig.SHOULDER
				var foot := p + look * 2.7 - side
				if not game.nav.reachable(foot.x, foot.z): continue
				foot.y = game.terrain.height_at(foot.x, foot.z)
				hero.position = foot
				rig._dist = rig.DIST
				rig.place(1.0 / 60, cam)
				var eye := cam.global_position
				var pivot := foot + side + Vector3.UP * rig.PIVOT_H
				if entry.mesh.intersect_segment(inv * pivot, inv * eye): blocked += 1
				if not eye.is_finite() or eye.y < game.terrain.height_at(eye.x, eye.z) + 0.399: below += 1
				counts[entry.id] += 1
	hero.position = saved
	for id in counts: _check(counts[id] > 0, "Missing camera samples " + id)
	_check(blocked == 0 and below == 0, "Obstructed camera")
	return {"samples": counts, "occluded": blocked, "below_ground": below}

func _measure() -> void:
	var gpu := RenderingServer.get_video_adapter_name()
	var software := "llvmpipe" in gpu.to_lower() or "swiftshader" in gpu.to_lower()
	data.device = gpu
	data.software = software
	data.size = str(root.size)
	data.quality = game.atmosphere.preset
	data.build_ms = game.build_ms
	data.views = {}
	game.match_node.begin_battle()
	for view in ["aerial", "tactical", "third_person"]:
		if view == "third_person":
			game._toggle_third()
			_check(game.tp.active, "Third person")
		else:
			game._frame_view(0 if view == "aerial" else 1)
		for i in (2 if software else 30): await RenderingServer.frame_post_draw
		var samples := PackedFloat64Array()
		var start := Time.get_ticks_usec()
		var prev := start
		for i in (3 if software else 180):
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append((now - prev) / 1000.0)
			prev = now
		samples.sort()
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_check(calls > 0, "No draw calls for " + view)
		var metrics := {"frames": samples.size(), "draw_calls_last": calls}
		if not software:
			metrics["fps"] = samples.size() * 1e6 / (prev - start)
			metrics["p50_ms"] = samples[samples.size() / 2]
			metrics["p95_ms"] = samples[ceili(0.95 * samples.size()) - 1]
		data.views[view] = metrics
		print(view, " ", metrics)
	game._leave_third()

func _finish() -> void:
	data.failures = failures
	data.ok = failures.is_empty()
	print("TRIBOLA_CHECK ", JSON.stringify(data))
	if path != "":
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not file:
			quit(3)
			return
		file.store_string(JSON.stringify(data, "  ") + "\n")
		file.close()
	game.queue_free()
	await process_frame
	quit(0 if data.ok else 4)
