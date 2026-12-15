extends Node2D
## One native viewport pixel per sprite pixel on the lower line.
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
const NAMES = ["Viriato", "Lusitanian spearman", "Roman legionary"]
const CLIPS = [
	["Ready", "ready"], ["Walk", "walk"], ["Run", "run"],
	["Attack", "cut", "thrust", "cut"], ["Heavy attack", "heavy", "thrust", "heavy"],
	["Spear", "thrust", "thrust", "block"], ["Shield block", "block"],
	["Parry", "parry"], ["Hit", "hit"], ["Stagger", "stagger"],
	["Retreat", "retreat"], ["Break", "drop"], ["Flight", "flee"],
	["Javelin", "throw", "ready", "block"], ["Collapse", "death"]
]
const IVORY = Color("efe7d2")
const GOLD = Color("dcb66c")
var terrain: MapRenderer2D
var camera: Camera2D
var caption: Label
var probe: Sprite2D
var page := 0
var index := 3
var play_time := 0.0
var paused := false
var speed := 0.5
var look := 0
var reverse := false
var sprites := []
var font: Font = ThemeDB.fallback_font

func _ready():
	texture_filter = TEXTURE_FILTER_NEAREST
	for role in Motion.TABLE.roles.slice(0, 3):
		var set_ := [Sprite2D.new(), Sprite2D.new(), VauArt.make_person(role, 0, 32)]
		for sp in set_:
			add_child(sp)
		sprites.append(set_)

func _unhandled_input(e: InputEvent):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_M, KEY_ESCAPE]:
		show_map(0 if e.keycode == KEY_ESCAPE else (page + 1) % 3)
		return
	if page:
		if e is InputEventKey and e.pressed and e.keycode == KEY_W:
			terrain.set_sky((terrain.sky + 1) % 3)
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			camera.position -= e.relative / camera.zoom
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var anchor := get_global_mouse_position()
			var factor := 1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.2
			camera.zoom = Vector2.ONE * clampf(camera.zoom.x * factor, 0.75, 4)
			camera.force_update_scroll()
			camera.position += anchor - get_global_mouse_position()
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		select_clip(1 if e.position.x > get_viewport_rect().size.x * 0.5 else -1)
	if e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_RIGHT: select_clip(1)
			KEY_LEFT: select_clip(-1)
			KEY_SPACE: paused = not paused
			KEY_S: speed = 1.0 if speed == 0.5 else 0.5
			KEY_V: look = (look + 1) % 4
			KEY_F: reverse = not reverse
			KEY_COMMA, KEY_PERIOD:
				paused = true
				play_time = maxf(0, play_time + (1 if e.keycode == KEY_PERIOD else -1) / 30.0)

func select_clip(delta: int):
	index = posmod(index + delta, CLIPS.size())
	play_time = 0

func show_map(next: int):
	if terrain:
		terrain.free()
	page = next
	for set_ in sprites:
		for sp in set_:
			sp.visible = page == 0
	queue_redraw()
	if page == 0:
		return
	var map := EaglesRoadMap.new()
	if page == 2:
		var data := ScenarioMapLoader.load_file("res://data/scenarios/mountain-pass-ambush.json")
		var report := ScenarioMapLoader.apply(map,data)
		if not report.ok:
			push_error(str(report.errors))
			show_map(0)
			return
	terrain = MapRenderer2D.new()
	add_child(terrain)
	terrain.setup(map)
	camera = Camera2D.new()
	terrain.add_child(camera)
	camera.position = Vector2(512,320)
	camera.zoom = Vector2.ONE * get_viewport_rect().size.y / 640
	probe = Sprite2D.new()
	terrain.depth.add_child(probe)
	var overlay := CanvasLayer.new()
	terrain.add_child(overlay)
	caption = Label.new()
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", IVORY)
	caption.add_theme_constant_override("outline_size",6)
	caption.add_theme_color_override("font_outline_color", Color("141613"))
	caption.position = Vector2(16, 12)
	overlay.add_child(caption)
	caption.text = ("O Vau" if page == 1 else "Mountain Pass") + "     /     Drag   Pan     Wheel   Zoom     W   Weather     M   Next     Esc   Poses"

