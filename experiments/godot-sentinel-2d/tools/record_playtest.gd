extends SceneTree
## Records a short, scripted playtest of the imported Mountain Pass with the real renderer.
##   godot --path . --resolution 1280x720 -s res://tools/record_playtest.gd -- --out=<dir>
## Saves PNG frames. Assemble them with tools/playtest_gif.py. The script sends ordinary game commands (preset,
## select, move, attack, withdraw); it never changes simulation rules or draws its own overlays.

const SCENE := "res://scenes/mountain_pass_playtest.tscn"
const CAPTURE_DT := 0.12
const WIDTH := 800
const MAX_REAL_SECONDS := 90.0

var main: Node
var out_dir := "user://playtest-frames"
var _frame := 0
var _preset_done := false
var _begun := false
var _moved := false
var _attacked := false
var _withdrawn := false
var _ended_at := -1.0
var _last_follow := -1.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	Engine.time_scale = 1.35
	main = load(SCENE).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	main.hud.show_menu(false)
	var started := Time.get_ticks_msec()
	var next_capture := 0.0
	while true:
		var t := float(Time.get_ticks_msec() - started) / 1000.0
		_direct(t)
		await process_frame
		if t >= next_capture:
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			img.resize(WIDTH, int(WIDTH * 9.0 / 16.0), Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/frame_%04d.png" % [out_dir, _frame])
			_frame += 1
			next_capture += CAPTURE_DT
		if _ended_at >= 0.0 and t - _ended_at > 2.5:
			break
		if t > MAX_REAL_SECONDS:
			break
	print("recorded %d frames to %s (mode=%s, sim=%.1fs)" % [_frame, out_dir, main.sim.mode, main.sim.sim_time])
	quit()


func _direct(t: float) -> void:
	if not _preset_done and t >= 0.8:
		_preset_done = true
		main._apply_preset(["mountain-pass-ambush.concealment.north-verge", "mountain-pass-ambush.barricade.west-verge"])
		main.cam.frame(Vector2(470, 300), 2.05)
	if not _begun and t >= 2.4:
		_begun = true
		main._begin_ambush()
		main.cam.frame(Vector2(860, 330), 2.0)
	if not _begun:
		return
	var sim: BattleSim2D = main.sim
	var g1: BattleSim2D.Group2D = sim.lus_groups[0]
	if not _moved and sim.sim_time >= 0.8:
		_moved = true
		main.select_group_by_id(g1.id, false)
		sim.cmd_move([g1], Vector2(540, 310))
		main.hud.show_toast("Wolves move to the road", 2.4)
	if not _attacked and _moved and sim.sim_time >= 4.2:
		_attacked = true
		sim.cmd_attack([g1], sim.rom_groups[2], false)
		main.hud.show_toast("Wolves strike the skirmish screen", 2.6)
	if _attacked and not _withdrawn and sim.sim_time >= 10.5:
		_withdrawn = true
		sim.cmd_withdraw(sim.lus_groups)
		main.hud.show_toast("Break contact — all squads to the exits", 3.0)
		main.cam.frame(Vector2(820, 480), 1.75)
	if _moved and not _withdrawn and t - _last_follow > 0.5:
		_last_follow = t
		if g1.alive_count() > 0:
			main.cam.frame(g1.centroid(), 2.1)
	if _withdrawn and t - _last_follow > 0.8:
		_last_follow = t
		var g := _living_group()
		if g != null:
			main.cam.frame(g.centroid(), 1.9)
	if sim.mode == "ended" and _ended_at < 0.0:
		_ended_at = t
		main.cam.frame(Vector2(560, 340), 1.6)

func _living_group() -> BattleSim2D.Group2D:
	for g in main.sim.lus_groups:
		if g.alive_count() > 0:
			return g
	return null
