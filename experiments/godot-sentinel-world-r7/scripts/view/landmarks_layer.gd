class_name LandmarksLayer
extends Node2D
## Dedicated static landmark layer for known settlements, Roman military camps, and discovered POIs.
## Shaded by the same world_atmosphere.gdshader as the terrain chunks, and redrawn ONLY when
## discovery state changes (zero per-frame static landmark work).
## Unknown and merely rumoured sites are never painted here so fog-of-war never leaks hidden locations.

var world: WorldDefinition
var cell_px := 56.0
var site_intel: Dictionary = {}
var reveal_all := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _stamp(key: String, p: Vector2, width: float, tint := Color.WHITE, flip := false) -> void:
	var t := WorldAssets.tex(key)
	if t == null:
		return
	var h := float(t.get_height()) * width / maxf(1.0, float(t.get_width()))
	var sz := Vector2(roundf(width), roundf(h))
	var rect := Rect2((p - sz * 0.5).round(), sz)
	if flip:
		rect.size.x *= -1.0
	draw_texture_rect(t, rect, false, tint)


func _prop(key: String, p: Vector2, width: float, tint := Color.WHITE, flip := false) -> void:
	var t := WorldAssets.tex(key)
	if t == null:
		return
	var h := float(t.get_height()) * width / maxf(1.0, float(t.get_width()))
	_stamp("shadow", p + Vector2(0.08 * width, 0.30 * h), width * 1.24, Color(1, 1, 1, 0.72))
	_stamp(key, p, width, tint, flip)


