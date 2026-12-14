extends Node2D
## Oxthraca visual preview. It loads the exported exploration scenario into the existing map and renderer.
## This is a camera viewer only: no character controller, no combat and no discovery runtime.
## Future direct control of Viriato belongs to the hybrid adapter or a local scene; this scene does not invent one.

const DATA_PATH := "res://data/scenarios/oxthraca-ruins.json"

var map: EaglesRoadMap
var map_renderer: MapRenderer2D
var cam: TacticalCamera2D
var data: Dictionary = {}
var ui: CanvasLayer

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.075, 0.082, 0.072))
	data = ScenarioMapLoader.load_file(DATA_PATH)
	map = EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, data)
	if not bool(report.get("ok", false)):
		push_error("Oxthraca preview refused: %s" % str(report.get("errors", [])))
		return

	map_renderer = MapRenderer2D.new()
	map_renderer.name = "MapRenderer2D"
	add_child(map_renderer)
	map_renderer.setup(map)
	map_renderer.set_sky(VauArt.SKY_RAIN)

	cam = TacticalCamera2D.new()
	cam.name = "TacticalCamera2D"
	add_child(cam)
	var exploration: Dictionary = data.get("exploration", {})
	var focus := Vector2(512.0, 350.0)
	if exploration.has("camera_focus"):
		focus = ScenarioMapLoader.vec2(exploration["camera_focus"])
	cam.frame(focus, float(exploration.get("camera_zoom", 1.65)))
	_build_ui()

func _process(delta: float) -> void:
	if cam == null:
		return
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	cam.step(minf(delta, 0.05), pan, Input.is_key_pressed(KEY_SHIFT))
	map_renderer.update_visuals(minf(delta, 0.05), [])

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if (ev as InputEventKey).keycode == KEY_ESCAPE:
			get_tree().quit()
			return
	if cam != null:
		cam.handle_input(ev)

func set_ui_visible(value: bool) -> void:
	if ui != null:
		ui.visible = value

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "PreviewLabels"
	add_child(ui)

	var title := Label.new()
	title.text = "OXTHRACA"
	title.position = Vector2(28, 22)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.90, 0.86, 0.75))
	title.add_theme_constant_override("outline_size", 7)
	title.add_theme_color_override("font_outline_color", Color(0.07, 0.06, 0.05, 0.92))
	ui.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Ruins of a Lusitanian settlement. Abandoned before the campaign."
	subtitle.position = Vector2(30, 60)
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.74, 0.65))
	subtitle.add_theme_constant_override("outline_size", 5)
	subtitle.add_theme_color_override("font_outline_color", Color(0.07, 0.06, 0.05, 0.9))
	ui.add_child(subtitle)

	var hint := Label.new()
	hint.text = "WASD or arrows: look   Wheel: zoom   Shift: faster   Esc: close"
	hint.position = Vector2(30, 92)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.68, 0.66, 0.59, 0.9))
	hint.add_theme_constant_override("outline_size", 4)
	hint.add_theme_color_override("font_outline_color", Color(0.07, 0.06, 0.05, 0.85))
	ui.add_child(hint)
