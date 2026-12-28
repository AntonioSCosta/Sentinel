extends SceneTree
## R5E §15: does where the company forms up change the battle? The same company, the same Romans, the same ground and the same
## orders, drawn up in two or more ways through the real Deployment. Nobody plays Viriato: he is a band like the others.
##   godot --headless --path . -s res://tools/measure_deployment.gd -- [--seeds=16] [--from=0] [--part=slingers|formation|palisade|ground|ambush] [--romans=22]
const Perf := preload("res://tools/perf_battle.gd")
const LINE := Formation2D.FormationType.LINE
const COMPACT := Formation2D.FormationType.WEDGE
const LOOSE := Formation2D.FormationType.COLUMN
const CASES := {
	"slingers": ["open", "player", ["as they came", "slingers behind", "slingers in front"]],
	"formation": ["open", "player", ["line", "compact", "loose"]],
	"palisade": ["open", "roman", ["no palisade", "across the front", "well ahead", "before the slingers"]],
	"ground": ["rocky", "player", ["as they came", "high ground", "low ground"]],
	"ambush": ["woodland", "prepared", ["as they came", "close, in cover", "close, in the open", "far back"]],
}

var ctx: SimContext
var romans := 22


func _initialize() -> void:
	var seeds := 16
	var from := 0
	var part := ""
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="): seeds = int(a.get_slice("=", 1))
		if a.begins_with("--from="): from = int(a.get_slice("=", 1))
		if a.begins_with("--part="): part = a.get_slice("=", 1)
		if a.begins_with("--how="): only = a.get_slice("=", 1).replace("_", " ")
		if a.begins_with("--romans="): romans = int(a.get_slice("=", 1))
	ctx = SimContext.micro_valley()
	for name in CASES:
		if part not in ["", name]: continue
		for how in CASES[name][2].filter(func(h): return only in ["", h]):
			var rows := range(seeds).map(func(i): return battle(CASES[name][0], CASES[name][1], how, 600 + from + i))
			rows = rows.filter(func(r): return not r.is_empty())
			var mean := func(k: String) -> float: return rows.reduce(func(sum, r): return sum + float(r[k]), 0.0) / maxf(1.0, rows.size())
			print("%-10s %-20s battles %2d  won %3d%%  our dead %4.1f of 19  slingers dead %3.1f  Romans dead %4.1f of %d  %3ds" % [name, how, rows.size(),
				roundi(mean.call("won") * 100), mean.call("dead"), mean.call("slingers"), mean.call("rom"), romans, roundi(mean.call("s"))])
	quit()


