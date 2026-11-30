extends SceneTree
# Feasibility probe: how does Godot 4.7.2 read the unmodified Sentinel GLBs? Run: godot --headless --path . --script scripts/inspect_assets.gd

func _init() -> void:
	for f in ["body", "anim_ual1", "anim_ual2", "hair_long"]:
		var ps: PackedScene = load("res://assets/chars/%s.glb" % f)
		var root := ps.instantiate()
		print("\n## ", f, " root=", root.get_class(), " children=", root.get_child_count())
		_walk(root, 0, 3)
		var skels := root.find_children("*", "Skeleton3D", true, false)
		for s in skels:
			print(" Skeleton3D bones=", s.get_bone_count(), " first=", [s.get_bone_name(0), s.get_bone_name(1), s.get_bone_name(5)])
		var aps := root.find_children("*", "AnimationPlayer", true, false)
		for ap in aps:
			print(" AnimationPlayer libs=", ap.get_animation_library_list())
			for lib in ap.get_animation_library_list():
				var l: AnimationLibrary = ap.get_animation_library(lib)
				for an in l.get_animation_list():
					var a: Animation = l.get_animation(an)
					print("  anim ", an, " len=", snappedf(a.length, 0.01), " tracks=", a.get_track_count(), " loop=", a.loop_mode, " e.g. ", a.track_get_path(min(3, a.get_track_count() - 1)))
		root.free()
	quit()

func _walk(n: Node, d: int, maxd: int) -> void:
	if d > maxd: return
	print("  ".repeat(d), n.name, " : ", n.get_class())
	for c in n.get_children(): _walk(c, d + 1, maxd)
