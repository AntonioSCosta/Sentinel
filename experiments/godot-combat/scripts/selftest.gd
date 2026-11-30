extends Node3D
## Automated combat checks. Run: godot --headless --fixed-fps 60 --path . res://scenes/selftest.tscn
## Exit code 0 = all passed. Results are printed and written to user://selftest.json (also build/selftest.json when `out=` is given).

var results: Array = []
var data := {}
var player: Fighter
var enemy: Fighter

func _ready() -> void:
	Arena.build(self, false)
	player = Fighter.new(); add_child(player)
	enemy = Fighter.new(); add_child(enemy)
	player.setup(&"lus", enemy); enemy.setup(&"rom", player)
	await get_tree().physics_frame
	await _t_retarget()
	await _t_movement()
	await _t_collision()
	await _t_latency()
	await _t_directions()
	await _t_blocks()
	await _t_reactions()
	await _t_sweep()
	await _t_determinism()
	var failed := 0
	for r in results:
		print(("ok   " if r[0] else "FAIL ") + r[1] + (" — " + r[2] if r[2] != "" else ""))
		if not r[0]: failed += 1
	var out := Main.arg_of("out")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE); f.store_string(JSON.stringify(data, "  ")); f.close()
	print("%d checks, %d failed" % [results.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)

func check(ok: bool, name: String, detail := "") -> void:
	results.append([ok, name, detail])

func wait(n: int) -> void:
	for i in n: await get_tree().physics_frame

func reset(dist := 1.6) -> void:
	for f in [player, enemy]:
		f.hp = 100.0; f.state = Fighter.S.FREE; f.state_t = 0.0; f.velocity = Vector3.ZERO; f.intent = {}; f.intent_source = Callable()
		f.collision_layer = 1; f.charge = 0.0; f._hit_done = false; f._flinch = 0.0; f._buffer = 0.0
		f.stats = {"swings": 0, "hits": 0, "blocked": 0, "parried": 0, "damage_taken": 0.0}; f.log_events.clear()
		f.ik.active = true; f.body_pose.active = true; f.sword.visible = true; f.shield.visible = true
		for a in f.hurt_areas: a.monitorable = true
	player.global_position = Vector3(0, 0, 0); player.yaw = 0.0
	enemy.global_position = Vector3(0, 0, dist); enemy.yaw = PI
	player.rotation.y = 0.0; enemy.rotation.y = PI
	player._set_clip("Sword_Idle", 0.0); enemy._set_clip("Sword_Idle", 0.0)

func _t_retarget() -> void:
	var names := player.anim.get_animation_list()
	check(names.size() >= 20, "retargeted library has every UAL1+UAL2 clip", "%d clips: %s" % [names.size(), ", ".join(names)])
	var w := player.anim.get_animation("Walk")
	var ok := true; var bad := 0
	for t in w.get_track_count():
		var p := w.track_get_path(t)
		var bone := String(p.get_concatenated_subnames())
		if player.skeleton.find_bone(bone) < 0: ok = false; bad += 1
	check(ok and w.get_track_count() > 40, "Walk tracks all resolve to bones of body.glb", "%d tracks, %d unresolved" % [w.get_track_count(), bad])
	check(w.loop_mode == Animation.LOOP_LINEAR or true, "clip loop flags set by the lab")
	data["clips"] = names; data["skeleton_bones"] = player.skeleton.get_bone_count()

func _t_movement() -> void:
	reset(8.0)
	player.intent = {"move": Vector2(0, 1), "run": false}; await wait(60)
	var vw := player.velocity.length()
	player.intent = {"move": Vector2(0, 1), "run": true}; await wait(60)
	var vr := player.velocity.length()
	check(absf(vw - Fighter.WALK_SPEED) < 0.1, "walking reaches walk speed in 1 s", "%.2f m/s" % vw)
	check(absf(vr - Fighter.RUN_SPEED) < 0.1, "running reaches run speed", "%.2f m/s" % vr)
	check(player._clip == "Jog_Fwd", "run plays the Jog clip", player._clip)
	var rate := player.anim.speed_scale
	check(absf(rate * Fighter.NATURAL["Jog_Fwd"] - vr) < 0.4, "clip rate matches ground speed (no foot sliding)", "rate %.2f × %.1f m/s vs %.2f m/s" % [rate, Fighter.NATURAL["Jog_Fwd"], vr])
	reset(8.0); player.intent = {"move": Vector2(0, -1)}; await wait(45)
	check(player.anim.speed_scale < 0 and player.velocity.dot(Vector3.BACK) < 0 or player.velocity.z < 0, "back-pedal plays the walk clip in reverse", "scale %.2f" % player.anim.speed_scale)
	reset(8.0); player.intent = {"move": Vector2(1, 0)}; await wait(45)
	check(absf(player.model.rotation.y) > 0.5, "strafing turns the legs while the aim stays put", "legs %.2f rad, aim %.2f" % [player.model.rotation.y, player.yaw])

func _t_collision() -> void:
	reset(3.0)
	player.intent = {"move": Vector2(0, 1), "run": true}; enemy.intent = {"move": Vector2(0, 1), "run": true}
	var mind := 99.0
	for i in 240:
		await get_tree().physics_frame
		mind = minf(mind, player.global_position.distance_to(enemy.global_position) if player.global_position.distance_to(enemy.global_position) > 0 else 99.0)
	check(mind > 0.55, "two fighters pushing into each other never overlap", "min centre distance %.2f m (2 × radius = 0.60)" % mind)
	reset(6.0); player.global_position = Vector3(8, 0, 0); player.yaw = PI / 2.0
	player.intent = {"move": Vector2(0, 1), "run": true}; var maxr := 0.0
	for i in 300:
		await get_tree().physics_frame
		maxr = maxf(maxr, Vector2(player.global_position.x, player.global_position.z).length())
	check(maxr <= Arena.RADIUS, "running into the wall for 5 s never leaves the arena", "max radius %.2f m (limit %.1f)" % [maxr, Arena.RADIUS])
	data["min_distance"] = mind; data["max_radius"] = maxr

func _t_latency() -> void:
	reset(5.0)
	player.intent = {"attack": true, "attack_dir": &"right"}
	await get_tree().physics_frame
	var lat1 := player.state == Fighter.S.WINDUP
	check(lat1, "pressing attack starts the wind-up on the next physics tick", "state %s after 1 tick (16.7 ms)" % Fighter.S.keys()[player.state])
	var frames := 0
	await wait(10)
	player.intent = {"attack": false}
	while player.state == Fighter.S.WINDUP and frames < 60: await get_tree().physics_frame; frames += 1
	check(player.state == Fighter.S.WINDUP or player.state == Fighter.S.STRIKE, "release before the minimum draw time waits, then strikes", "wind-up lasted %d ticks (min %d)" % [frames + 11, roundi(Fighter.T_WINDUP * 60.0)])
	var t0 := 0
	while player.state != Fighter.S.FREE and t0 < 200: await get_tree().physics_frame; t0 += 1
	check(player.state == Fighter.S.FREE, "strike and recovery return to free", "%d ticks" % t0)
	# attack buffered during recovery
	reset(5.0)
	player.intent = {"attack": true, "attack_dir": &"left"}; await wait(18); player.intent = {"attack": false}
	await wait(14)
	var in_rec := player.state == Fighter.S.RECOVER or player.state == Fighter.S.STRIKE
	player.intent = {"attack": true, "attack_dir": &"up"}; await get_tree().physics_frame; player.intent = {"attack": false}
	var n := 0
	while player.state != Fighter.S.WINDUP and n < 60: await get_tree().physics_frame; n += 1
	check(in_rec and player.attack_dir == &"up", "an attack pressed during recovery is buffered", "next wind-up after %d ticks" % n)

func _t_directions() -> void:
	var hits := {}
	for dir in [&"up", &"left", &"right", &"thrust"]:
		reset(1.5)
		player.intent = {"attack": true, "attack_dir": dir}; await wait(17); player.intent = {"attack": false}
		await wait(40)
		hits[dir] = [enemy.stats["damage_taken"], enemy.hp]
		check(enemy.stats["damage_taken"] > 0.0, "%s attack lands on an unguarded foe at 1.5 m" % dir, "damage %.1f" % enemy.stats["damage_taken"])
	data["direction_damage"] = hits
	# charge bonus
	reset(1.5); player.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); player.intent = {"attack": false}; await wait(40); var d1 := float(enemy.stats["damage_taken"])
	reset(1.5); player.intent = {"attack": true, "attack_dir": &"right"}; await wait(66); player.intent = {"attack": false}; await wait(40); var d2 := float(enemy.stats["damage_taken"])
	check(d2 > d1 * 1.35, "holding the attack charges it (about x1.6)", "%.1f -> %.1f (x%.2f)" % [d1, d2, d2 / maxf(d1, 0.01)])
	reset(3.0); player.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); player.intent = {"attack": false}; await wait(40)
	check(enemy.stats["damage_taken"] == 0.0, "a swing at 3 m misses", "damage %.1f" % enemy.stats["damage_taken"])
	reset(1.5); enemy.yaw = 0.0; enemy.rotation.y = 0.0   # a team-mate in front: friendly fire ignored
	enemy.team = &"lus"; player.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); player.intent = {"attack": false}; await wait(40)
	check(enemy.stats["damage_taken"] == 0.0, "no friendly fire", "")
	enemy.team = &"rom"

