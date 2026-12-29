class_name ConvoyPanel
extends PanelContainer
## R6A.1: a loaded column the company knows of, beside its marker: how it is known, what it carries, where it is probably
## going, and the places ahead where the company would be hidden before it came by (Waylay). Time holds while it is open. It
## only draws; its buttons emit `command` ("waylay", [party, at]; "follow", [party]; "quarry", [""] to close).

signal command(name: String, args: Array)

const WIDTH := 330.0
const WINDS := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]

var read := {}         ## Waylay.read of the open party, for the map
var spots: Array = []  ## and its places
var _box: VBoxContainer
var _key := ""


func _ready() -> void:
	name = "Convoy"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.077, 0.072, 0.052, 0.97)
	sb.border_color = Color("806341")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(9)
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	add_child(_box)
	visible = false


func show_for(state: Dictionary, ctx: SimContext, strings: Strings, id: String, on_screen: Callable, limit: Rect2) -> void:
	visible = id != "" and state.intel.known.has(id)
	if not visible:
		read = {}
		spots = []
		_key = ""
		return
	var key := str([id, state.hours, state.revision, strings.locale])
	if key != _key:
		_key = key
		read = Waylay.read(state, ctx, id)
		spots = Waylay.spots(state, ctx, id)
		_build(ctx, strings, id)
		reset_size()
	# at the side of the screen that hides less of what it talks about; `on_screen`: km -> px
	var under := [0, 0]
	var at := [Vector2(limit.end.x - size.x, limit.position.y + 60.0), Vector2(limit.position.x, limit.position.y + 60.0)]
	for p in [Vector2(read.known.pos[0], read.known.pos[1])] + spots.map(func(s): return s.at):
		for i in 2:
			under[i] += int(Rect2(at[i], size).grow(24.0).has_point(on_screen.call(p)))
	position = (at[0] if under[0] <= under[1] else at[1]).round()


func _build(ctx: SimContext, strings: Strings, id: String) -> void:
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	var k: Dictionary = read.known
	var top := Pane.row(_box, 4)
	var title := Pane.text(top, "%s · %s" % [strings.name_of(ctx, id), strings.t("ui.way.men", {"n": k.men})], Pane.GOLD, 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(Pane.cross(func(): command.emit("quarry", [""]), strings.t("ui.close")))
	var how := str(k.how).split(":")
	_line(strings.t("ui.way.now") if read.seen else strings.t("ui.way.seen" if how[0] == "seen" else "ui.way.heard", {"ago": hours(strings, read.age)}), Pane.INK if read.seen else Pane.DIM)
	if k.get("loaded", false):
		_line(strings.t("ui.way.load", {"what": strings.t("manifest." + str(k.get("manifest", "")))}))
	if read.to != "":
		_line(strings.t("ui.way.told" if read.sure else "ui.way.to", {"to": strings.name_of(ctx, read.to)}))
	if read.wait != "":
		_line(strings.t("ui.way.wait." + read.wait), Pane.DIM)
		if read.wait == "unloaded":
			return
	elif read.to == "":
		_line(strings.t("ui.way.road", {"way": strings.t("wind." + wind(read.road))}))
	if spots.is_empty() and read.wait == "":
		_line(strings.t("ui.way.none"), Pane.DIM)
	elif not spots.is_empty():
		_line(strings.t("ui.way.choose"), Pane.GOLD)
	for i in spots.size():
		var s: Dictionary = spots[i]
		var b := Pane.button(_box, "%d · %s · %s" % [i + 1, strings.t("terrain." + str(s.kind)).capitalize(), strings.t("ui.way.spot", {"there": hours(strings, s.there), "eta": hours(strings, s.eta)}) if s.there > 0.0 else
			strings.t("ui.way.here", {"eta": hours(strings, s.eta)})], func(): command.emit("waylay", [id, s.at]), true, strings.t("ui.way.spot.tip"))
		b.name = "Spot_%d" % (i + 1)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if read.age < 1.0:
		Pane.button(_box, strings.t("ui.way.follow"), func(): command.emit("follow", [id]), true, strings.t("ui.way.follow.tip")).name = "Follow"


func _line(what: String, col := Pane.INK) -> void:
	Pane.text(_box, what, col, 14, WIDTH)


## "40 min", "1½ h", "3 h": no more exact than anybody could be.
static func hours(strings: Strings, h: float) -> String:
	if h < 0.9:
		return strings.t("ui.way.min", {"n": maxi(10, roundi(h * 6.0) * 10)})
	var half := roundi(h * 2.0)
	return strings.t("ui.way.h", {"n": str(half / 2) + ("½" if half % 2 == 1 and half < 12 else "")})


## The wind a road runs to.
static func wind(road: Array) -> String:
	var way := Vector2(road[-1][0], road[-1][1]) - Vector2(road[0][0], road[0][1])
	return WINDS[posmod(roundi(way.angle() / (PI / 4.0)), 8)]
