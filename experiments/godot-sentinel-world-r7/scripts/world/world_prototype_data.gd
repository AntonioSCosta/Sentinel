class_name WorldPrototypeData
extends RefCounted
## R7-A navigable vertical slice: hybrid 48x32 km regional map ("Terras do Hermínio").
## Combines stable authored major geography (mountains, rivers, crossings, roads, settlements,
## Roman camps, POIs) with deterministic procedural minor terrain variation.
## Separated from visual rendering so R7-B can evolve it into a data-driven blueprint foundation.

const WIDTH := 48
const HEIGHT := 32
const KM_PER_CELL := 1.0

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

var world_id := "beira_herminia_r7a"
var seed_value := 147
var width := WIDTH
var height := HEIGHT
var km_per_cell := KM_PER_CELL

var cells: PackedStringArray = PackedStringArray()   ## length = width * height
var elevation: PackedFloat32Array = PackedFloat32Array()
var sites: Array[Dictionary] = []
var sites_by_id: Dictionary = {}
var crossings: Array[Dictionary] = []
var hidden_paths: Dictionary = {}                     ## Vector2i -> {id, kind}
var roads: Array[Dictionary] = []
var rivers: Array[Dictionary] = []
var company_start := Vector2(6.5, 13.5)


static func build(p_seed: int = 147) -> WorldPrototypeData:
	var w := WorldPrototypeData.new()
	w.seed_value = p_seed
	w._generate()
	return w


func idx(x: int, y: int) -> int:
	return y * width + x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func kind_at(c: Vector2i) -> String:
	if not in_bounds(c):
		return "river"
	return cells[idx(c.x, c.y)]


func kind_for(c: Vector2i, open_paths: Dictionary) -> String:
	if hidden_paths.has(c) and open_paths.has(hidden_paths[c].id):
		return hidden_paths[c].kind
	return kind_at(c)


func elevation_at(c: Vector2i) -> float:
	if not in_bounds(c):
		return 0.0
	return elevation[idx(c.x, c.y)]


func passable(c: Vector2i, open_paths: Dictionary = {}) -> bool:
	return float(TERRAIN_RULES[kind_for(c, open_paths)].speed) > 0.0


func site_pos(id: String) -> Vector2:
	var s: Dictionary = sites_by_id[id]
	return Vector2(float(s.cell[0]) + 0.5, float(s.cell[1]) + 0.5)


func _set_cell(x: int, y: int, kind: String) -> void:
	if x >= 0 and y >= 0 and x < width and y < height:
		cells[idx(x, y)] = kind


