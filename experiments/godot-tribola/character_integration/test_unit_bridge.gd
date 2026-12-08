extends SceneTree
## TRIBOLA PLAYGROUND V2 (CP4) presentation bridge check, headless:
##   godot --headless --path . --fixed-fps 60 --script res://character_integration/test_unit_bridge.gd -- [--report=<file.json>]
## Which Tribola soldiers get an approved body, that each body meets Agent's contract, and that the clips Agent
## plays reach the approved presentation (walk, run, strike, throw, death). Needs character_integration/local/.

const STEP := 1.0 / 60.0
const CASES := [
	# side, role, outfit, expected kind ("" = Tribola body)
	["rom", "legionary", "legionario", "legionary"],
	["rom", "velite", "velite", "velite"],
	["lus", "warrior", "lanceiro", "lusitanian"],
	["lus", "warrior", "espadeiro", "lusitanian"],
	["lus", "warrior", "guerreiro", "lusitanian"],
	["lus", "viriato", "chefe", ""],
	["lus", "slinger", "fundeiro", ""],
	["rom", "officer", "centuriao", ""],
]

var failed := false
var report := {"checks": []}
var _stub: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, detail := "") -> void:
	report["checks"].append({"check": what, "ok": ok, "detail": detail})
	if ok:
		print("PASS | ", what, (" | " + detail) if detail != "" else "")
	else:
		failed = true
		printerr("FAIL | ", what, (" | " + detail) if detail != "" else "")


func _frames(seconds: float) -> void:
	for i in int(seconds / STEP):
		await process_frame


func _run() -> void:
	_stub = GDScript.new()
	_stub.source_code = "extends Node3D\nvar speed_now := 0.0\n"  # the one Agent field the body reads
	_stub.reload()
	var troops := Troops.new()
	var factory := UnitFactory.new(troops, func(_x: float, _z: float) -> float: return 0.0)
	root.add_child(factory)
	for case: Array in CASES:
		var body := factory.make(case[0], case[1], case[2], 0)
		var kind: String = body.get("kind") if body.get("kind") != null else ""
		_check(kind == case[3], "%s/%s/%s body" % [case[0], case[1], case[2]], "kind '%s'" % kind)
		_check(body.get_node_or_null("Anim") is AnimationPlayer and body.get_node_or_null("Skel/Body") is MeshInstance3D,
			"%s: Agent contract (Anim, Skel/Body)" % case[2])
		if kind != "":
			await _drive(body, case[2], troops)
		else:
			body.free()
	await _hillside(troops)
	factory.approved = false
	var legacy := factory.make("rom", "legionary", "legionario", 0)
	_check(legacy.get("kind") == null, "approved off: Tribola body")
	legacy.free()
	_check(factory.counts["approved"] == 5 and factory.counts["legacy"] == 4, "factory counts", str(factory.counts))
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			f.store_string(JSON.stringify(report, " "))
	print("playground check done: %d checks, %d failed" % [report["checks"].size(),
		report["checks"].filter(func(c: Dictionary) -> bool: return not c["ok"]).size()])
	quit(1 if failed else 0)


## Ground cap contract: ground far above the feet reaches the frozen poses capped, and the pose stays finite. (The NaN
## it prevents shows on the real gorge flanks in a window: unit_bench.gd --only=lanceiro --counts=40 logged 90
## zero-vector / NaN errors uncapped, none capped. It did not reproduce headless on synthetic ground.)
func _hillside(troops: Troops) -> void:
	var steep := UnitFactory.new(troops, func(_x: float, _z: float) -> float: return 5.0)
	root.add_child(steep)
	var body = steep.make("lus", "warrior", "lanceiro", 0)
	var agent := Node3D.new()
	agent.set_script(_stub)
	root.add_child(agent)
	agent.add_child(body)
	var finite := true
	for clip: String in ["Walk", "Idle_Shield", "Sword_Attack", "Jog_Fwd"]:
		body.anim.play(clip)
		agent.set("speed_now", 3.0 if clip == "Jog_Fwd" else (1.3 if clip == "Walk" else 0.0))
		for i in 60:
			await process_frame
			var sk: Skeleton3D = body.presenter.skeleton
			for b in sk.get_bone_count():
				var t := sk.get_bone_global_pose(b)
				finite = finite and t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite()
	_check(finite and body._capped_ground(0.0, 0.0) <= body.global_position.y + 0.31, "lanceiro, ground 5 m above the feet: capped, pose finite")
	agent.free()
	steep.free()


func _drive(body, outfit: String, troops: Troops) -> void:
	var anim := body.get_node("Anim") as AnimationPlayer
	var missing := Array(troops.lib.get_animation_list()).filter(func(c: StringName) -> bool: return not anim.has_animation(c))
	_check(missing.is_empty(), "%s: facade has every Tribola clip" % outfit, str(missing))
	var kit: Dictionary = body.get_meta("kit", {})
	var want := ["sword", "javelin"] if outfit == "velite" else ["sword", "shield"]
	_check(want.all(func(s: String) -> bool: return kit.has(s)) and not kit.has("pole"),
		"%s: kit stand-ins" % outfit, str(kit.keys()))
	var agent := Node3D.new()
	agent.set_script(_stub)
	root.add_child(agent)
	agent.add_child(body)
	var velite: bool = body.kind == "velite"
	var state := func() -> String: return String(body.unit.state) if velite else String(body.visual.state)
	anim.play("Idle")
	await _frames(0.5)
	_check(state.call() in ["idle", "guard"], "%s: Idle -> rest" % outfit, state.call())
	agent.set("speed_now", 1.3)
	anim.play("Walk")
	await _frames(1.0)
	_check(state.call() == "walk", "%s: Walk -> walk" % outfit, state.call())
	agent.set("speed_now", 3.0)
	anim.play("Jog_Fwd")
	await _frames(1.0)
	_check(state.call() == "run", "%s: Jog_Fwd -> run" % outfit, state.call())
	agent.set("speed_now", 0.0)
	anim.play("Idle_Shield")
	await _frames(0.6)
	anim.play("Sword_Attack")
	var struck := false
	for i in 60:
		await process_frame
		struck = struck or (body.unit.state == "attack" if velite else body.visual.striking())
	_check(struck, "%s: Sword_Attack -> strike" % outfit)
	if velite:
		await _frames(1.5)
		var before: int = body.unit.javelins
		anim.play("OverhandThrow")
		await _frames(2.5)
		_check(body.unit.javelins == before - 1 and body.unit.state in ["idle", "guard"],
			"velite: OverhandThrow -> throw, release, back to the loop", "javelins %d -> %d, state %s" % [before, body.unit.javelins, body.unit.state])
	anim.play("Death01")
	await _frames(1.0)
	_check(body.unit.state == "death" if velite else (body.dead and body.presenter.rotation.x < -1.2), "%s: Death01 -> death" % outfit)
	agent.free()
