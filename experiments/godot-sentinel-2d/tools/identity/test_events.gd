extends SceneTree
# Presentation-only fixtures. This runs on both the base and the V3 checkout.
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
var errors := 0

func check(ok: bool, label: String):
	if not ok:
		push_error(label)
		errors += 1

func _initialize():
	var map := EaglesRoadMap.new()
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var sp := Sprite2D.new()
	for role in Motion.TABLE.roles.slice(1):
		for variant in 4:
			for clip in Motion.TABLE.unshielded:
				for col in Motion.TABLE.clips[clip].count:
					Motion.pose(sp, role, variant, clip, col, true)
					check(sp.frame_coords.x == col and sp.get_rect().size == Vector2(72,56), clip)
	if sim.has_signal(&"anim_event"):
		var f = sim.fighters.filter(func(unit): return unit.role == "legionario" and not unit.is_officer)[0]
		var d := {"root":sp, "sp":sp, "look":0, "role":"legionario", "ammo":f.ammo, "v3":true, "throwing":false}
		var cue := func(ev):
			if ev.id == f.id:
				Motion.on_event(d, ev, sim.sim_time)
		sim.connect(&"anim_event", cue)
		var frames := func(clip, first, last):
			Motion.sync(d, f, sim.sim_time, Color.WHITE)
			check(sp.frame_coords.y == Motion.TABLE.clips[clip].row and sp.frame_coords.x >= first and sp.frame_coords.x <= last, clip)
		f.vel = Vector2.ZERO
		f.set("throw_windup_t",.12)
		sim.emit_signal(&"anim_event",{"id":f.id,"type":"throw_windup","dur":.24})
		frames.call("throw",2,2)
		f.set("throw_windup_t",0)
		frames.call("ready",0,3)
		f.strike_anim_t = .24
		sim.emit_signal(&"anim_event",{"id":f.id,"type":"throw_release"})
		frames.call("throw",4,4)
		f.strike_anim_t = 0
		f.blocking = true
		frames.call("defence",0,5)
		f.block_recoil_t = .20
		sim.emit_signal(&"anim_event",{"id":f.id,"type":"block_impact"})
		frames.call("defence",6,6)
		f.block_recoil_t = 0
		f.blocking = false
		sim.emit_signal(&"anim_event",{"id":f.id,"type":"disengage"})
		frames.call("retreat",0,7)
		sim.sim_time = .5
		sim.emit_signal(&"anim_event",{"id":f.id,"type":"fatigue_changed","tier":2})
		frames.call("recovery",0,5)
		sim.call("_trigger_fighter_panic",f)
		frames.call("drop",0,0)
		sim.sim_time = 1.0
		frames.call("flee",0,7)
		f.set("foes_near",0)
		f.set("support_allies",2)
		sim.call("_try_rally_fighter",f)
		frames.call("recovery",6,11)
		f.vel = Vector2(30,0)
		Motion.sync(d, f, 1.1, Color.WHITE)
		check(sp.texture == Motion.UNSHIELDED, "rallied walk")
		f.strike_anim_t = .24
		Motion.sync(d, f, 1.2, Color.WHITE)
		check(sp.texture == Motion.UNSHIELDED and sp.frame_coords.y % 6 == 1, "rallied cut")
		sim.disconnect(&"anim_event", cue)
		print("V3 signal cases executed")
	else:
		print("V0.6 atlas only. Run signal cases on the V3 checkout.")
	sp.free()
	sim.dispose()
	print("Presentation errors = ", errors)
	quit(int(errors > 0))