func battle(land: String, start: String, how: String, seed: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	var party := Rome.party(s, "patrol_1")
	party.men = romans
	var req := Encounters.freeze(s, ctx, party, start)
	Perf.place(req, land, "road")
	if start == "roman": req["deployment"] = {"mode": "full", "why": "stood"}     # seen from afar, and waited for
	if CASES.palisade[2].slice(1).has(how): req.sides[0]["works"] = {"stakes": 3}
	var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	assert(sim.start_encounter(HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter).encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok)
	sim.deployment = Deployment.new(sim, req.deployment)
	var stood := form(sim, how)
	sim.deployment.begin()
	if not stood:
		sim.dispose()
		return {}
	var hold := how in CASES.palisade[2]     # the same for both: they keep their place to the end and are come to
	var t := 0
	while not sim.ended and t < 240 * 60:
		if t % 90 == 0:
			var idle: Array = (sim.lus_squads + [sim.hero_squad]).filter(func(q): return q.order in ["defend", "follow"] and q.alive_count() > 0 and not sim.in_melee(q))
			var near := sim.rom_squads.any(func(r): return not r.routed and r.alive_count() > 0 and sim.lus_squads.any(func(q): return q.alive_count() > 0 and q.centroid().distance_to(r.centroid()) < 95.0))
			if not hold and (near or sim.sim_time > 60.0) and not idle.is_empty(): sim.cmd_attack_nearest(idle)
		sim.step()
		t += 1
	var dead := sim.fighters.filter(func(f): return not f.alive)
	var out := {"won": 1.0 if str(sim.stats.verdict) == "VICTORY" else 0.0, "dead": dead.filter(func(f): return f.side == "lus").size(), "rom": dead.filter(func(f): return f.side == "rom").size(),
		"slingers": dead.filter(func(f): return f.side == "lus" and f.role == "fundeiro").size(), "s": sim.sim_time}
	sim.dispose()
	return out


## Draws the company up; false when this ground has no room for it.
func form(sim: HybridSim, how: String) -> bool:
	var dep := sim.deployment
	var melee: Array = sim.lus_squads.filter(func(q): return not sim.is_ranged(q))
	var foe: Vector2 = sim.rom_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.rom_squads.size()
	var us: Vector2 = sim.lus_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.lus_squads.size()
	var face := (foe - us).angle()
	var fwd := Vector2.from_angle(face)
	match how:
		"as they came": return true
		"line", "compact", "loose": return lines(sim, us, face, 72.0, {"line": LINE, "compact": COMPACT, "loose": LOOSE}[how])
		"slingers behind": return lines(sim, us, face, 72.0)
		"slingers in front": return lines(sim, us, face, -60.0)
		"no palisade", "across the front", "well ahead", "before the slingers":
			if not lines(sim, us, face, 72.0 if how != "before the slingers" else -60.0): return false
			if how == "no palisade": return true
			var row := melee[0].anchor.lerp(melee[-1].anchor, 0.5) as Vector2
			var offs := [0.0, 70.0, -70.0]
			var depth := [44.0, 56.0, 68.0, 80.0]
			if how == "well ahead": depth = [130.0, 115.0, 100.0]
			if how == "before the slingers":     # the slingers in the rank, behind the stakes; the others keep the ends
				row = sim.lus_squads.filter(func(q): return sim.is_ranged(q))[0].anchor
				offs = [-24.0, 24.0]
			for off in offs:
				for ahead in depth:
					if sim.prepare_guerrilla("stakes", row + fwd * ahead + fwd.orthogonal() * off, face + PI / 2.0): break
			return not sim.prepared_works("stakes").is_empty()
		"high ground", "low ground":
			var want := how == "high ground"
			var spot := best(sim, func(p: Vector2) -> float: return sim.map.elevation_at(p) * (100.0 if want else -100.0) - p.distance_to(us) * 0.2, face)
			return spot != Vector2.INF and (sim.map.elevation_at(spot) > 1) == want
		"close, in cover", "close, in the open", "far back":
			var near := func(p: Vector2) -> float: return minf(INF, sim.rom_squads.map(func(q): return q.centroid().distance_to(p)).min())
			var spot := best(sim, func(p: Vector2) -> float:
				var d: float = near.call(p)
				if how == "far back": return d
				var covered: bool = sim.map.cover_at(p) > 0.0
				return -absf(d - 150.0) + (200.0 if covered == (how == "close, in cover") else 0.0), face)
			return spot != Vector2.INF
	return false


## The bands that fight hand to hand side by side at `at`, the slingers `back` px behind them (in front when negative).
func lines(sim: HybridSim, at: Vector2, face: float, back: float, drawn := LINE) -> bool:
	var dep := sim.deployment
	var fwd := Vector2.from_angle(face)
	var melee: Array = sim.lus_squads.filter(func(q): return not sim.is_ranged(q))
	var slings: Array = sim.lus_squads.filter(func(q): return sim.is_ranged(q))
	for pull in 8:
		for side in [0.0, 24.0, -24.0, 48.0, -48.0, 72.0, -72.0]:
			var p: Vector2 = at + fwd * (24.0 - pull * 14.0) + fwd.orthogonal() * side
			var moves := dep.abreast(melee, p, face, {"form": drawn, "files": 0}) + dep.abreast(slings, p - fwd * back, face) + [dep.move(sim.hero_squad, {"at": p - fwd * 36.0, "heading": face})]
			if dep.place(moves): return true
	return false


## The whole company side by side at the best place by `score`; where it is.
func best(sim: HybridSim, score: Callable, _face: float) -> Vector2:
	var dep := sim.deployment
	var spots := []
	for n in dep.ground.size():
		if dep.ground[n] == Deployment.MEN:
			var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
			spots.append([score.call(p), p])
	spots.sort_custom(func(a, b): return a[0] > b[0])
	for row in spots.slice(0, 250):
		var foe: Vector2 = sim.rom_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.rom_squads.size()
		var face := (foe - (row[1] as Vector2)).angle()
		var moves := dep.abreast(sim.lus_squads, row[1], face) + [dep.move(sim.hero_squad, {"at": row[1] - Vector2.from_angle(face) * 36.0, "heading": face})]
		if dep.place(moves): return row[1]
	return Vector2.INF
