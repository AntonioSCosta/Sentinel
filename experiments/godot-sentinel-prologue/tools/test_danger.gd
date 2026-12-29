extends SceneTree
## People and soldiers as they move: what villagers do all day, what everybody does when the horn sounds, those who follow,
## wounds, death, prisoners, the ditch, and that none of it can leave the player stuck. In the real scene, without a window.
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_danger.gd [-- --part=village|plain|company|wood|sentries|routes|save]

const SAVE := "user://test_danger.json"
var g: Prologue
var part := ""
var fails := 0


func ok(yes: bool, what: String) -> void:
	if not yes: fails += 1
	print("  %s %s" % ["ok  " if yes else "FAIL", what])


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): part = a.get_slice("=", 1)
	_run()


func _run() -> void:
	for p in ["village", "plain", "company", "wood", "sentries", "routes", "save"]:
		if part != "" and part != p: continue
		print(" ", p)
		await call("_" + p)
	print("test_danger %s: %s" % [part, "PASS" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails else 0)


func _steps(n: int) -> void:
	for i in n: await process_frame


## The game at a beat, past its card and its talk, with these facts.
func _at(beat: String, facts := []) -> void:
	if g: g.free()
	g = load("res://main.tscn").instantiate()
	g.save_path = SAVE
	root.add_child(g)
	await process_frame
	g.story.apply(facts)
	g.story.enter(beat)
	g._built = ""
	g._enter()
	for i in 600:
		await process_frame
		if g.mode == "walk": return
		if g.mode == "card": g._open(g.story.beat(), Vector2.INF)
		elif g.mode == "say": g._next_line()
	ok(false, "%s opens (%s)" % [beat, g.mode])


func _in_the_open(p: Person) -> bool:
	return not g.world.solid(p.position)


# ───────────────────────────

func _village() -> void:
	await _at("morning")
	g.me.position = Vector2(1000, 600)      # out of everybody's way
	var from := {}
	var went := {}
	var did := {}
	var stuck := {}
	for id in g.world.people: from[id] = g.world.people[id].position
	for i in 60 * 45:
		await process_frame
		if i % 15: continue
		for id in g.world.people:
			var p: Person = g.world.people[id]
			went[id] = maxf(went.get(id, 0.0), p.position.distance_to(from[id]))
			if p.pose != "": did[p.pose] = 1
			if p.role in ["portadora", "carregador", "moleira", "lenhador"]: did[p.role] = 1
			if p.id != "apano" and not _in_the_open(p): stuck[id] = int(stuck.get(id, 0)) + 1
	ok(went.values().filter(func(d): return d > 40.0).size() >= 14, "at least 14 people go somewhere in 45 s (%d of %d)" % [went.values().filter(func(d): return d > 40.0).size(), went.size()])
	ok(did.has("work") and did.has("talk") and did.has("portadora") and did.has("carregador"), "they work, talk and carry: %s" % [did.keys()])
	ok(stuck.is_empty(), "nobody walks through walls (%s)" % [stuck])
	for id in ["sunua", "cumelius", "camira", "tongius", "tritia", "doquirus"]:
		var x: Dictionary = g.story.open_things().filter(func(t): return t.get("actor", "") == id)[0]
		var p: Person = g.world.people[id]
		g.me.position = g.world.settle(p.position + Vector2(14, 10))
		var was := p.position
		await _steps(80)
		ok(p.position.distance_to(was) < 45.0 and p.goal == Vector2.INF or p.position.distance_to(g.me.position) < g.reach(x), "%s stops for him" % id)
		ok(not g.world.way(Vector2(790, 520), p.position, g.reach(x)).is_empty(), "and can be walked to")


## The betrayal with nobody to help: everybody acts for themselves, and the same way every time.
func _plain() -> void:
	var twice := []
	for turn in 2:
		await _at("flight", ["voice=caution"])
		g.me.position = Vector2(1078, 606)      # in the reeds, out of sight
		var held := 0
		var moved := {}
		var from := {}
		var first := 0.0
		var early := []
		var most := 0
		for f in g.danger.folk: from[f.p] = f.p.position
		var folk: Array = g.danger.folk.duplicate()
		for i in 60 * 70:
			await process_frame
			g.story.v["hp.viriato"] = 3
			if g.mode != "walk": break
			for m in g.danger.men: if m.mode == "hold":
				held += 1
				if first == 0.0: first = g.danger.clock
			var on := {}
			for m in g.danger.men: if m.mode in ["go", "wind"] and m.target != null and is_instance_valid(m.target): on[m.target] = int(on.get(m.target, 0)) + 1
			for n in on.values(): most = maxi(most, n)
			for f in folk:
				if is_instance_valid(f.p) and from.has(f.p) and f.p.position.distance_to(from[f.p]) > 60.0: moved[f.p] = 1
				if f.id != "" and g.story.fate(f.id) != "" and g.danger.clock < f.until and f.nature != "resist": early.append(f.id)
		var fates: Array = g.story.survivors().map(func(id): return "%s %s" % [id, g.story.fate(id)])
		twice.append(fates)
		if turn: continue
		ok(held > 0 and first < 20.0, "soldiers lay hands on people, the first after %.0f s" % first)
		ok(moved.size() >= 8, "%d people run on their own" % moved.size())
		ok(most <= 3, "at most %d go for the same person" % most)
		ok(early.is_empty(), "nobody he knows is taken before he could have come (%s)" % [early])
		ok(folk.size() - g.danger.folk.size() >= 8, "%d of %d are taken, down or gone after 70 s" % [folk.size() - g.danger.folk.size(), folk.size()])
		ok(g.story.fate("tongius") == "dead" and g.story.fate("cilea") == "taken", "Tongius falls fighting, and Cilea is taken")
	ok(twice[0] == twice[1], "the same twice: %s" % [twice[0]])
	# the ditch
	for from in [Vector2(640, 440), Vector2(900, 300)]:
		for to in [Vector2(1140, 300), Vector2(150, 330), Vector2(420, 690)]:
			g.world.fords.clear()
			var way := g.world.way(from, to, 30.0)
			ok(way.is_empty() or Array(way).any(func(p): return p.distance_to(g.danger.gap) < 150.0) or to.x < 1000.0 and (Array(way).any(func(p): return p.y > 600.0 or p.y < 110.0)), "nobody walks through the ditch from %s to %s" % [from, to])
	for line in g.world.map.ditch:
		var a := Vector2(line[1][0], line[1][1])
		var b := Vector2(line[2][0], line[2][1])
		var mid := (a + b) / 2.0
		var out := (b - a).normalized().orthogonal()
		var at := mid + out * 60.0
		for i in 200: at = g.world.settle(at - out)
		var d := (at - mid).dot(out)
		ok(d > World.DITCH * 0.7 and d < World.DITCH + 12.0, "he stops at the lip that is drawn: %.0f px from the middle, drawn %.0f" % [d, World.DITCH])
	# struck down
	await _at("flight", ["voice=caution", "camira=with", "apano=with", "hp.viriato=1"])
	var near: Dictionary = g.danger.men[0]
	g.danger.grace = 0.0
	near.p.position = g.me.position + Vector2(14, 0)
	near.target = g.me
	g.danger._reach(near)
	near.t = 0.0
	for i in 200:
		await process_frame
		if g.mode == "fell": break
	ok(g.mode == "fell" and g.story.fate("camira") == "taken" and g.story.fate("apano") == "with", "whoever pulls him up is taken in his place, the boy last (%s, camira %s, apano %s, strength %d)" % [g.mode, g.story.fate("camira"), g.story.fate("apano"), g.story.hp("viriato")])
	g._get_up()
	await _steps(120)
	ok(g.mode == "walk" and g.story.hp("viriato") == 2 and not g.world.people.has("camira"), "he gets up, and she is not there")
	ok(g.story.open_things().any(func(x): return x.id == "f_reeds"), "and the way out is still open")
	# a blow with the staff
	await _at("flight", ["voice=caution"])
	var man: Dictionary = g.danger.men[1]
	var who: Person = g.world.people.doquirus
	man.p.position = who.position + Vector2(12, 0)
	man.target = who
	g.danger._reach(man)
	ok(man.mode == "hold" and who.busy, "a man takes hold of Doquirus")
	g.me.position = man.p.position + Vector2(16, 0)
	ok(g.danger.strike(Vector2.LEFT) == "off" and man.mode == "stun" and not who.busy and g.story.v.has("pulled.doquirus"), "and is thrown off him")
	ok(man.hp == 3, "the staff does not kill")
	g.story.v.knife = 1
	for i in 3:
		man.mode = "stun"
		g.danger.strike(g.me.position.direction_to(man.p.position))
		g.me.position = man.p.position + Vector2(14, 0)
	ok(man.mode == "down", "the knife he kept does, in the end")


## Those who follow: together, apart, round things, slow when hurt.
func _company() -> void:
	var all := ["apano", "sunua", "cumelius", "camira", "tongius", "tritia", "cilea", "doquirus", "talabus"]
	await _at("wood", all.map(func(id): return id + "=with") + ["roped", "heard_voice"])
	g.danger.men.clear()
	ok(g.world.followers().size() == 9, "nine follow")
	var closest := INF
	var farthest := 0.0
	var inside := 0
	for to in [Vector2(405, 890), Vector2(492, 820), Vector2(850, 700), Vector2(1090, 640), Vector2(1430, 660), Vector2(1590, 180)]:
		for i in 2400:
			var way := g.world.way(g.me.position, to)
			if g.me.position.distance_to(to) < 14.0 or way.size() < 2: break
			g.me.position = g.world.settle(g.me.position.move_toward(way[1], 92.0 * g.pace() / 60.0))
			g.world.follow(1.0 / 60.0, g.me.position)
			await process_frame
			if i > 120 and i % 10 == 0:
				var line := g.world.followers()
				for a in line.size():
					farthest = maxf(farthest, line[a].position.distance_to(g.me.position))
					if g.world.solid(line[a].position) and g.world.settle(line[a].position).distance_to(line[a].position) > 6.0: inside += 1
					for b in a: closest = minf(closest, line[a].position.distance_to(line[b].position))
		ok(g.me.position.distance_to(to) < 20.0, "the company reaches %s" % to)
	await _steps(200)
	ok(farthest < 210.0, "nobody is lost on the way (farthest %.0f px)" % farthest)
	ok(inside == 0, "nobody stands in a tree or in the water (%d times)" % inside)
	var line := g.world.followers()
	closest = INF
	for a in line.size(): for b in a: closest = minf(closest, line[a].position.distance_to(line[b].position))
	ok(closest > 6.0, "nobody stands in anybody at rest (closest %.0f px)" % closest)
	ok(line.all(func(p): return p.position.distance_to(g.me.position) < 140.0), "all are with him when he stops")
	ok(is_equal_approx(g.pace(), 0.84) or g.pace() < 0.9, "the old and the hurt slow him down (%.2f)" % g.pace())
	g.story.v["hp.cumelius"] = 1
	var slow := g.pace()
	g.story.v["hp.cumelius"] = 3
	ok(slow < g.pace(), "a wound slows him more")
	# those who fight, and what it costs
	for who in [["tongius", []], ["cumelius", ["sling_kept"]]]:
		await _at("wood", [who[0] + "=with", "heard_voice"] + who[1])
		var man: Dictionary = g.danger.men[0]
		g.danger.men = [man]
		g.danger.grace = 0.0
		man.p.position = g.me.position + Vector2(50, 0)
		man.notice = 1.0
		man.lost = 3.0
		man.last = g.me.position
		man.face = Vector2.LEFT
		var hit := false
		for i in 60 * 14:
			await process_frame
			g.story.v["hp.viriato"] = 3
			if man.hp < 3: hit = true
		ok(hit, "%s fights for him (the man has %d strength left)" % [who[0], man.hp])
		ok(g.story.hp(who[0]) < g.story.whole(who[0]) or man.mode == "down", "and it costs something (%d of %d left)" % [g.story.hp(who[0]), g.story.whole(who[0])])
	await _at("wood", ["cumelius=with", "heard_voice"])
	ok(g.danger._skill(g.world.people.cumelius) == "", "without his sling he does not")
	# death
	await _at("wood", ["tongius=with", "hp.tongius=1", "heard_voice"])
	var man: Dictionary = g.danger.men[0]
	man.p.position = g.world.people.tongius.position + Vector2(14, 0)
	man.target = g.world.people.tongius
	g.danger._blow(man)
	await _steps(5)
	ok(g.story.fate("tongius") == "dead" and g.world.followers().is_empty(), "a companion can be killed")
	g._resume(g._saved())
	await _steps(150)
	ok(g.story.fate("tongius") == "dead" and not g.world.people.has("tongius"), "and is still dead when the story is taken up again")


## The prisoners at the fire: seen, passed by, called away from, untied one by one.
func _wood() -> void:
	var facts := ["heard_voice", "cilea=taken", "camp.cilea", "tritia=taken", "camp.tritia", "apano=taken", "cumelius=with", "roped"]
	await _at("wood", facts)
	ok(g.world.people.has("cilea") and g.world.people.has("tritia") and not g.world.people.has("apano"), "who was taken last sits by the fire, who was taken first is far away")
	ok(not g.world.way(Vector2(1220, 650), Vector2(1610, 150), 30.0).is_empty(), "one can walk by")
	g.me.position = Vector2(1220, 700)
	await _steps(30)
	ok(g.story.v.has("camp_seen"), "they are seen from the trees")
	var before: Array = g.danger.men.filter(func(m): return m.g.get("camp", false)).map(func(m): return m.p.position.distance_to(Vector2(1000, 610)))
	g.use(g.story.open_things().filter(func(x): return x.id.begins_with("n_lure"))[0])
	await _steps(420)
	var after: Array = g.danger.men.filter(func(m): return m.g.get("camp", false)).map(func(m): return m.p.position.distance_to(Vector2(1000, 610)))
	ok(range(before.size()).all(func(i): return after[i] > 150.0), "Cumelius draws both of them off: %s" % [after.map(func(d): return roundi(d))])
	g.use(g.story.open_things().filter(func(x): return x.id == "n_free.cilea")[0])
	await _steps(120)
	ok(g.story.fate("cilea") == "with" and g.world.people.cilea in g.world.followers() and g.story.fate("tritia") == "taken", "Cilea is untied and follows; her sister still sits there")
	ok(g.world.people.cilea.position.distance_to(g.me.position) < 160.0 or g.world.people.cilea.goal != Vector2.INF, "she walks to him, she is not moved there")
	g.use(g.story.open_things().filter(func(x): return x.id == "n_strangers")[0])
	await _steps(5)
	ok(g.story.v.has("strangers_free"), "the strangers go their own way")
	await _steps(400)
	ok(not is_instance_valid(g.world.people.get("rope0")) and g.danger.prey().size() > 0, "and once they are gone nobody looks for them")
	g.story.apply(["@night"])
	ok(g.story.outcome().people.filter(func(p): return p.id == "tritia")[0].fate == "taken_captive", "who is left there is remembered as left")
	# all by himself
	await _at("wood", ["heard_voice"])
	for to in [Vector2(636, 190), Vector2(1610, 150)]: ok(not g.world.way(g.me.position, to, 40.0).is_empty(), "alone, without rope or guide, there is a way to %s" % to)
	# eyes
	var o := Vector2.ZERO
	var ahead := Vector2(110, 0)
	var see := func(at, hidden, gait, lit := false, blocked := false): return Danger.sees(o, Vector2.RIGHT, 150, at, hidden, gait, lit, blocked)
	ok(see.call(ahead, false, 1) > 0.0 and see.call(ahead / 2, false, 1) > see.call(ahead, false, 1), "seen in front, more plainly the closer")
	ok(see.call(-ahead, false, 1) == 0.0 and see.call(ahead * 2, false, 1) == 0.0, "not behind him, not from afar")
	ok(see.call(Vector2(0, 60), false, 1) > 0.0 and see.call(Vector2(0, 100), false, 1) == 0.0, "from the corner of the eye only half as far")
	ok(see.call(ahead, false, 0) == 0.0 and see.call(ahead, false, 0, true) > 0.0, "whoever keeps still in the dark is harder to see than by a fire")
	ok(see.call(Vector2(170, 0), false, 1) == 0.0 and see.call(Vector2(170, 0), false, 2) > 0.0, "whoever runs is seen from farther")
	ok(see.call(Vector2(30, 0), true, 0) == 0.0 and see.call(Vector2(30, 0), true, 1) > 0.0 and see.call(Vector2(60, 0), true, 1) == 0.0, "a thicket hides him well when he keeps still, and less when he moves in it")
	ok(see.call(Vector2(-25, 0), false, 1) > 0.0 and see.call(Vector2(-25, 0), false, 0) == 0.0 and see.call(Vector2(-70, 0), false, 2) > 0.0, "heard close behind walking, farther running, not standing")
	ok(see.call(ahead, false, 1, false, true) == 0.0, "not through a trunk")
	ok(Danger.HUNT < Prologue.RUN * 0.72, "one can outrun them even holding everybody up (%.0f against %.0f)" % [Danger.HUNT, Prologue.RUN * 0.72])
	# torches: whatever is done, it ends
	for smother in [true, false]:
		await _at("torches", ["fire=small", "apano=with", "camira=with"])
		if smother: g.use(g.story.open_things().filter(func(x): return x.id == "t_smother")[0])
		var had := g.story.with().size()
		for i in 60 * 40:
			await process_frame
			if g.mode == "fell": g._get_up()
			if g.story.v.b != "torches": break
		ok(g.story.v.b == "care", "the torches go by (fire %s, %d of %d still there)" % ["out" if smother else "left burning", g.story.with().size(), had])
		if smother: ok(g.story.with().size() == had, "and find nobody in the dark")
		else: ok(g.story.with().size() == had - 1 and g.story.fate("camira") == "taken", "a fire left burning costs somebody")


## How each man moves for a while: quick turns to and fro, steps back at once after a step, the ground covered, the points of the round reached.
func _watch(secs: float, each := Callable()) -> Dictionary:
	var out := {}
	for i in int(secs * 60):
		await process_frame
		g.story.v["hp.viriato"] = 3
		if g.mode != "walk": break
		if each.is_valid(): each.call()
		for m in g.danger.men:
			if not out.has(m.g.id): out[m.g.id] = {"at": m.p.position, "left": m.p.left, "by": Vector2.ZERO, "turned": -999, "shakes": 0, "back": 0, "went": 0.0, "legs": {}}
			var o: Dictionary = out[m.g.id]
			var by: Vector2 = m.p.position - o.at
			if m.p.left != o.left:
				if i - o.turned < 24: o.shakes += 1
				o.turned = i
			if by.dot(o.by) < -0.001 and m.mode == "go": o.back += 1
			o.went += by.length()
			for k in m.path.size(): if m.p.position.distance_to(m.path[k]) < 8.0: o.legs[k] = 1
			o.at = m.p.position; o.left = m.p.left; o.by = by
	return out


func _steady(out: Dictionary, what: String) -> void:
	var worst := 0
	var back := 0
	for id in out:
		worst = maxi(worst, out[id].shakes)
		back = maxi(back, out[id].back)
	ok(not out.is_empty() and worst <= 1 and back <= 4, "%s: nobody shakes (at most %d quick turns, %d steps back; it was 2049)" % [what, worst, back])


## Sentries: they walk their whole round without shaking, notice what can be noticed, and know no more than they have seen.
func _sentries() -> void:
	await _at("wood", ["heard_voice", "camp_seen"])
	g.me.position = Vector2(40, 960)
	var out: Dictionary = await _watch(45)
	_steady(out, "on their rounds")
	ok(g.danger.men.all(func(m): return out[m.g.id].legs.size() == m.path.size()), "each reaches every point of his round: %s" % [g.danger.men.map(func(m): return "%s %d/%d" % [m.g.id, out[m.g.id].legs.size(), m.path.size()])])
	for q in [Vector2(700, 260), Vector2(1000, 330), Vector2(1370, 740), Vector2(1200, 780), Vector2(470, 300)]:
		await _at("wood", ["heard_voice", "camp_seen"])
		_steady(await _watch(12, func(): g.me.position = q; g.danger._me_safe = 1.0), "somebody stands at %s" % q)
	await _at("wood", ["heard_voice", "camp_seen", "cumelius=with", "lured"])
	g.me.position = Vector2(40, 960)
	_steady(await _watch(13), "called away from the fire")
	for f in [["fire=small"], ["fire=small", "smothered"]]:
		await _at("torches", f + ["apano=with", "camira=with"])
		g.me.position = Vector2(1090, 300)
		_steady(await _watch(22), "torches, %s" % [f])
	# one man alone, looking east, and somebody at different places
	var alone := func(at: Vector2, more := []) -> Dictionary:
		await _at("wood", ["heard_voice", "camp_seen"] + more)
		var m: Dictionary = g.danger.men[0]
		for o in g.danger.men: if o != m: o.p.queue_free()
		g.danger.men = [m]
		g.danger.grace = 0.0
		m.path = [Vector2(860, 200)]; m.leg = 0; m.wait = 0.0
		m.p.position = Vector2(860, 200); m.face = Vector2.RIGHT
		g.me.position = at
		return m
	var m: Dictionary = await alone.call(Vector2(975, 215))
	var t := 0
	for i in 300:
		g.me.position.x -= 0.4 if i % 80 < 40 else -0.4      # up and down, in the open
		m.face = Vector2.RIGHT
		await process_frame
		if m.lost > 0.0: break
		t = i
	ok(m.lost > 0.0 and t > 40, "walking in the open before him is noticed, after %.1f s" % (t / 60.0))
	m = await alone.call(Vector2(1010, 150))
	m.p.position = Vector2(930, 160)
	m.path = [Vector2(930, 160)]
	await _steps(240)
	ok(m.notice < Danger.LOOK, "keeping still in a thicket 80 px before him is not (%.2f)" % m.notice)
	m = await alone.call(Vector2(840, 300), ["camira=with", "sunua=with"])
	for p in g.world.followers(): p.position = Vector2(900, 320)
	await _steps(90)
	ok(g.world.followers().all(func(p): return g.world.covered(p.position)), "those who follow come into the thicket with him")
	m.p.position = Vector2(905, 230); m.path = [Vector2(905, 230)]
	g.world.people.camira.position = Vector2(960, 250)
	g.world.people.camira.busy = true
	m.face = Vector2.RIGHT
	for i in 400:
		await process_frame
		if m.lost > 0.0: break
	ok(m.lost > 0.0 and m.target == g.world.people.camira, "one of them out in the open gives them away")
	# he goes where he last saw somebody, not where they are
	m = await alone.call(Vector2(940, 215))
	m.notice = 1.0
	await _steps(3)
	var last: Vector2 = m.last
	ok(m.lost > 0.0, "he comes")
	g.me.position = Vector2(1160, 320)
	var nearest := INF
	var there := INF
	var sought := false
	for i in 60 * 14:
		await process_frame
		nearest = minf(nearest, m.p.position.distance_to(g.me.position))
		there = minf(there, m.p.position.distance_to(last))
		sought = sought or m.seek > 0.0
	ok(there < 14.0 and nearest > 120.0 and sought, "to the place where he saw him, and looks about there, not after him through the trees")
	ok(not m.looks and m.lost <= 0.0 and m.p.position.distance_to(m.path[0]) < 60.0, "and goes back to his post (%.0f px from it)" % m.p.position.distance_to(m.path[0]))
	# he calls the others, and only those who can hear him
	await _at("wood", ["heard_voice", "camp_seen"])
	g.danger.grace = 0.0
	var a: Dictionary = g.danger.men[0]; var b: Dictionary = g.danger.men[1]; var c: Dictionary = g.danger.men[2]
	b.p.position = a.p.position + Vector2(150, 20)
	g.me.position = a.p.position + Vector2(60, 0); a.face = Vector2.RIGHT; b.face = Vector2.RIGHT; a.notice = 1.0
	g.danger.heard.clear()
	g.danger._keep_watch(a, 0.016, false)
	ok(b.seek > 0.0 and c.seek <= 0.0 and b.notice < 1.0, "his shout brings who is near to look, and nobody else")


## Two ways through the wood, and three through the night at the shelter, for one and for many: from thicket to thicket, waiting for them to pass.
func _routes() -> void:
	var ways := {"over the ridge": [[190, 690], [250, 430], [440, 350], [545, 90], [730, 150], [1010, 150], [1300, 210], [1470, 280], [1610, 160]],
		"round below it": [[405, 890], [610, 800], [850, 700], [1090, 640], [1430, 660], [1530, 520], [1620, 330], [1610, 160]]}
	for name in ways:
		for with in [[], ["apano", "camira", "tongius"], ["apano", "sunua", "cumelius", "camira", "tongius", "tritia", "cilea", "doquirus"]]:
			await _at("wood", ["heard_voice", "camp_seen", "roped"] + with.map(func(id): return id + "=with"))
			g.world.follow(0.0, g.me.position)
			var seen := 0
			var was := false
			var secs := 0.0
			var hit := {}
			for q in ways[name]:
				var to := Vector2(q[0], q[1])
				var held := 0.0
				var way := PackedVector2Array()
				for i in 60 * 60:
					if g.mode == "fell":
						hit.fell = int(hit.get("fell", 0)) + 1
						g._get_up()
					if g.mode != "walk" or g.me.position.distance_to(to) < 10.0: break
					var safe := g.danger.men.all(func(m): return m.p.position.distance_to(Geometry2D.get_closest_point_to_segment(m.p.position, g.me.position, g.me.position.move_toward(to, 190.0))) > 115.0)
					if g.world.covered(g.me.position) and not safe and held < 24.0: held += 1.0 / 60.0
					else:
						if i % 20 == 0 or way.size() < 2: way = g.world.way(g.me.position, to)
						while way.size() > 1 and g.me.position.distance_to(way[0]) < 6.0: way.remove_at(0)
						if way.is_empty(): break
						var chased := g.danger.men.any(func(m): return m.lost > 0.0)
						g.me.shift(g.world.settle(g.me.position.move_toward(way[0], (Prologue.RUN if chased else Prologue.SPEED) * g.pace() / 60.0)))
					await process_frame
					secs += 1.0 / 60.0
					var now := g.danger.men.any(func(m): return m.lost > 0.0)
					if now and not was: seen += 1
					was = now
			var left := g.story.with().size()
			await _steps(240)
			ok(g.me.position.distance_to(Vector2(1610, 160)) < 40.0, "%s with %d: gets there in %.0f s, chased %d times, %d still with him" % [name, with.size(), secs, seen, left])
			ok(g.world.followers().all(func(p): return p.position.distance_to(g.me.position) < 240.0), "  and nobody is left standing on the way")
			ok(seen <= (1 if with.size() < 8 else 2), "  mostly unseen")
	# the torches: put it out, lead them off, or have it burn
	for how in ["smother", "lead", "nothing"]:
		await _at("torches", ["fire=small", "apano=with", "camira=with", "cumelius=with"])
		if how == "smother": g.use(g.story.open_things().filter(func(x): return x.id == "t_smother")[0])
		var had := g.story.with().size()
		var chased := false
		for i in 60 * 70:
			await process_frame
			if g.mode == "fell": g._get_up()
			if g.story.v.b != "torches": break
			if how != "lead" or g.mode != "walk": continue
			var man := g.danger._soldier_near(g.me.position)
			chased = chased or g.danger.men.any(func(m): return m.lost > 0.0)
			var to := Vector2(530, 470) if not chased else Vector2(1090, 300)      # shows himself at the stream, and runs for the trees
			var way := g.world.way(g.me.position, to)
			if way.size() > 1 and g.me.position.distance_to(to) > 10.0 and (chased or man.distance_to(g.me.position) > 60.0): g.me.shift(g.world.settle(g.me.position.move_toward(way[1], (Prologue.RUN if chased else Prologue.SPEED) / 60.0)))
		ok(g.story.v.b == "care", "%s: the night goes on (%d of %d still there)" % [how, g.story.with().size(), had])
		ok((g.story.with().size() == had) == (how != "nothing"), "  and it costs %s" % ("somebody" if how == "nothing" else "nobody"))


## Taken up again in the middle of anything.
func _save() -> void:
	for beat in ["flight", "wood", "care", "stones"]:
		await _at(beat, ["apano=with", "hp.apano=1", "sunua=dead", "cumelius=taken", "camp.cumelius", "food=2"])
		g.me.position = g.world.settle(g.me.position + Vector2(20, 10))
		g._keep()
		var kept := g.story.v.duplicate()
		var at := g.me.position
		g.free()
		g = load("res://main.tscn").instantiate()
		g.save_path = SAVE
		root.add_child(g)
		await process_frame
		g._resume(g._saved())
		await _steps(100)
		var same := func(k): return str(g.story.v.get(k, "")) == str(kept.get(k, ""))
		ok(["b", "apano", "hp.apano", "sunua", "cumelius", "camp.cumelius"].all(same) and g.me.position.distance_to(at) < 30.0, "%s: the same people in the same state, in the same place" % beat)
		ok(not g.world.people.has("sunua") or beat == "stones", "the dead are not there")
		g.go_back()
		await _steps(120)
		ok(g.story.v.b == beat and g.story.fate("apano") == "with", "and one can go back a little")
	DirAccess.remove_absolute(SAVE)