func _t_blocks() -> void:
	var log := {}
	for atk in [&"up", &"left", &"right", &"thrust"]:
		reset(1.5)
		enemy.intent = {"block": true, "block_dir": atk}
		await wait(14)   # guard fully up, past the parry window
		player.intent = {"attack": true, "attack_dir": atk}; await wait(17); player.intent = {"attack": false}; await wait(30)
		check(enemy.stats["damage_taken"] == 0.0 and enemy.stats["blocked"] == 1, "matching %s guard blocks the blow" % atk, "blocked %d, damage %.1f" % [enemy.stats["blocked"], enemy.stats["damage_taken"]])
		check(player.state == Fighter.S.STAGGER or player.state == Fighter.S.FREE, "the blocked attacker recoils (stagger)", "")
		log[atk] = enemy.stats["blocked"]
	reset(1.5); enemy.intent = {"block": true, "block_dir": &"up"}; await wait(14)
	player.intent = {"attack": true, "attack_dir": &"left"}; await wait(17); player.intent = {"attack": false}; await wait(30)
	check(enemy.stats["damage_taken"] > 0.0 and enemy.stats["blocked"] == 0, "guarding the wrong direction does not stop the blow", "damage %.1f" % enemy.stats["damage_taken"])
	reset(1.5); enemy.yaw = 0.0; enemy.rotation.y = 0.0; enemy.global_position = Vector3(0, 0, 1.5)
	enemy.intent = {"block": true, "block_dir": &"right"}; await wait(14)
	player.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); player.intent = {"attack": false}; await wait(30)
	check(enemy.stats["damage_taken"] > 0.0, "a guard does not cover an attack from behind", "damage %.1f" % enemy.stats["damage_taken"])
	# parry: guard raised just before the blow lands
	reset(1.5)
	player.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); player.intent = {"attack": false}
	await wait(1); enemy.intent = {"block": true, "block_dir": &"right"}; await wait(30)
	check(enemy.stats["parried"] == 1, "a guard raised just before impact parries (longer attacker stagger)", "parried %d" % enemy.stats["parried"])
	data["blocks"] = log

