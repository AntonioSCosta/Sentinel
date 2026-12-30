class_name WorldValidator
extends RefCounted
## Validates geographical data integrity, reachability, crossing banks, historical tags,
## settlement placement, and POI gameplay-purpose contracts for any WorldDefinition.

const VALID_HISTORY := ["attested", "disputed", "legendary", "fictional"]


static func validate(world: WorldDefinition, nav: WorldNavigator = null) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if nav == null:
		nav = WorldNavigator.new(world)

	if world.world_id == "":
		errors.append("missing world_id")
	if world.width <= 0 or world.height <= 0 or world.km_per_cell <= 0.0:
		errors.append("invalid dimensions")
	if world.cells.size() != world.width * world.height:
		errors.append("cells array size mismatch")
	if world.elevation.size() != world.width * world.height:
		errors.append("elevation array size mismatch")

	# 1. Unique IDs, bounds, passability, and historical provenance
	var seen_ids := {}
	for s in world.all_sites:
		var id := str(s.get("id", ""))
		if id == "":
			errors.append("site missing id")
			continue
		if seen_ids.has(id):
			errors.append("duplicate site id: " + id)
		seen_ids[id] = true
		var c := Vector2i(int(s.cell[0]), int(s.cell[1]))
		if not world.in_bounds(c):
			errors.append("site out of bounds: " + id)
		elif not world.passable(c):
			errors.append("site on impassable cell: " + id + " (" + world.kind_at(c) + ")")
		var hist: Dictionary = s.get("historical", {})
		var hcat := str(hist.get("category", ""))
		if not (hcat in VALID_HISTORY):
			errors.append("site missing valid historical.category: " + id)

	# 2. Settlement placement spacing & market completeness
	for i in world.settlements.size():
		var a: Dictionary = world.settlements[i]
		if not a.has("market") or not a.has("population") or not a.has("identity"):
			errors.append("settlement missing economic/population fields: " + str(a.id))
		for j in range(i + 1, world.settlements.size()):
			var b: Dictionary = world.settlements[j]
			var d := world.site_pos_km(a.id).distance_to(world.site_pos_km(b.id))
			if d < 2.0:
				warnings.append("settlements very close (<2 km): %s and %s (%.1f km)" % [a.id, b.id, d])

	# 3. Exploration POI gameplay-purpose rule (Section 9: no decorative question marks)
	for p in world.pois:
		if str(p.get("gameplay_purpose", "")).strip_edges() == "":
			errors.append("POI lacks gameplay_purpose: " + str(p.id))
		if not (p.get("effects", {}) is Dictionary) or (p.get("effects", {}) as Dictionary).is_empty():
			errors.append("POI lacks structured gameplay effects: " + str(p.id))

	# 4. River crossings must connect passable banks
	for cr in world.crossings:
		var c := Vector2i(int(cr.cell[0]), int(cr.cell[1]))
		if not world.in_bounds(c):
			errors.append("crossing out of bounds: " + str(cr.id))
			continue
		var open_for_check := {str(cr.id): true} if bool(cr.get("hidden", false)) else {}
		if not world.passable(c, open_for_check):
			errors.append("crossing cell not passable: " + str(cr.id))
		var passable_neighbors := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if world.in_bounds(c + d) and world.passable(c + d, open_for_check):
				passable_neighbors += 1
		if passable_neighbors < 2:
			errors.append("crossing lacks two passable bank neighbours: " + str(cr.id))

	# 5. Full graph reachability from company start
	var start := world.company_start_km
	for s in world.all_sites:
		var pos := world.site_pos_km(s.id)
		if pos.distance_to(start) < 0.1:
			continue
		var path := nav.find_path(start, pos, "lus", {})
		if path.is_empty():
			errors.append("site unreachable for Lusitanians: " + str(s.id))

	# 6. Roman logistics connectivity (depots -> forts & patrol routes)
	for cv in world.convoys:
		var from_id := str(cv.get("from", "depot_west"))
		var to_id := str(cv.get("to", ""))
		if not world.all_sites_by_id.has(from_id) or not world.all_sites_by_id.has(to_id):
			errors.append("convoy references unknown site: " + str(cv.id))
			continue
		var rp := nav.find_path(world.site_pos_km(from_id), world.site_pos_km(to_id), "rom")
		if rp.is_empty():
			errors.append("convoy route unreachable for Rome: %s (%s -> %s)" % [cv.id, from_id, to_id])

	# 7. Merchant circuit validity
	for mc in world.merchant_circuits:
		for stop_id in mc.get("stops", []):
			if not world.settlements_by_id.has(stop_id):
				errors.append("merchant circuit references unknown settlement: %s -> %s" % [mc.id, stop_id])

	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"counts": {
			"cells": world.width * world.height,
			"settlements": world.settlements.size(),
			"roman_sites": world.roman_sites.size(),
			"pois": world.pois.size(),
			"crossings": world.crossings.size(),
			"roads": world.roads.size(),
			"rivers": world.rivers.size(),
		}
	}
