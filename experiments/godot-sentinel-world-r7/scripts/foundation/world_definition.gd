class_name WorldDefinition
extends RefCounted
## Pure geographical data representation for SENTINEL's expanded campaign world.
## Completely decoupled from rendering, scenes, and fixed valley dimensions.
##
## Coordinate System & Unit Conversions:
## - World units: kilometres (Vector2 km), origin (0, 0) at north-west corner, +x east, +y south.
## - Grid cells: integer Vector2i(cx, cy), each representing `km_per_cell` x `km_per_cell` km.
## - Cell center in km: Vector2((cx + 0.5) * km_per_cell, (cy + 0.5) * km_per_cell).
## - Pixel conversion (rendering layer only): px = km * (cell_px / km_per_cell).

const SCHEMA_VERSION := "sentinel.world.region/1"

const TERRAIN_RULES := {
	"plain":    {"speed": 1.00, "cover": 0.00, "sight": 0.0, "roman_cost": 1.0, "fatigue": 1.0, "symbol": "."},
	"road":     {"speed": 1.25, "cover": 0.00, "sight": 0.0, "roman_cost": 0.6, "fatigue": 0.8, "symbol": "="},
	"track":    {"speed": 1.10, "cover": 0.00, "sight": 0.0, "roman_cost": 1.0, "fatigue": 0.9, "symbol": ":"},
	"forest":   {"speed": 0.65, "cover": 0.50, "sight": -1.0, "roman_cost": 1.8, "fatigue": 1.6, "symbol": "f"},
	"hills":    {"speed": 0.60, "cover": 0.20, "sight": 2.0, "roman_cost": 1.8, "fatigue": 1.8, "symbol": "h"},
	"mountain": {"speed": 0.35, "cover": 0.30, "sight": 3.0, "roman_cost": 4.0, "fatigue": 3.0, "symbol": "M"},
	"river":    {"speed": 0.00, "cover": 0.00, "sight": 0.0, "roman_cost": 0.0, "fatigue": 0.0, "symbol": "~"},
	"ford":     {"speed": 0.50, "cover": 0.00, "sight": 0.0, "roman_cost": 1.5, "fatigue": 2.0, "symbol": "o"},
	"bridge":   {"speed": 1.20, "cover": 0.00, "sight": 0.0, "roman_cost": 0.6, "fatigue": 0.8, "symbol": "b"},
	"refuge":   {"speed": 0.60, "cover": 0.75, "sight": 1.0, "roman_cost": 4.0, "fatigue": 1.5, "symbol": "r"},
	"pass":     {"speed": 0.90, "cover": 0.30, "sight": 2.0, "roman_cost": 0.0, "fatigue": 2.2, "symbol": "p"},
	"shallows": {"speed": 0.45, "cover": 0.00, "sight": 0.0, "roman_cost": 0.0, "fatigue": 2.2, "symbol": "s"},
}

const SYMBOL_TO_KIND := {
	".": "plain", "=": "road", ":": "track", "f": "forest", "h": "hills", "M": "mountain",
	"~": "river", "o": "ford", "b": "bridge", "r": "refuge", "p": "pass", "s": "shallows",
}

var world_id := ""
var world_version := 1
var display_name := {"en": "", "pt-PT": ""}
var historical_scope := ""
var seed_value := 147
var width := 0
var height := 0
var km_per_cell := 1.0
var company_start_km := Vector2.ZERO
var merchant_gate_km := Vector2.ZERO

var cells: PackedStringArray = PackedStringArray()      ## length = width * height
var elevation: PackedFloat32Array = PackedFloat32Array() ## normalized 0..1 (~100m..1800m)

var subregions: Array[Dictionary] = []
var subregions_by_id: Dictionary = {}

var rivers: Array[Dictionary] = []
var crossings: Array[Dictionary] = []
var crossings_by_id: Dictionary = {}
var roads: Array[Dictionary] = []
var passages: Array[Dictionary] = []
var hidden_cells: Dictionary = {}                       ## Vector2i -> {id, kind, roman_usable}

var settlements: Array[Dictionary] = []
var settlements_by_id: Dictionary = {}
var roman_sites: Array[Dictionary] = []
var roman_sites_by_id: Dictionary = {}
var pois: Array[Dictionary] = []
var pois_by_id: Dictionary = {}
var all_sites: Array[Dictionary] = []
var all_sites_by_id: Dictionary = {}

