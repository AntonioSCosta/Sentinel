extends "res://tools/measure_viriato.gd"
## R4: what the companions are worth, in the same real HybridSim fights as test_viriato.gd (apart from it so that the two
## can run side by side): the same patrol, the same orders, other men.

var checks := 0
var failed := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var many := func(n: int, f: Callable) -> Array: return range(n).map(f)
	var wins := func(rows: Array) -> int: return rows.filter(func(r): return r.win > 0.0).size()
	var total := func(rows: Array, k: String) -> float: return rows.reduce(func(a, r): return a + float(r[k]), 0.0)
	var bare: Array = many.call(3, func(i): return battle("tactical", "bare", 400 + i))
	var good: Array = many.call(3, func(i): return battle("tactical", "veteran", 400 + i))
	check(wins.call(good) == 3 and wins.call(bare) == 0, "the same patrol: seasoned men in mail win, men with knives do not (%d, %d of 3)" % [wins.call(good), wins.call(bare)])
	var led_bare: Array = many.call(3, func(i): return battle("captain", "bare", 400 + i))
	var led_good: Array = many.call(3, func(i): return battle("captain", "veteran", 400 + i))
	check(wins.call(led_good) == 3 and total.call(led_good, "lost") < total.call(led_bare, "lost") * 0.5, "and with him among them, arms save lives: %d dead against %d" % [total.call(led_good, "lost"), total.call(led_bare, "lost")])
	print("=== Companions: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)
