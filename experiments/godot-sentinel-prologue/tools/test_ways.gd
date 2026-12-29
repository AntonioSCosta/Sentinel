extends SceneTree
## Can everything the story offers be walked to? Builds every map as the story reaches it, for several stories, and looks for
## a way on foot from where the player last was.   godot --headless --path . -s res://tools/test_ways.gd [-- --from=N]

func _initialize() -> void:
	var fails := 0
	var count := 0
	var from := 0
	for a in OS.get_cmdline_user_args(): if a.begins_with("--from="): from = int(a.get_slice("=", 1))
	for seed in range(from, from + 3):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var s := Story.new()
		var w := World.new()
		root.add_child(w)
		var built := ""
		var at := Vector2.ZERO
		var steps := 0
		while not s.over() and steps < 200:
			steps += 1
			var b := s.beat()
			if b.map + b.sky + str(b.get("card", "")) != built:
				built = b.map + b.sky + str(b.get("card", ""))
				w.build(s)
				if b.has("at"): at = w.settle(Vector2(b.at[0], b.at[1]))
			else:
				w.refresh()
				w.cast()
			for id in s.cast():     # everybody where they are going to be
				var a: Dictionary = s.cast()[id]
				if w.people.has(id) and is_instance_valid(w.people[id]): w.people[id].position = at if a.get("follow", false) else Vector2(a.at[0], a.at[1])
			for id in s.cast():     # and at every stop of their round
				var a: Dictionary = s.cast()[id]
				for stop in a.get("do", []):
					count += 1
					if w.way(Vector2(a.at[0], a.at[1]), Vector2(stop[0], stop[1]), 40.0).is_empty():
						fails += 1
						print("  FAIL %s cannot get to %s in %s" % [id, stop, s.v.b])
			if s.beat().get("by", "") == "danger": s.v.torches_gone = 1
			if s.advance(): continue
			var open := s.open_things()
			for x in open:
				var to: Vector2 = w.people[x.actor].position if x.has("actor") else Vector2(x.at[0], x.at[1])
				count += 1
				if w.way(at, to, float(x.get("r", Prologue.REACH)) - 5.0).is_empty():
					fails += 1
					print("  FAIL no way to %s in %s from %s" % [x.id, s.v.b, at])
			if open.is_empty():
				fails += 1
				print("  FAIL nothing to do in %s" % s.v.b)
				break
			var x: Dictionary = open[rng.randi() % open.size()]
			at = w.settle(w.people[x.actor].position if x.has("actor") else Vector2(x.at[0], x.at[1]))
			if x.has("say") and not s.choices(x.say).is_empty(): s.apply(s.choices(x.say)[rng.randi() % s.choices(x.say).size()].do)
			s.apply(x.get("do", []))
			s.advance()
		w.free()
	print("test_ways: %d checks, %d failed" % [count, fails])
	quit(1 if fails else 0)