var patrol_routes: Dictionary = {}
var patrols: Array[Dictionary] = []
var convoys: Array[Dictionary] = []
var merchant_circuits: Array[Dictionary] = []


# --- Coordinate & Unit Conversions ---------------------------------------------------------------

func idx(x: int, y: int) -> int:
	return y * width + x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func km_to_cell(pos_km: Vector2) -> Vector2i:
	return Vector2i(floori(pos_km.x / km_per_cell), floori(pos_km.y / km_per_cell))


func cell_center_km(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * km_per_cell, (float(c.y) + 0.5) * km_per_cell)


func bounds_km() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(float(width) * km_per_cell, float(height) * km_per_cell))


func km_to_px(pos_km: Vector2, cell_px: float) -> Vector2:
	return pos_km * (cell_px / km_per_cell)


func px_to_km(pos_px: Vector2, cell_px: float) -> Vector2:
	return pos_px * (km_per_cell / cell_px)


func elevation_meters(c: Vector2i) -> int:
	return roundi(140.0 + elevation_at(c) * 1680.0)


# --- Terrain & Site Queries ----------------------------------------------------------------------

func kind_at(c: Vector2i) -> String:
	if not in_bounds(c):
		return "river"
	return cells[idx(c.x, c.y)]


func kind_for(c: Vector2i, open_paths: Dictionary = {}) -> String:
	if hidden_cells.has(c) and open_paths.has(hidden_cells[c].id):
		return str(hidden_cells[c].kind)
	return kind_at(c)


func terrain_rule_at(pos_km: Vector2, open_paths: Dictionary = {}) -> Dictionary:
	return TERRAIN_RULES[kind_for(km_to_cell(pos_km), open_paths)]


func elevation_at(c: Vector2i) -> float:
	if not in_bounds(c):
		return 0.0
	return elevation[idx(c.x, c.y)]


func passable(c: Vector2i, open_paths: Dictionary = {}, roman: bool = false) -> bool:
	var k := kind_at(c) if roman else kind_for(c, open_paths)
	var rule: Dictionary = TERRAIN_RULES[k]
	if float(rule.speed) <= 0.0:
		return false
	if roman and float(rule.roman_cost) <= 0.0:
		return false
	return true


func site_pos_km(id: String) -> Vector2:
	var s: Dictionary = all_sites_by_id[id]
	return cell_center_km(Vector2i(int(s.cell[0]), int(s.cell[1])))


func localized_name(entry: Dictionary, lang: String = "en") -> String:
	var nm: Variant = entry.get("name", entry.get("id", ""))
	if nm is Dictionary:
		return str(nm.get(lang, nm.get("en", entry.get("id", ""))))
	return str(nm)


func near_road(pos_km: Vector2, radius_km: float) -> bool:
	var c := km_to_cell(pos_km)
	var r := ceili(radius_km / km_per_cell)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := c + Vector2i(dx, dy)
			var k := kind_at(n)
			if k in ["road", "track", "bridge"] and pos_km.distance_to(cell_center_km(n)) <= radius_km:
				return true
	return false


func near_river(pos_km: Vector2, radius_km: float) -> bool:
	var c := km_to_cell(pos_km)
	var r := ceili(radius_km / km_per_cell)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := c + Vector2i(dx, dy)
			var k := kind_at(n)
			if k in ["river", "ford", "bridge"] and pos_km.distance_to(cell_center_km(n)) <= radius_km:
				return true
	return false


func subregion_at(pos_km: Vector2) -> Dictionary:
	for sr in subregions:
		var b: Array = sr.bounds_km
		if pos_km.x >= float(b[0]) and pos_km.y >= float(b[1]) and pos_km.x <= float(b[2]) and pos_km.y <= float(b[3]):
			return sr
	return subregions[0] if not subregions.is_empty() else {}


func ascii_rows() -> PackedStringArray:
	var out := PackedStringArray()
	for y in height:
		var line := ""
		for x in width:
			line += str(TERRAIN_RULES[cells[idx(x, y)]].symbol)
		out.append(line)
	return out


