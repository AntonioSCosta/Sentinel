extends SceneTree
## V0.9d balance: the same campaign worlds under five logistic wars, several seeds each. Prints a Markdown table.
##   godot --headless --path . --script res://tools/sim_roman_logistics.gd [-- --seeds=8 --days=60]
## A none · B occasional raids · C every convoy intercepted · D raids + the column's relief convoys intercepted ·
## E as D for 25 days, then nothing (recovery).

const Lab := preload("res://tools/roman_logistics_lab.gd")
const PLANS := {
	"A no interference": {},
	"B occasional raids": {"raid_every": 6},
	"C repeated convoy interceptions": {"intercept_all": true},
	"D coordinated attacks": {"raid_every": 3, "intercept": true},
	"E recovery after D stops (day 25)": {"raid_every": 3, "intercept": true, "attack_until": 25},
}

func _initialize() -> void:
	var seeds := 8
	var days := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="): seeds = int(a.substr(8))
		if a.begins_with("--days="): days = int(a.substr(7))
	print("| Scenario | sorties | days in field | days hunting | days/sortie | break-offs | column ate | carried by convoys | lost (burnt+captured) | convoys | Rome took from villages | village fear | recovery (days) | ms/day |")
	print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for name in PLANS:
		var sum := {}
		var rec := []
		for s in seeds:
			var w: Dictionary = Lab.new_world(1000 + s)
			var m: Dictionary = Lab.run(w.state, w.ctx, days, PLANS[name])
			for k in m:
				sum[k] = float(sum.get(k, 0.0)) + float(m[k])
			if PLANS[name].has("attack_until"):
				rec.append(int(m.recovery_days))
		var n := float(seeds)
		var avg := func(k: String) -> float: return float(sum.get(k, 0.0)) / n
		var recovered := rec.filter(func(r): return r >= 0)
		var rtxt := "—"
		if not rec.is_empty():
			rtxt = "%.1f (%d/%d recovered)" % [float(recovered.reduce(func(x, y): return x + y, 0)) / maxf(1.0, recovered.size()), recovered.size(), rec.size()]
		print("| %s | %.1f | %.1f | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f | %.1f | %.0f | %.1f | %s | %.0f |" % [name, avg.call("sorties"), avg.call("active_days"), avg.call("hunt_days"),
			avg.call("active_days") / maxf(0.1, avg.call("sorties")), avg.call("breakoffs"), avg.call("column_eaten"),
			avg.call("convoyed") + avg.call("delivered"), avg.call("lost"), avg.call("convoys"), avg.call("taken"),
			avg.call("villages_fear"), rtxt, avg.call("ms_per_day")])
	quit()