func _process(dt):
	if page:
		camera.position = camera.position.clamp(Vector2.ZERO, Vector2(1024,640))
		var p := get_global_mouse_position().round()
		probe.visible = terrain.map.passable(p) and Rect2(0,0,1024,640).has_point(p)
		probe.position = p
		Motion.pose(probe, "viriato", 0, "ready", int(terrain.get_time() / 0.35) % 4)
		terrain.update_visuals(dt, [p] if probe.visible else [])
		return
	if not paused:
		play_time += dt * speed
	queue_redraw()

func label(s: String, x: float, y: float, size := 16, color := IVORY):
	draw_string(font, Vector2(x - 400, y).round(), s, HORIZONTAL_ALIGNMENT_CENTER, 800, size, color)

func _draw():
	if page:
		return
	var size := get_viewport_rect().size
	var w := size.x
	var h := size.y
	var k := clampi(int(minf(h / 143, w / 230)), 2, 6)
	var small := 13 if w < 1050 or h < 700 else 16
	var row: Array = CLIPS[index]
	draw_rect(Rect2(Vector2.ZERO, size), Color("101613"))
	for band in [[0.174, 0.338], [0.575, 0.105], [0.735, 0.105]]:
		var r := Rect2(0, h * band[0], w, h * band[1])
		draw_texture_rect(VauArt.tex("meadow"), r, true, Color("b4b1a3"))
		draw_line(r.position, r.position + Vector2(w, 0), Color("80643e"))
	label("SENTINEL    /    MOTION     •     %02d   /   %02d" % [index + 1, CLIPS.size()], w/2, h*0.047, small, GOLD)
	label("‹     " + row[0] + "     ›", w/2, h*0.103, small+10)
	label("V0.5     ·     %d×" % k, w/2, h*0.55, small, GOLD)
	label("V0.5     ·     32 px     /     1×", w/2, h*0.716, small, GOLD)
	label("V0.4     ·     base frames     /     1×", w/2, h*0.878, small, GOLD)
	label(("Paused" if paused else "Playing") + "    ·    %.1f×    ·    Look %d" % [speed, look+1], w/2, h*0.924, small)
	label("Arrows   Action       Space   Pause       ,  .   Step       S   Speed       F   Flip       V   Look       M   Maps", w/2, h*0.973, small, GOLD)
	for j in 3:
		var x := roundf((j+0.5) * w / 3)
		var clip: String = row[j+1] if row.size() > 2 else row[1]
		var info: Dictionary = Motion.TABLE.clips[clip]
		var t := fmod(play_time * 1000, info.ms + (0 if info.loop else 265))
		var u: float = minf(t / info.ms, 0.999)
		var col := Motion.phase(clip, u)
		var role: String = Motion.TABLE.roles[j]
		var variant := int(clip == "thrust") if j == 0 else look
		label(NAMES[j] + "    /    " + clip.capitalize(), x, h*0.151, small)
		for a in 3:
			var sp: Sprite2D = sprites[j][a]
			sp.position = Vector2(x, [h*0.343+14*k,h*0.627+15,h*0.787+15][a]).round()
			sp.scale = Vector2.ONE * (k if a == 0 else 1)
			sp.flip_h = reverse
			if a < 2:
				Motion.pose(sp, role, variant, clip, col)
			else:
				var base := 8
				if clip in ["walk","run","retreat","flee"]: base = int(u*8)
				elif clip in ["heavy","cut","throw","thrust"]: base = 9 if col < info.contact else 10
				elif clip == "death": base = 9 if u < 0.52 else 11
				sp.set_meta("row", VauArt.ROLE_ROW[role]*4 + (0 if j == 0 else look))
				VauArt.set_frame(sp, base)
