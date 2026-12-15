extends SceneTree
# Fixed-step screen recording from the project viewport. Pass folder and scenario.
var folder: String
var stream: FileAccess
var mode: String

func _initialize():
	call_deferred("run")

func run():
	var args := OS.get_cmdline_user_args()
	folder = args[0]
	mode = args[1]
	var scene: String = {"visit":"oxthraca_exploration","world":"main","combat":"hybrid_combat","drill":"hybrid_combat"}[mode]
	var game = load("res://scenes/" + scene + ".tscn").instantiate()
	if mode == "visit":
		game.state_path = "user://art-review-%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	if mode in ["combat", "drill"] and not "anim_event" in load("res://scripts/hybrid/hybrid_sim.gd").get_script_signal_list().map(func(e): return e.name):
		push_error("Combat recording requires the V3 test checkout")
		quit(2)
		return
	stream = FileAccess.open(folder.path_join(mode+".mjpeg"), FileAccess.WRITE)
	if not stream:
		quit(1)
		return
	match mode:
		"visit": await visit(game)
		"world": await world(game)
		"combat": await fight(game)
		"drill": await drill(game)
	stream.close()
	quit()

func shot(label := "", record := false):
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if label != "":
		img.save_png(folder.path_join(label+".png"))
	if record:
		stream.store_buffer(img.save_jpg_to_buffer(.93))

func visit(g):
	g.set_process(false)
	g.hud.visible = false
	for focus in [["ruins",512,320,1.4],["court",500,328,2.8],["lookout",837,180,2.8]]:
		g.cam.frame(Vector2(focus[1],focus[2]), focus[3])
		g.map_renderer.update_visuals(.15,[g.avatar.position])
		await process_frame
		await shot(focus[0])
	g.hud.visible = true
	g.cam.frame(g.avatar.position,2.65)
	var nav = load("res://scripts/sim/nav_2d.gd").new(g.map)
	var way := PackedVector2Array()
	var destinations := [Vector2(504,488),Vector2(504,360),Vector2(440,328)]
	var pause := 8
	for i in 120:
		for j in 4:
			g.set_scripted_input(Vector2.ZERO)
			if pause > 0:
				pause -= 1
			elif not destinations.is_empty():
				if way.is_empty():
					way = nav.find_path(g.avatar.position, destinations[0])
				while way.size() and way[0].distance_to(g.avatar.position) < 5:
					way.remove_at(0)
				if way.size():
					g.set_scripted_input(g.avatar.position.direction_to(way[0]))
				else:
					print("Visit ", g.avatar.position, " ", g.try_interact())
					destinations.pop_front()
					pause = 55
			g.advance(1.0/60)
		await shot("arrival" if i == 16 else "",true)

func world(g):
	g.hud.paused = true
	var copy: Dictionary = g.state.duplicate(true)
	var r = g.ctx.region
	copy.intel.explored = "1".repeat(r.width*r.height)
	for id in r.sites:
		copy.intel.sites[id] = "known"
	g._start(copy)
	g._follow = false
	g.map.atlas = true
	g.map.names_visible = false
	g.map.scale = Vector2.ONE*g._zoom_min()
	g.hud_layer.visible = false
	for i in 10: await process_frame
	await shot("atlas")
	g.map.scale = Vector2.ONE*.83
	g.map.position = Vector2(800,450) - Vector2(80,54)*28*.83
	for i in 3: await process_frame
	await shot("hills")
	g.hud_layer.visible = true
	g.map.names_visible = true
	g.map.scale = Vector2.ONE*1.52
	g.map.position = Vector2(800,450) - Vector2(copy.company.pos[0],copy.company.pos[1])*28*1.52
	g._follow = true
	g.hud.speed = 4
	g.hud.paused = false
	var commands = load("res://scripts/campaign/sim/commands.gd")
	print("March ", commands.move_to(copy,g.ctx,r.site_pos("vau")))
	for i in 120:
		if i == 87:
			g.hud.paused = true
			g.selected = "vau"
		await shot("travel" if i==33 else ("panel" if i==117 else ""),true)
	print("Destination ", copy.company.pos)

