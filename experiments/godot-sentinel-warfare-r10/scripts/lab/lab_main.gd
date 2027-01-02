class_name LabMain
extends Node2D
## R10-A warfare lab: one large battle at a time, on the copied engine.

const STEPS_A_FRAME := 4

var map: EaglesRoadMap
var nav: Nav2D
var sim: HybridSim
var map_renderer: MapRenderer2D
var battle_renderer: HybridRenderer
var cam: TacticalCamera2D
var scenario := {}
var paused := false
var step_us: Array[int] = []      ## what every step of the simulation cost, for the benchmark
var draw_us: Array[int] = []      ## what every frame of drawing them cost the script
var order_us := 0                 ## what the last order given by the benchmark cost
var _acc := 0.0


func _ready() -> void:
	cam = TacticalCamera2D.new()
	add_child(cam)
	cam.min_zoom = 0.4


func load_battle(id: String, men: int, seed := 147) -> bool:
	_close()
	scenario = WarField.scenario(id)
	var made := WarField.build(scenario, men, seed)
	map = made.map
	nav = Nav2D.new(map)
	sim = HybridSim.new(map, nav)
	map_renderer = MapRenderer2D.new()
	map_renderer.battle_lighting = true
	add_child(map_renderer)
	move_child(map_renderer, 0)
	map_renderer.setup(map)
	battle_renderer = HybridRenderer.new()
	add_child(battle_renderer)
	move_child(battle_renderer, 1)
	sim.fx_requested.connect(battle_renderer.add_fx)
	if not sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok: return false
	battle_renderer.setup(sim, map_renderer)
	cam.world_size = Vector2(map.width_px, map.height_px)
	cam.frame(made.encounter.camera_focus, made.encounter.camera_zoom)
	_acc = 0.0
	return true


func _close() -> void:
	if sim != null: sim.dispose()
	sim = null
	for n in [battle_renderer, map_renderer]:
		if is_instance_valid(n): n.queue_free()
	battle_renderer = null
	map_renderer = null


func _process(dt: float) -> void:
	if sim == null: return
	dt = minf(dt, 0.1)
	cam.step(dt, Vector2.ZERO, false)
	if not paused and not sim.ended:
		_acc = minf(_acc + dt, HybridSim.FIXED_DT * STEPS_A_FRAME)
		while _acc >= HybridSim.FIXED_DT:
			var t0 := Time.get_ticks_usec()
			sim.step(HybridSim.FIXED_DT)
			step_us.append(Time.get_ticks_usec() - t0)
			_acc -= HybridSim.FIXED_DT
	var t1 := Time.get_ticks_usec()
	var at: Array = []
	for f in sim.fighters:
		if f.alive and not f.extracted: at.append(f.pos)
	map_renderer.update_visuals(dt, at)
	battle_renderer.step_visuals(dt)
	draw_us.append(Time.get_ticks_usec() - t1)