func _generate() -> void:
	cells.resize(width * height)
	elevation.resize(width * height)
	cells.fill("plain")

	# 1. Macro elevation & biome synthesis (Hermínio mountains north/central-north, river valleys, open southern plains)
	for y in height:
		for x in width:
			var nx := float(x) / float(width)
			var ny := float(y) / float(height)
			var ridge_main := exp(-pow((nx - 0.42) / 0.24, 2.0) - pow((ny - 0.16) / 0.22, 2.0))
			var ridge_nw := exp(-pow((nx - 0.14) / 0.15, 2.0) - pow((ny - 0.14) / 0.16, 2.0))
			var ridge_ne := exp(-pow((nx - 0.78) / 0.18, 2.0) - pow((ny - 0.22) / 0.18, 2.0))
			var foothill_sw := exp(-pow((nx - 0.18) / 0.18, 2.0) - pow((ny - 0.78) / 0.16, 2.0))
			var noise := (WorldRng.hash2d(seed_value, x, y, 1) - 0.5) * 0.14 \
				+ (WorldRng.hash2d(seed_value, x / 2, y / 2, 2) - 0.5) * 0.18
			var h := clampf(0.18 + ridge_main * 0.78 + ridge_nw * 0.55 + ridge_ne * 0.52 + foothill_sw * 0.30 + noise, 0.05, 1.0)
			elevation[idx(x, y)] = h
			if h >= 0.74:
				_set_cell(x, y, "mountain")
			elif h >= 0.50:
				_set_cell(x, y, "hills")
			else:
				# Deterministic woodland clusters on sheltered mid-slopes & river margins
				var wood_n := WorldRng.hash2d(seed_value, x / 2, y / 2, 3) * 0.65 + WorldRng.hash2d(seed_value, x, y, 4) * 0.35
				var south_open := smoothstep(0.68, 0.95, ny)
				if wood_n > 0.56 + south_open * 0.22 and h > 0.20:
					_set_cell(x, y, "forest")
				else:
					_set_cell(x, y, "plain")

	# 2. Authored rivers (Main river Zêzere NNE->SSW + Eastern tributary Ponsul)
	var main_river := _raster_polyline([
		Vector2i(16, 0), Vector2i(16, 6), Vector2i(15, 10), Vector2i(14, 13),
		Vector2i(14, 17), Vector2i(15, 20), Vector2i(16, 24), Vector2i(18, 28), Vector2i(19, 31)
	])
	var east_river := _raster_polyline([
		Vector2i(39, 0), Vector2i(37, 5), Vector2i(35, 10), Vector2i(33, 15),
		Vector2i(32, 20), Vector2i(30, 25), Vector2i(26, 28), Vector2i(19, 31)
	])
	rivers = [
		{"id": "rio_zezere", "name": "Rio Zêzere", "cells": main_river},
		{"id": "ribeira_ponsul", "name": "Ribeira do Ponsul", "cells": east_river},
	]
	for r in rivers:
		for c: Vector2i in r.cells:
			_set_cell(c.x, c.y, "river")
			elevation[idx(c.x, c.y)] = minf(elevation[idx(c.x, c.y)], 0.14)

	# Reinforce the high Hermínio crest between Covão and Lancia so Passagem das Cabras is a genuine shortcut
	for my in range(2, 10):
		for mx in range(22, 26):
			_set_cell(mx, my, "mountain")
			elevation[idx(mx, my)] = maxf(elevation[idx(mx, my)], 0.82)

	# 3. Authored strategic crossings (4 open + 2 hidden)
	crossings = [
		{"id": "ford_vau", "kind": "ford", "cell": [14, 13], "river": "rio_zezere", "roman_usable": true, "hidden": false},
		{"id": "bridge_alta", "kind": "bridge", "cell": [15, 20], "river": "rio_zezere", "roman_usable": true, "hidden": false},
		{"id": "ford_barca", "kind": "ford", "cell": [33, 15], "river": "ribeira_ponsul", "roman_usable": true, "hidden": false},
		{"id": "bridge_ripae", "kind": "bridge", "cell": [30, 25], "river": "ribeira_ponsul", "roman_usable": true, "hidden": false},
		{"id": "shallows_north", "kind": "shallows", "cell": [16, 6], "river": "rio_zezere", "roman_usable": false, "hidden": true},
	]
	for cr in crossings:
		var c := Vector2i(cr.cell[0], cr.cell[1])
		if not cr.hidden:
			_set_cell(c.x, c.y, cr.kind)
		else:
			hidden_paths[c] = {"id": cr.id, "kind": cr.kind}
		# Ensure passable banks east and west of every crossing
		for dx in [-1, 1]:
			var bank := Vector2i(c.x + dx, c.y)
			if in_bounds(bank) and kind_at(bank) == "river":
				_set_cell(bank.x, bank.y, "plain")

	# Hidden mountain pass through the Hermínio crest (connects shallows_north -> Covão -> Lancia)
	for pc in _raster_polyline([Vector2i(15, 6), Vector2i(17, 6), Vector2i(20, 6), Vector2i(28, 7)]):
		if pc == Vector2i(16, 6):
			continue
		hidden_paths[pc] = {"id": "pass_herminio", "kind": "pass"}

	# 4. Authored roads & regional tracks
	var roman_highway := _raster_polyline([
		Vector2i(0, 20), Vector2i(6, 20), Vector2i(12, 20), Vector2i(15, 20),
		Vector2i(21, 21), Vector2i(26, 23), Vector2i(30, 25), Vector2i(36, 25), Vector2i(43, 24), Vector2i(47, 24)
	])
	var roman_south_branch := _raster_polyline([
		Vector2i(26, 23), Vector2i(26, 28), Vector2i(26, 31)
	])
	var valley_track := _raster_polyline([
		Vector2i(5, 8), Vector2i(6, 13), Vector2i(11, 13), Vector2i(14, 13),
		Vector2i(18, 13), Vector2i(22, 14), Vector2i(27, 13), Vector2i(33, 15), Vector2i(39, 15), Vector2i(42, 14)
	])
	var serra_west_track := _raster_polyline([
		Vector2i(5, 8), Vector2i(10, 5), Vector2i(14, 6)
	])
	var serra_east_track := _raster_polyline([
		Vector2i(18, 13), Vector2i(20, 6), Vector2i(18, 13), Vector2i(27, 13), Vector2i(29, 7), Vector2i(33, 15)
	])
	var east_spur := _raster_polyline([
		Vector2i(39, 15), Vector2i(40, 20), Vector2i(43, 24)
	])
	var south_west_track := _raster_polyline([
		Vector2i(6, 13), Vector2i(6, 20), Vector2i(11, 25), Vector2i(15, 20)
	])

	roads = [
		{"id": "via_romana", "kind": "road", "cells": roman_highway},
		{"id": "via_provincia", "kind": "road", "cells": roman_south_branch},
		{"id": "trilho_vale", "kind": "track", "cells": valley_track},
		{"id": "trilho_serra_oeste", "kind": "track", "cells": serra_west_track},
		{"id": "trilho_serra_leste", "kind": "track", "cells": serra_east_track},
		{"id": "trilho_raia", "kind": "track", "cells": east_spur},
		{"id": "trilho_vau", "kind": "track", "cells": south_west_track},
	]
	for rd in roads:
		for c: Vector2i in rd.cells:
			var cur := kind_at(c)
			if cur in ["river", "bridge", "ford"]:
				continue
			if cur == "road" and rd.kind == "track":
				continue
			_set_cell(c.x, c.y, rd.kind)

	# 5. Authored settlements, Roman camps & exploration POIs
	sites = [
		# 12 Communities (preserving Vau, Ribeira, Penedo + 9 regional communities)
		{"id": "vau", "name": "Aldeia do Vau", "kind": "village", "archetype": "trading", "cell": [6, 13], "historical": "fictional", "default_intel": "known"},
		{"id": "ribeira", "name": "Aldeia da Ribeira", "kind": "village", "archetype": "farming", "cell": [18, 13], "historical": "fictional", "default_intel": "known"},
		{"id": "penedo", "name": "Castro do Penedo", "kind": "castro", "archetype": "fortified", "cell": [5, 8], "historical": "fictional", "default_intel": "known"},
		{"id": "souto", "name": "Aldeia do Souto", "kind": "village", "archetype": "woodland", "cell": [10, 5], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "covao", "name": "Aldeia do Covão", "kind": "village", "archetype": "mountain", "cell": [20, 6], "historical": "fictional", "default_intel": "unknown"},
		{"id": "lancia", "name": "Lancia Oppidana", "kind": "castro", "archetype": "fortified", "cell": [29, 7], "historical": "disputed", "default_intel": "unknown"},
		{"id": "fonte", "name": "Aldeia da Fonte", "kind": "village", "archetype": "roman_frontier", "cell": [22, 18], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "lameiro", "name": "Aldeia do Lameiro", "kind": "village", "archetype": "farming", "cell": [27, 13], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "barca", "name": "Aldeia da Barca", "kind": "village", "archetype": "trading", "cell": [35, 15], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "igaedis", "name": "Igaedis", "kind": "castro", "archetype": "trading", "cell": [42, 14], "historical": "attested", "default_intel": "rumoured"},
		{"id": "azinhal", "name": "Aldeia do Azinhal", "kind": "village", "archetype": "woodland", "cell": [11, 25], "historical": "fictional", "default_intel": "unknown"},
		{"id": "erisana", "name": "Erisana", "kind": "castro", "archetype": "roman_frontier", "cell": [42, 24], "historical": "disputed", "default_intel": "unknown"},

		# Roman military & logistical sites
		{"id": "depot_west", "name": "Via Romana (Oeste)", "kind": "depot", "archetype": "roman_depot", "cell": [1, 20], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "fort_alta", "name": "Castra Alta", "kind": "fort", "archetype": "roman_camp", "cell": [19, 21], "historical": "fictional", "default_intel": "rumoured"},
		{"id": "castra_ripae", "name": "Castra Ripae", "kind": "fort", "archetype": "roman_camp", "cell": [32, 25], "historical": "fictional", "default_intel": "unknown"},
		{"id": "castra_hiberna", "name": "Castra Hiberna", "kind": "fort", "archetype": "roman_camp", "cell": [26, 29], "historical": "fictional", "default_intel": "unknown"},

		# Initial R7-A Exploration POIs
		{"id": "oxthraca", "name": "Ruínas de Oxthraca", "kind": "poi", "archetype": "abandoned", "cell": [3, 15], "historical": "disputed", "default_intel": "rumoured"},
		{"id": "mata_escura", "name": "Mata Escura", "kind": "poi", "archetype": "refuge", "cell": [8, 10], "historical": "fictional", "default_intel": "known"},
		{"id": "bosque_javali", "name": "Bosque do Javali", "kind": "poi", "archetype": "hunting", "cell": [12, 16], "historical": "fictional", "default_intel": "unknown"},
		{"id": "cova_loba", "name": "Cova da Loba", "kind": "poi", "archetype": "bandit", "cell": [25, 4], "historical": "fictional", "default_intel": "unknown"},
		{"id": "torre_granito", "name": "Mirante de Granito", "kind": "poi", "archetype": "watchpoint", "cell": [16, 17], "historical": "fictional", "default_intel": "unknown"},
		{"id": "pinhal_serra", "name": "Pinhal da Serra", "kind": "poi", "archetype": "resource", "cell": [36, 9], "historical": "fictional", "default_intel": "unknown"},
	]
	sites_by_id.clear()
	for s in sites:
		var c := Vector2i(s.cell[0], s.cell[1])
		# Guarantee site cell is passable and never on water
		if kind_at(c) == "river":
			_set_cell(c.x, c.y, "plain")
		if s.archetype == "refuge":
			_set_cell(c.x, c.y, "refuge")
		sites_by_id[s.id] = s
	company_start = site_pos("vau")


func _raster_polyline(points: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for i in range(points.size() - 1):
		var a: Vector2i = points[i]
		var b: Vector2i = points[i + 1]
		var cur := a
		while cur != b:
			if not seen.has(cur):
				seen[cur] = true
				out.append(cur)
			var dx := b.x - cur.x
			var dy := b.y - cur.y
			if absi(dx) >= absi(dy):
				cur.x += signi(dx)
			else:
				cur.y += signi(dy)
		if not seen.has(b):
			seen[b] = true
			out.append(b)
	return out
