extends SceneTree
## Section 15 performance & scalability benchmark across 4 world tiers:
## 1) micro_equiv_14x11 (current valley equivalent)
## 2) beira_herminia_v1 (recommended 48x32 km region, 12 communities)
## 3) stress_96x64 (24 communities, 4 forts, 12 patrols, 8 merchants)
## 4) stress_160x104 (40 communities, 6 forts, 20 patrols, 12 merchants)

func _init() -> void:
	print("=== R7-B World Performance & Scalability Benchmarks ===")
	var tiers := [
		{"name": "micro_equiv_14x11", "kind": "blueprint", "path": "res://data/worlds/micro_equiv_14x11.blueprint.json"},
		{"name": "beira_herminia_v1 (48x32)", "kind": "blueprint", "path": "res://data/worlds/beira_herminia_v1.blueprint.json"},
		{"name": "stress_96x64 (24 comm)", "kind": "stress", "w": 96, "h": 64, "c": 24, "f": 4, "p": 12, "m": 8},
		{"name": "stress_160x104 (40 comm)", "kind": "stress", "w": 160, "h": 104, "c": 40, "f": 6, "p": 20, "m": 12},
	]
	var results := []
	for t in tiers:
		results.append(_measure_tier(t))

	print("\n| Tier | Grid | Sites | Entities | Gen (ms) | Nav Init (ms) | Chunk Bake (ms) | Path Corner (ms) | Path p95 (ms) | Tick avg (ms) | R9-A Export (ms) | Static Mem (MB) |")
	print("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
	for r in results:
		print("| %s | %dx%d | %d | %d | %.2f | %.2f | %.2f | %.3f | %.3f | %.3f | %.2f | %.2f |" % [
			r.name, r.w, r.h, r.sites, r.entities, r.gen_ms, r.nav_ms, r.bake_ms,
			r.corner_ms, r.path_p95_ms, r.tick_avg_ms, r.r9a_ms, r.mem_mb
		])
	quit(0)


func _measure_tier(t: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var w: WorldDefinition
	if t.kind == "blueprint":
		w = WorldBlueprintLoader.load_from_paths(t.path, WorldBlueprintLoader.DEFAULT_SETTLEMENTS, WorldBlueprintLoader.DEFAULT_EXPLORATION, 147)
	else:
		w = WorldBlueprintLoader.build_stress_world(t.name, t.w, t.h, t.c, t.f, t.p, t.m, 147)
	var gen_ms := float(Time.get_ticks_usec() - t0) / 1000.0

	var t1 := Time.get_ticks_usec()
	var nav := WorldNavigator.new(w)
	var nav_ms := float(Time.get_ticks_usec() - t1) / 1000.0

	# Measure static terrain chunk bake time (CPU Image generation; same pixel work done once at load)
	var canvas := MapCanvas.new()
	var t2 := Time.get_ticks_usec()
	canvas.setup(w)
	var bake_ms := float(Time.get_ticks_usec() - t2) / 1000.0
	canvas.free()

	# Corner-to-corner pathfinding
	var a := Vector2(2.5, 2.5)
	var b := Vector2(float(w.width) - 2.5, float(w.height) - 2.5)
	var t3 := Time.get_ticks_usec()
	var _cp := nav.find_path(a, b, "lus")
	var corner_ms := float(Time.get_ticks_usec() - t3) / 1000.0

	# 40 deterministic random path queries -> p95
	var rng := WorldRng.new(901)
	var samples: Array[float] = []
	for i in 40:
		var p1 := Vector2(rng.range_f(1.5, float(w.width) - 1.5), rng.range_f(1.5, float(w.height) - 1.5))
		var p2 := Vector2(rng.range_f(1.5, float(w.width) - 1.5), rng.range_f(1.5, float(w.height) - 1.5))
		var ts := Time.get_ticks_usec()
		nav.find_path(p1, p2, "lus")
		samples.append(float(Time.get_ticks_usec() - ts) / 1000.0)
	samples.sort()
	var path_p95_ms := samples[int(floor(samples.size() * 0.95))]

	# Entity movement over 200 ticks (50 world hours)
	var sim := AmbientWorldSim.new(w, nav, 147)
	var t4 := Time.get_ticks_usec()
	for tick in 200:
		sim.step(0.25)
	var tick_avg_ms := (float(Time.get_ticks_usec() - t4) / 1000.0) / 200.0

	# R9-A headless contract export
	var r9a := R9AWorldContract.new(w, nav)
	var t5 := Time.get_ticks_usec()
	var _snap := r9a.export_snapshot()
	var r9a_ms := float(Time.get_ticks_usec() - t5) / 1000.0

	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	return {
		"name": t.name, "w": w.width, "h": w.height, "sites": w.all_sites.size(), "entities": sim.entities.size(),
		"gen_ms": gen_ms, "nav_ms": nav_ms, "bake_ms": bake_ms, "corner_ms": corner_ms,
		"path_p95_ms": path_p95_ms, "tick_avg_ms": tick_avg_ms, "r9a_ms": r9a_ms, "mem_mb": mem_mb,
	}