func _sheep(p: Vector2, scale_f: float = 0.52, flip := false) -> void:
	var sheet := WorldAssets.tex("civil32")
	if sheet == null:
		return
	var row: int = int(WorldAssets.CIVIL_ROW["ovelha"]) * 4
	var src := Rect2(Vector2(WorldAssets.FRAME_IDLE * WorldAssets.CELL_W, row * WorldAssets.CELL_H), Vector2(WorldAssets.CELL_W, WorldAssets.CELL_H))
	var dst := Rect2((-Vector2(36, 53) * scale_f).round(), (Vector2(72, 56) * scale_f).round())
	draw_set_transform(p.round(), 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect_region(sheet, dst, src, Color.WHITE)
	draw_set_transform(Vector2.ZERO)


func is_site_visible(sid: String) -> bool:
	return reveal_all or str(site_intel.get(sid, "unknown")) == "known"


func _draw() -> void:
	if world == null:
		return
	# Sort all known sites by Y so southern landmarks overlap northern ones naturally
	var draw_list: Array[Dictionary] = []
	for s in world.all_sites:
		var sid := str(s.id)
		if not is_site_visible(sid):
			continue
		var pos := world.km_to_px(world.site_pos_km(sid), cell_px)
		draw_list.append({"site": s, "pos": pos})

	draw_list.sort_custom(func(a: Dictionary, b: Dictionary): return (a.pos as Vector2).y < (b.pos as Vector2).y)
	for entry in draw_list:
		var s: Dictionary = entry.site
		var p: Vector2 = entry.pos
		var cat := str(s.get("site_category", ""))
		if cat == "settlement":
			_draw_settlement(s, p)
		elif cat == "roman":
			_draw_roman_site(s, p)
		else:
			_draw_poi(s, p)


func _draw_settlement(s: Dictionary, p: Vector2) -> void:
	var sid := str(s.id)
	var kind := str(s.kind)
	var arch := str(s.get("economy_archetype", ""))
	var lift := Vector2(0, -14.0)

	if kind == "castro":
		# Historically plausible dry-stone Lusitanian fortified hilltop castros
		var main_key := "hillfort" if sid == "erisana" else "castro"
		var w_main := 92.0 if sid == "lancia" else (88.0 if sid == "igaedis" else 82.0)
		_prop("granite", p + Vector2(-34, 14), 24.0, Color("d8d3c5"))
		_prop("granite", p + Vector2(36, 12), 20.0, Color("d8d3c5"), true)
		_prop(main_key, p + lift, w_main)
		if arch == "trading":
			# Larger fortified trading seat (Igaedis): extra market stalls & granary
			_prop("market", p + Vector2(44, 10), 46.0)
			_prop("granary", p + Vector2(-42, 6), 34.0)
		else:
			# Pastoral hillforts (Penedo, Lancia): sheep flock on lower slope
			_sheep(p + Vector2(-36, 26), 0.50, false)
			_sheep(p + Vector2(-24, 30), 0.46, true)
			_sheep(p + Vector2(32, 24), 0.48, true)
		return

	# Rural & trading villages
	if arch == "trading":
		# Vau & Barca: recognisable river-crossing trading settlements
		_prop("farm", p + lift, 74.0)
		_prop("market", p + Vector2(38, 6), 44.0)
		_prop("granary", p + Vector2(-36, 10), 34.0)
		_stamp("basket", p + Vector2(18, 16), 14.0)
	elif arch == "farming":
		# Ribeira & Lameiro: granary & rural dwellings framed by fields
		_prop("farm", p + lift, 76.0)
		_prop("granary", p + Vector2(36, 4), 38.0)
		_prop("hut", p + Vector2(-36, 6), 34.0, Color.WHITE, true)
		_sheep(p + Vector2(-20, 26), 0.46, false)
	elif arch == "roman_frontier":
		# Fonte: smithing village with extra huts & wood fuel
		_prop("farm", p + lift, 72.0)
		_prop("hut", p + Vector2(34, 4), 36.0)
		_stamp("logs", p + Vector2(-32, 16), 24.0)
	elif arch == "woodland":
		# Souto & Azinhal: nestled timber/chestnut settlements
		_prop("farm", p + lift, 68.0, Color.WHITE, sid == "souto")
		_prop("hut", p + Vector2(30, 4), 34.0)
		_stamp("logs", p + Vector2(-30, 14), 26.0)
	else:
		# Mountain pastoral village (Covao): compact stone huts & highland sheep
		_prop("farm", p + lift, 64.0)
		_prop("hut", p + Vector2(-28, 6), 30.0)
		_sheep(p + Vector2(26, 20), 0.48, false)
		_sheep(p + Vector2(36, 24), 0.44, true)


func _draw_roman_site(s: Dictionary, p: Vector2) -> void:
	var sid := str(s.id)
	var lift := Vector2(0, -14.0)
	if str(s.kind) == "depot":
		_prop("camp", p + lift, 68.0)
		_prop("market", p + Vector2(34, 10), 40.0)
		_stamp("basket", p + Vector2(-26, 14), 14.0)
		return
	# Republican-period Roman military camps (ditches, earthworks, timber palisades & tents)
	var key := "marching_camp"
	if sid == "castra_ripae":
		key = "fort"
	elif sid == "castra_hiberna":
		key = "garrison"
	_prop(key, p + lift, 86.0)


func _draw_poi(s: Dictionary, p: Vector2) -> void:
	var sid := str(s.id)
	var cat := str(s.get("category", ""))
	var lift := Vector2(0, -10.0)
	match sid:
		"oxthraca":
			_prop("oxthraca", p + lift, 76.0, Color("d4d1c7"))
			return
		"abandoned_vale_ermo":
			_prop("abandoned", p + lift, 66.0, Color("ccc7ba"))
			return
		"refuge_mata_escura":
			_prop("shelter", p + lift, 66.0)
			return
		"refuge_penha_alta":
			_prop("high_refuge", p + lift, 68.0)
			return
		"bandit_cova_loba":
			_prop("grotto", p + lift, 60.0)
			return
		"bandit_covil_sul":
			_prop("cave", p + lift, 58.0)
			return
		"watch_torre_granito":
			_prop("dolmen", p + lift, 54.0, Color("e6e1d2"))
			_prop("granite", p + Vector2(22, 10), 22.0, Color("d5d2c8"))
			return
		"trade_feira_barca":
			_prop("market", p + lift, 54.0)
			_stamp("basket", p + Vector2(-22, 10), 14.0)
			return
		"resource_pinhal_serra":
			_prop("pine", p + Vector2(-18, -14), 38.0)
			_prop("pine", p + Vector2(18, -12), 34.0, Color.WHITE, true)
			_stamp("logs", p + Vector2(0, 10), 34.0)
			return
		"resource_seara_abandonada":
			_prop("abandoned", p + lift, 48.0, Color("d4ceb9"))
			return
		_:
			if cat == "hunting_area":
				_prop("sacred_grove", p + lift, 54.0)
				_stamp("heather", p + Vector2(18, 12), 18.0)
			elif cat == "remote_path":
				_prop("granite", p + Vector2(-10, 0), 20.0, Color("ddd6c0"))
				_prop("granite", p + Vector2(10, 4), 16.0, Color("ddd6c0"), true)
			else:
				_prop("sanctuary", p + lift, 52.0)
