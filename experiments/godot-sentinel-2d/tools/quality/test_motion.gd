extends SceneTree
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
var errors := 0

func check(ok: bool, label: String):
	if not ok:
		push_error(label)
		errors += 1

func _initialize():
	var sp := Sprite2D.new()
	for role in Motion.TABLE.roles:
		for v in 4:
			for name in Motion.TABLE.clips:
				for col in Motion.TABLE.clips[name].count:
					Motion.pose(sp,role,v,name,col)
					check(sp.frame_coords.x == col and sp.get_rect().size == Vector2(72,56) and sp.get_rect().end.y == 3, name)
	var map := EaglesRoadMap.new()
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var h := sim.hero
	var d := {"sp":sp, "root":sp, "role":"viriato", "look":0, "ammo":h.ammo, "throwing":false}
	for event in [
		[{"windup_t":0.07, "windup_max":0.08},"cut",0],
		[{"windup_t":0.0, "strike_anim_t":0.26},"cut",3],
		[{"ammo":h.ammo-1, "strike_anim_t":0.24},"throw",4],
		[{"strike_anim_t":0.0, "parry_flash_t":0.28},"parry",1],
		[{"parry_flash_t":0.0, "shield_dropped":true},"drop",0],
		[{"anim_t":2.1},"flee",2],
		[{"alive":false,"death_t":0.0},"fallen",6]]:
		for key in event[0]:
			h.set(key, event[0][key])
		Motion.sync(d,h,0.5 if d.has("drop_at") else 0.0,Color.WHITE)
		check(sp.frame_coords == Vector2i(event[2], Motion.TABLE.clips[event[1]].row),event[1])
	sp.free()
	sim.dispose()
	print("Motion atlas and timer alignment errors: ", errors)
	quit(int(errors > 0))
