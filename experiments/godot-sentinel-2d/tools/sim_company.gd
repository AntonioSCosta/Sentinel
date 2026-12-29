extends SceneTree
## V0.10b.1: plays the same campaign under different ways of leading the company and prints how each one ends, so the
## balance is read from numbers and not guessed. Battles are the labelled stand-in (TestTacticalAdapter), as in the tests.
## Usage: godot --headless --path . --script res://tools/sim_company.gd -- [--days=60] [--seeds=147,1,2,3] [--only=raider]

const PLANS := ["guest", "hideout", "open_rest", "nonstop", "raider", "careful", "captain", "neighbour"]
var ctx: SimContext


func _initialize() -> void:
	ctx = SimContext.load_from()
	var days := 60
	var seeds: Array = [147, 1, 2, 3]
	var plans: Array = PLANS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="): days = int(a.substr(7))
		elif a.begins_with("--seeds="): seeds = Array(a.substr(8).split(",")).map(func(x): return int(x))
		elif a.begins_with("--only="): plans = Array(a.substr(7).split(","))
	print("plan       seed days men fit food silver fame morale fatigue rome fights won trust(host) food(host) deserted fallen")
	for plan in plans:
		for sd in seeds:
			_row(plan, sd, days)
	quit()


func _row(plan: String, sd: int, days: int) -> void:
	var s := WorldGen.new_campaign(sd, ctx)
	var tally := {"fights": 0, "won": 0, "wp": 0}
	while s.over == null and Clock.day_of(s.hours) < days:
		if s.encounter.pending != null:
			_meet(s, plan, tally)
			continue
		_lead(s, plan, tally)
		WorldSim.step(s, ctx, 4)
	var c: Dictionary = s.company
	var n := maxf(1.0, c.warriors.size())
	var host := Settlements.by_id(s, "souto")
	print("%-10s %4d %4d %3d %3d %4d %6d %4d %6d %7d %4d %6d %3d %6d %6d %5d %5d" % [plan, sd, Clock.day_of(s.hours), c.warriors.size(),
		Company.fit_count(s, ctx), int(c.food), int(c.silver), int(c.fame),
		int(c.warriors.reduce(func(a, w): return a + float(w.morale), 0.0) / n), int(c.fatigue), int(s.rome.attention),
		tally.fights, tally.won, int(host.trust), int(host.food),
		s.chronicle.filter(func(e): return e.code == "deserted").size(), c.fallen.size()])


func _meet(s: Dictionary, plan: String, tally: Dictionary) -> void:
	var req: Dictionary = s.encounter.pending
	var odds := float(req.sides[0].at_start) / maxf(1.0, float(req.sides[1].at_start))
	if plan != "raider" and req.conditions.withdrawal_allowed and (not plan in ["careful", "captain"] or odds < 1.1):
		Encounters.withdraw(s, ctx)
		return
	var out := Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))
	tally.fights += 1
	tally.won += int(out.result.outcome == "vitoria")


func _go(s: Dictionary, id: String) -> bool:
	if Vision.company_pos(s).distance_to(ctx.region.site_pos(id)) <= 0.8:
		return true
	if s.company.path.is_empty():
		Commands.move_to(s, ctx, ctx.region.site_pos(id))
	return false


## One order an hour, at most: what a player leading that way would do.
func _lead(s: Dictionary, plan: String, tally: Dictionary) -> void:
	var c: Dictionary = s.company
	if float(c.busy_until) > float(s.hours):
		return
	var here := Company.settlement_here(s, ctx, Vision.company_pos(s))
	if not here.is_empty() and float(c.food) < 14.0 and float(c.silver) > 6.0:
		Commands.buy_food(s, ctx, here.id, 10)
	match plan:
		"guest":      # moves in with a village and never leaves
			if _go(s, "souto") and c.stance != "rest":
				Commands.rest(s)
		"hideout":    # lives in a refuge
			if _go(s, "mata_escura") and c.stance != "rest":
				Commands.rest(s)
		"open_rest":
			if c.stance != "rest":
				Commands.rest(s)
		"nonstop":    # from village to village and never sleeps
			var beat := ["vau", "souto", "ribeira", "fonte"]
			if _go(s, beat[tally.wp % beat.size()]):
				tally.wp += 1
		"neighbour":  # never fights: works for the villages, eats at their tables, moves on before it is a burden
			if not c.get("night_camp", false):
				Commands.standing_order(s, "night_camp", true)
			if not here.is_empty():
				Commands.leave_wounded(s, ctx, here.id)
				Commands.village_service(s, ctx, here.id, "provisions")
				if Commands.help(s, ctx, here.id).ok:
					return
				if tally.get("here", "") != here.id:
					tally.here = here.id
					tally.since = float(s.hours)
				if float(s.hours) - float(tally.since) < 72.0 and c.path.is_empty():
					if c.stance != "rest":
						Commands.rest(s)
					return
			var friends := ["vau", "souto", "ribeira", "fonte"]
			if _go(s, friends[tally.wp % friends.size()]):
				tally.wp += 1
		"captain":    # uses everything V0.10b.1 gives: camps at night, tightens belts, leaves the wounded with friends
			if not c.get("night_camp", false):
				Commands.standing_order(s, "night_camp", true)
			var low := float(c.food) < 12.0
			if bool(c.get("short_rations", false)) != low:
				Commands.standing_order(s, "short_rations", low)
			if not here.is_empty():
				Commands.leave_wounded(s, ctx, here.id)
				for it in Company.spare_items(s, ctx) if low else []:
					Commands.sell_item(s, ctx, here.id, it.id)
				if low:
					Commands.village_service(s, ctx, here.id, "provisions")
			_raid(s, tally, float(c.fatigue) > 65.0)
		"raider", "careful":
			var need: bool = Company.fit_count(s, ctx) < c.warriors.size() * 0.7 or float(c.fatigue) > 65.0 or float(c.food) < 8.0
			if plan == "careful" and (need or tally.get("resting", false)):
				tally.resting = Company.fit_count(s, ctx) < c.warriors.size() or float(c.fatigue) > 5.0
				if _go(s, "souto") and c.stance != "rest":
					Commands.rest(s)
				return
			_raid(s, tally, false)


## Hunts what the company can beat, or walks its round; `rest` sends it to the nearest village that would take it in.
func _raid(s: Dictionary, tally: Dictionary, rest: bool) -> void:
	var c: Dictionary = s.company
	if rest or tally.get("resting", false):
		tally.resting = float(c.fatigue) > 5.0
		var host := "souto"
		var near := INF
		for v in s.settlements:
			var d: float = Vision.company_pos(s).distance_to(ctx.region.site_pos(v.id))
			if Company.host_share(ctx, v) > 0.0 and int(v.get("guest_nights", 0)) < 4 and Exploration.knows(s, v.id) and d < near:
				near = d
				host = v.id
		if _go(s, host) and c.stance != "rest":
			Commands.rest(s)
		return
	var best := ""
	for id in s.intel.known:
		var k: Dictionary = s.intel.known[id]
		if float(s.hours) - float(k.h) < 6.0 and k.kind != "praetor" and int(k.men) <= Company.fit_count(s, ctx):
			best = id
	if best != "":
		if c.target == null:
			Commands.follow(s, ctx, best)
		return
	var road := ["vau", "ribeira", "fonte", "souto"]
	if _go(s, road[tally.wp % road.size()]):
		tally.wp += 1