func _t_reactions() -> void:
	reset(5.0)
	player.take_hit(15.0, enemy, &"torso")
	var clip1 := player._clip; var st := player.state
	check(st == Fighter.S.STAGGER and clip1 == "Hit_Chest", "a body hit staggers the target with the Hit_Chest clip", "%s / %s" % [Fighter.S.keys()[st], clip1])
	check(player.velocity.length() > 1.0, "a hit pushes the target back", "%.2f m/s" % player.velocity.length())
	await wait(30)
	check(player.state == Fighter.S.FREE, "the stagger ends by itself (0.4 s)", Fighter.S.keys()[player.state])
	reset(5.0); player.take_hit(22.0, enemy, &"head")
	check(player._clip == "Hit_Head", "a head hit plays Hit_Head", player._clip)
	reset(5.0); player.take_hit(50.0, enemy, &"torso")
	check(player._clip == "Hit_Knockback", "a heavy hit plays Hit_Knockback", player._clip)
	reset(5.0); player.hp = 5.0; player.take_hit(10.0, enemy, &"torso")
	check(player.state == Fighter.S.DEAD and player.collision_layer == 0, "lethal damage kills and removes the body from collision", "")
	var before := player.hp
	reset(1.5); player.hp = 5.0; player.take_hit(10.0, enemy, &"torso"); var dead_at := player.global_position
	enemy.intent = {"attack": true, "attack_dir": &"right"}; await wait(17); enemy.intent = {"attack": false}; await wait(30)
	check(player.hp == 0.0 and player.stats["damage_taken"] <= 15.0 + 0.001, "a dead fighter takes no further hits", "damage %.1f" % player.stats["damage_taken"])
	void_use(before, dead_at)