func fight(g):
	g.set_process(false)
	g.start_skirmish_mode(1,147)
	var sim = g.sim
	var events: Dictionary = {}
	sim.anim_event.connect(func(e): events[e.type] = int(events.get(e.type,0))+1)
	for sq in sim.lus_squads:
		sim.select_squad_key(sq.key,false)
		sim.cmd_attack_area(sim.selected_squads(),sim.rom_squads[0].centroid())
	var focus: Vector2 = sim.hero.pos + Vector2(45,0)
	for i in 156:
		var h = sim.hero
		var goal: Vector2 = h.pos
		var nearest := INF
		for f in sim.fighters:
			if f.side == "rom" and f.alive and not f.extracted and f.pos.distance_to(h.pos) < nearest:
				nearest = f.pos.distance_to(h.pos)
				goal = f.pos
		sim.input_aim_world = goal
		sim.input_move = h.pos.direction_to(goal) if nearest > 29 and i > 24 else Vector2.ZERO
		if i == 6: sim.queue_hero_throw()
		sim.input_block = i >= 45 and i < 75
		if i > 75 and i % 9 == 0: sim.queue_hero_attack()
		if i == 119:
			sim.select_squad_key(2,false)
			sim.cmd_retreat(sim.selected_squads())
		var ticks := 1 if i < 26 else 4
		for j in ticks: sim.step()
		focus = focus.lerp(h.pos+Vector2(36,0),.115)
		g.cam.frame(focus,3.55)
		var points := []
		for unit in sim.fighters:
			if unit.alive and not unit.extracted: points.append(unit.pos)
		g.map_renderer.update_visuals(ticks/60.0,points)
		g.battle_renderer.step_visuals(ticks/60.0)
		g.hud.sync(sim)
		await shot({11:"anticipate",16:"release",61:"defend",126:"withdraw"}.get(i,""),true)
	print("Events ",events)
	print("Battle ",sim.sim_time," ",sim.stats)

# Isolated presentation fixture. Pose both actors in a clearing and call the
# V3 transitions explicitly. No simulation steps, save, RNG or campaign result.
func drill(g):
	g.set_process(false)
	g.start_skirmish_mode(1,147)
	g.hud.visible = false
	var sim = g.sim
	var h = sim.hero
	var l = sim.fighters.filter(func(f): return f.role=="legionario" and not f.is_officer)[0]
	var focus: Vector2 = h.pos + Vector2(-110, 30)
	h.pos = focus + Vector2(-68,10)
	l.pos = focus + Vector2(30,10)
	h.facing_left = false
	l.facing_left = true
	h.concealed = false
	l.concealed = false
	g.cam.frame(focus,5.0)
	sim.anim_event.connect(func(e): print("Cue ", e.type," ",e.get("state","")))
	for i in 96:
		sim.sim_time = i / 30.0
		if i == 5:
			h.throw_dir = Vector2.RIGHT
			h.throw_windup_max = .16
			sim.anim_event.emit({"type":"throw_windup","id":h.id,"dur":.16,"kind":"javelin"})
		h.throw_windup_t = .16*(10-i)/5.0 if i>=5 and i<10 else 0.0
		if i == 10: sim._release_hero_throw()
		if i>=10 and i<=18:
			h.strike_anim_t = maxf(0,.24-(i-10)/30.0)
			h.lunge_off = Vector2.RIGHT*h.strike_anim_t*25
			if i<16: sim.projectiles[0].pos = h.pos+Vector2(12+(i-10)*14,-14)
		if i==16:
			sim.projectiles.clear()
			sim.anim_event.emit({"type":"block_impact","id":l.id,"attacker_id":h.id})
		l.block_recoil_t = maxf(0,.2-(i-16)/30.0) if i>=16 else 0.0
		l.blocking = i<39
		l.block_hold_t = i/30.0
		if i==24:
			h.stamina = 10
			sim._update_fatigue_tier(h)
		if i==39: sim._trigger_fighter_panic(l)
		if i>=40 and i<68:
			l.facing_left = false
			l.anim_t += .41
			l.pos.x += 1.65
		if i==68:
			l.support_allies = 2
			l.foes_near = 0
			sim._try_rally_fighter(l)
			l.facing_left = true
		g.map_renderer.update_visuals(1.0/30,[h.pos,l.pos])
		g.battle_renderer.step_visuals(1.0/30)
		await shot({8:"coil",11:"cast",18:"brace",44:"panic",79:"rally"}.get(i,""),true)