func rebuild_indexes() -> void:
	subregions_by_id.clear()
	for sr in subregions:
		subregions_by_id[sr.id] = sr
	crossings_by_id.clear()
	for cr in crossings:
		crossings_by_id[cr.id] = cr
	settlements_by_id.clear()
	for s in settlements:
		settlements_by_id[s.id] = s
	roman_sites_by_id.clear()
	for rs in roman_sites:
		roman_sites_by_id[rs.id] = rs
	pois_by_id.clear()
	for p in pois:
		pois_by_id[p.id] = p
	all_sites.clear()
	all_sites_by_id.clear()
	for list in [settlements, roman_sites, pois]:
		for item in list:
			all_sites.append(item)
			all_sites_by_id[item.id] = item


# --- Serialization (Compiled World Data) ---------------------------------------------------------

func to_compiled_dict() -> Dictionary:
	var elev_quant := []
	for e in elevation:
		elev_quant.append(snappedf(e, 0.001))
	return {
		"schema_version": SCHEMA_VERSION,
		"world_id": world_id,
		"world_version": world_version,
		"display_name": display_name,
		"historical_scope": historical_scope,
		"seed": seed_value,
		"width": width,
		"height": height,
		"km_per_cell": km_per_cell,
		"company_start_km": [company_start_km.x, company_start_km.y],
		"merchant_gate_km": [merchant_gate_km.x, merchant_gate_km.y],
		"legend": SYMBOL_TO_KIND,
		"rows": Array(ascii_rows()),
		"elevation": elev_quant,
		"subregions": subregions,
		"rivers": rivers,
		"crossings": crossings,
		"roads": roads,
		"passages": passages,
		"settlements": settlements,
		"roman_sites": roman_sites,
		"pois": pois,
		"patrol_routes": patrol_routes,
		"patrols": patrols,
		"convoys": convoys,
		"merchant_circuits": merchant_circuits,
	}


static func from_compiled_dict(data: Dictionary) -> WorldDefinition:
	var w := WorldDefinition.new()
	w.world_id = str(data.get("world_id", "unknown"))
	w.world_version = int(data.get("world_version", 1))
	w.display_name = data.get("display_name", {"en": w.world_id, "pt-PT": w.world_id})
	w.historical_scope = str(data.get("historical_scope", ""))
	w.seed_value = int(data.get("seed", 147))
	w.width = int(data.width)
	w.height = int(data.height)
	w.km_per_cell = float(data.get("km_per_cell", 1.0))
	var cs: Array = data.company_start_km
	w.company_start_km = Vector2(float(cs[0]), float(cs[1]))
	var mg: Array = data.get("merchant_gate_km", cs)
	w.merchant_gate_km = Vector2(float(mg[0]), float(mg[1]))

	w.cells.resize(w.width * w.height)
	var rows: Array = data.rows
	var leg: Dictionary = data.get("legend", SYMBOL_TO_KIND)
	for y in w.height:
		var row := str(rows[y])
		for x in w.width:
			w.cells[w.idx(x, y)] = str(leg.get(row[x], "plain"))

	w.elevation.resize(w.width * w.height)
	var ev: Array = data.get("elevation", [])
	for i in w.width * w.height:
		w.elevation[i] = float(ev[i]) if i < ev.size() else 0.25

	for sr in data.get("subregions", []): w.subregions.append(sr)
	for rv in data.get("rivers", []): w.rivers.append(rv)
	for cr in data.get("crossings", []):
		w.crossings.append(cr)
		if bool(cr.get("hidden", false)):
			w.hidden_cells[Vector2i(int(cr.cell[0]), int(cr.cell[1]))] = {"id": cr.id, "kind": cr.kind, "roman_usable": bool(cr.get("roman_usable", false))}
	for rd in data.get("roads", []): w.roads.append(rd)
	for ps in data.get("passages", []):
		w.passages.append(ps)
		if bool(ps.get("hidden", false)):
			for cell_arr in ps.get("cells", []):
				w.hidden_cells[Vector2i(int(cell_arr[0]), int(cell_arr[1]))] = {"id": ps.id, "kind": ps.kind, "roman_usable": bool(ps.get("roman_usable", false))}
	for s in data.get("settlements", []): w.settlements.append(s)
	for rs in data.get("roman_sites", []): w.roman_sites.append(rs)
	for p in data.get("pois", []): w.pois.append(p)
	w.patrol_routes = data.get("patrol_routes", {})
	for pt in data.get("patrols", []): w.patrols.append(pt)
	for cv in data.get("convoys", []): w.convoys.append(cv)
	for mc in data.get("merchant_circuits", []): w.merchant_circuits.append(mc)
	w.rebuild_indexes()
	return w
