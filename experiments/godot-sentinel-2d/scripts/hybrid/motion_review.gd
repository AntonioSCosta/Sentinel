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
	for role in Motion.TABLE.roles:
		var set_ := [Sprite2D.new(), Sprite2D.new(), VauArt.make_person(role, 0, 32)]
		for sp in set_:
			add_child(sp)
		sprites.append(set_)

func _unhandled_input(e: InputEvent):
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

func _process(dt):
	if not paused:
		play_time += dt * speed
	queue_redraw()

func label(s: String, x: float, y: float, size := 16, color := IVORY):
	draw_string(font, Vector2(x - 400, y).round(), s, HORIZONTAL_ALIGNMENT_CENTER, 800, size, color)

func _draw():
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
	label("←  →   Action       Space   Pause       ,  .   Step       S   Speed       F   Flip       V   Look", w/2, h*0.973, small, GOLD)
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
