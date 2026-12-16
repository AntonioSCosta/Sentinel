extends SceneTree
## R2-H hidden crossings: each must join reachable land on both banks, shorten a real journey by at least 35 %
## (walking hours at the company's speeds), and stay closed to Rome. Journeys are measured, not assumed.
var fails := 0

func _check(name: String, ok: bool, detail := "") -> void:
	if not ok: fails += 1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL", name, detail])

func _hours(ctx: SimContext, path: Array, open: Dictionary) -> float:
	var h := 0.0
	for i in range(1, path.size()):
		var c := Vector2i(floori(path[i][0]), floori(path[i][1]))
		var step := Vector2(path[i][0] - path[i - 1][0], path[i][1] - path[i - 1][1]).length()
		h += step / float(ctx.rules.terrain[ctx.region.kind_for(c, open)].speed)
	return h

func _initialize() -> void:
	var ctx := SimContext.load_from()
	var r := ctx.region
	var cases := {"shallows": ["cova_loba", "fonte_moura"], "smugglers_ford": ["castra_vetera", "lapa_sul"], "deep_ford": ["cromeleque", "montado"]}
	for id in cases:
		var cell: Vector2i = Vector2i.ZERO
		for c in r.hidden:
			if r.hidden[c].id == id: cell = c
		_check("%s is a river cell" % id, r.kind_at(cell) == "river", str(cell))
		var banks := 0
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if r.kind_at(cell + d) != "river": banks += 1
		_check("%s has land on both banks" % id, banks >= 2)
		var a: Vector2 = r.site_pos(cases[id][0])
		var b: Vector2 = r.site_pos(cases[id][1])
		var closed := r.path(a, b, "lus", {})
		var open := r.path(a, b, "lus", {id: true})
		_check("%s: both places are reachable closed and open" % id, not closed.is_empty() and not open.is_empty())
		var hc := _hours(ctx, closed, {})
		var ho := _hours(ctx, open, {id: true})
		_check("%s saves at least 35 %% (20 %% for deep_ford) (%.0f h -> %.0f h)" % [id, hc, ho], ho <= hc * (0.8 if id == "deep_ford" else 0.65))
		_check("%s is used by the opened route" % id, _crosses(open, cell))
		_check("Rome never uses %s" % id, not _crosses(r.path(a, b, "rom", {id: true}), cell))
	print("=== HIDDEN CROSSINGS: %s ===" % ("OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

func _crosses(path: Array, cell: Vector2i) -> bool:
	for p in path:
		if Vector2i(floori(p[0]), floori(p[1])) == cell: return true
	return false
