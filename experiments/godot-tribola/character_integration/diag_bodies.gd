extends SceneTree
## DIAGNOSTIC (read-only): which body each simulated soldier really got, in the scenario given by main.gd's own flags.
##   godot --headless --path . -s res://character_integration/diag_bodies.gd -- [--scenario=<id>] [--lh]
## One line per soldier (side, role, outfit, combat profile, real body kind, model file, fallback) and a summary.

func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred(main)


func _body_of(a: Node) -> Node:
	for c in a.get_children():
		if c.has_node("Anim") and (c.has_node("Skel/Body") or c.get("character") != null):
			return c
	return null


func _kind(b: Node) -> String:
	if b == null: return "NO BODY"
	if b.get("character") != null and b.get("items") != null: return "LH V1.5 (lusitanian_heavy_v1_5.glb)"
	var k = b.get("kind")
	if k != null and String(k) != "": return String({"legionary": "Roman Heavy V2", "velite": "Roman Light V1.1", "lusitanian": "Lusitanian Light M4.2E.3"}.get(k, k))
	return "Tribola body (legacy)"


func _run(main: Node) -> void:
	for f in 8:
		await process_frame
	main.shell.set_automated(true)
	main.set_paused(false)
	for f in 3:
		await process_frame
	var m: Match = main.match_node
	var tally := {}
	for a in m.agents:
		var b := _body_of(a)
		var kind := _kind(b)
		var fb = b.get_meta("fallback") if b != null and b.has_meta("fallback") else null
		var key := "%s/%s -> %s" % [a.side, a.outfit, kind]
		tally[key] = int(tally.get(key, 0)) + 1
		if m.agents.size() <= 12:
			print("AGENT | %s | %s | %s | prof=%s | %s | fallback=%s" % [a.side, a.role, a.outfit, a.combat.profile.timing_archetype if a.combat else "-", kind, fb])
	print("ARGS | ", OS.get_cmdline_user_args())
	print("LH flag | ", m.lusitanian_heavy, " | factory fallbacks: ", main.body_factory.fallbacks, " | provisional: ", main.body_factory.provisional)
	for k in tally: print("COUNT | %3d  %s" % [tally[k], k])
	quit()