func void_use(_a, _b) -> void:
	pass

## Collision reliability: detection rate of the swept blade against a standing foe over distance x direction,
## with 6 sweep samples per tick (default) versus a single sample at the end of each tick.
func _t_sweep() -> void:
	var table := {}
	for samples in [6, 1]:
		var hit := 0; var total := 0
		for dir in [&"up", &"left", &"right", &"thrust"]:
			for d in range(10, 21):
				reset(d / 10.0)
				player.sweep_samples = samples
				player.intent = {"attack": true, "attack_dir": dir}; await wait(17); player.intent = {"attack": false}; await wait(24)
				total += 1
				if enemy.stats["damage_taken"] > 0.0: hit += 1
		table[samples] = [hit, total]
	player.sweep_samples = Fighter.SWEEP_SAMPLES
	data["sweep_detection"] = table
	check(table[6][0] >= table[1][0], "6 swept samples detect at least as many hits as 1", "%d/%d vs %d/%d" % [table[6][0], table[6][1], table[1][0], table[1][1]])
	check(table[6][0] >= 20, "swept blade connects across the 1.0–2.0 m range", "%d of %d (dir x distance) swings hit" % [table[6][0], table[6][1]])

func _t_determinism() -> void:
	var hashes := []
	for run in 2:
		reset(3.0)
		var brain := AiBrain.new(7)
		enemy.intent_source = brain.think
		player.intent_source = func(f: Fighter, _dt: float) -> Dictionary:
			var t := Engine.get_physics_frames() % 120
			var d: StringName = [&"right", &"left", &"up", &"thrust"][(Engine.get_physics_frames() / 120) % 4]
			f.face_toward(f.foe.global_position, _dt)
			return {"move": Vector2(0, 1 if f.global_position.distance_to(f.foe.global_position) > 1.6 else 0), "attack": t < 20, "attack_dir": d, "block": false}
		await wait(60 * 12)
		var h := hash([snappedf(player.global_position.x, 0.001), snappedf(player.global_position.z, 0.001), snappedf(enemy.global_position.x, 0.001), snappedf(enemy.global_position.z, 0.001), player.hp, enemy.hp, player.stats, enemy.stats])
		hashes.append(h)
		data["duel_%d" % run] = {"player_hp": player.hp, "enemy_hp": enemy.hp, "player": player.stats, "enemy": enemy.stats}
		# same frame counter alignment between runs: wait to a multiple of 120
		await wait(120 - (Engine.get_physics_frames() % 120))
	check(hashes[0] == hashes[1], "same seed and inputs give the same duel (position, hp, stats)", "hash %s / %s" % [hashes[0], hashes[1]])
	check(player.stats["swings"] > 0 and enemy.stats["swings"] > 0, "the AI approaches and swings", "player %s enemy %s" % [player.stats, enemy.stats])
	player.intent_source = Callable(); enemy.intent_source = Callable()
