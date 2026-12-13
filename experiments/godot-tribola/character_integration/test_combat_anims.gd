extends SceneTree
## Combat animation polish acceptance, in a real match (default four_archetypes_4v4: all four approved archetypes plus
## two Lusitanian Heavy). Reads the running match and its bodies; changes nothing.
##   godot --headless --path . -s res://character_integration/test_combat_anims.gd -- --scenario=four_archetypes_4v4
## Death: plays once, the earlier clip stops, the body stops moving, does not sink, and the soldier leaves the fight.
## Lusitanian Heavy thrust: the refined clock is on, and the cooked clip is at full extension (the warp's "out" knot)
## when the simulation's hit lands (hit_start = the blow's real time 0.22 s, data/combat-timings.json lusitanian_heavy).

const MAX_S := 150.0
const LH := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const HIT_START := 0.22        # lusitanian_heavy spear hit_start (combat-timings.json)
const SINK_LIMIT := 0.12       # m: the hips may not end lower than this below the ground they lie on (clip depth)

var failed := false
var deaths := {}               # agent -> {t, pos, starts, last_clip, moved}
var thrusts := 0
var thrust_late_worst := 0.0   # clip s short of full extension at the hit


func _check(ok: bool, line: String) -> void:
	print(("PASS | " if ok else "FAIL | ") + line)
	failed = failed or not ok


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var has_scenario := false
	for a in args:
		has_scenario = has_scenario or a.begins_with("--scenario=")
	if not has_scenario:
		push_error("pass --scenario=<id>, e.g. four_archetypes_4v4")
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred(main)


func _body_of(a: Node) -> Node:
	for c in a.get_children():
		if c.has_node("Anim") and (c.has_node("Skel/Body") or c.get("character") != null):
			return c
	return null


func _run(main: Node) -> void:
	for f in 8:
		await process_frame
	main.shell.set_automated(true)
	main.set_paused(false)
	var m: Match = main.match_node
	var t := 0.0
	var lh_bodies := []
	for a in m.agents:
		var b := _body_of(a)
		if b != null and b.get("character") != null and b.get("items") != null:
			lh_bodies.append(b)
	_check(not lh_bodies.is_empty(), "the scenario has Lusitanian Heavy V1.5 bodies (%d)" % lh_bodies.size())
	for b in lh_bodies:
		_check(b.refined_attack, "the LH in battle uses the refined thrust")
	var seen := {}
	while t < MAX_S:
		await process_frame
		t += 1.0 / 60.0
		for a: Agent in m.agents:
			var b := _body_of(a)
			if b == null:
				continue
			if not a.alive and not deaths.has(a):
				deaths[a] = {"t": t, "pos": a.global_position, "starts": 0, "last": "", "moved": 0.0, "kind": _kind(b),
					"clip_ok": true}
			if deaths.has(a):
				_track_death(a, b, t)
		for b in lh_bodies:
			var st: float = b._strike_t
			if b.dead or st < HIT_START or st > HIT_START + 0.034 or seen.has(b.get_instance_id()):
				if st < 0.0:
					seen.erase(b.get_instance_id())
				continue
			seen[b.get_instance_id()] = true
			var knots := LH.warp_knots(b.current, b.contract)
			if knots.is_empty():
				continue
			thrusts += 1
			thrust_late_worst = maxf(thrust_late_worst, float(knots[2][1]) - b.player.current_animation_position)
		for a: Agent in deaths:
			var d: Dictionary = deaths[a]
			if t - float(d["t"]) > 1.0 and not d.has("checked_targets"):
				d["checked_targets"] = true
				for o: Agent in m.agents:
					if o.alive and o.target == a and _enemies_alive(m, o):
						_check(false, "%s #%d still targets the dead %s #%d with enemies left" % [o.outfit, o.sim_id, a.outfit, a.sim_id])
		var sides := {}
		for a: Agent in m.agents:
			if a.alive and not a.gone:
				sides[a.side] = true
		if sides.size() < 2 and _all_settled(t):
			break
	_report(m, t)
	quit(1 if failed else 0)


func _enemies_alive(m: Match, o: Agent) -> bool:
	for e: Agent in m.agents:
		if e.side != o.side and e.alive and not e.gone:
			return true
	return false


func _kind(b: Node) -> String:
	if b.get("character") != null and b.get("items") != null:
		return "LH"
	return String(b.get("kind")) if b.get("kind") != null else "legacy"


func _all_settled(t: float) -> bool:
	for a in deaths:
		if t - float(deaths[a]["t"]) < 3.5:
			return false
	return true


func _track_death(a: Agent, b: Node, t: float) -> void:
	var d: Dictionary = deaths[a]
	var since := t - float(d["t"])
	if since > 0.4:  # Agent's knock-back slide (0.35 s) is part of the fall; after it the body must stay put
		d["moved"] = maxf(float(d["moved"]), a.global_position.distance_to(d["pos2"]) if d.has("pos2") else 0.0)
		if not d.has("pos2"):
			d["pos2"] = a.global_position
	var kind: String = d["kind"]
	if kind in ["legionary", "lusitanian"]:
		var p: AnimationPlayer = b.presenter.player
		var now := String(p.current_animation)
		if now != d["last"] and now == "reactions/LH_death":
			d["starts"] = int(d["starts"]) + 1
		if now != "" and now != "reactions/LH_death":
			d["clip_ok"] = false   # something else took the character's player after death
		d["last"] = now
		if since > 3.0 and not d.has("sink"):
			var sk: Skeleton3D = b.presenter.skeleton
			var hips := sk.find_bone("mixamorig_Hips")
			var hp := sk.global_transform * sk.get_bone_global_pose(hips).origin
			var ground: float = a.match_ref.terrain.height_at(hp.x, hp.z) if a.match_ref.get("terrain") != null else a.global_position.y
			d["sink"] = ground - hp.y
			d["death_clip"] = b.death_clip


func _report(m: Match, t: float) -> void:
	print("SIM | %.1f s | deaths %d | LH thrusts at the hit %d" % [t, deaths.size(), thrusts])
	_check(deaths.size() > 0, "soldiers died in the match")
	var kinds := {}
	for a: Agent in deaths:
		var d: Dictionary = deaths[a]
		var kind: String = d["kind"]
		kinds[kind] = true
		var tag := "%s %s #%d" % [a.side, a.outfit, a.sim_id]
		_check(float(d["moved"]) < 0.02, "%s: the body stays where it fell (%.3f m after the fall)" % [tag, d["moved"]])
		_check(m.combat_ai.current_targets().get(a.sim_id, -1) == -1 and not a.alive,
			"%s: out of the fight (no target of its own, not alive)" % tag)
		if kind in ["legionary", "lusitanian"]:
			_check(int(d["starts"]) == 1 and d["clip_ok"], "%s: death clip played once, nothing after (%d starts)" % [tag, d["starts"]])
			if d.has("sink"):
				_check(d["death_clip"], "%s: the retargeted death clip, not the rigid placeholder" % tag)
				_check(float(d["sink"]) < SINK_LIMIT, "%s: hips not sunk into the ground (%.3f m below)" % [tag, d["sink"]])
	print("DEATH KINDS | ", kinds.keys())
	_check(thrusts > 0, "Lusitanian Heavy thrusts were sampled at the hit (%d)" % thrusts)
	_check(thrust_late_worst < 0.035,
		"LH thrust fully extended at the simulation's hit (worst %.3f clip s short)" % thrust_late_worst)
	print("COMBAT ANIMS | ", "FAIL" if failed else "PASS")
