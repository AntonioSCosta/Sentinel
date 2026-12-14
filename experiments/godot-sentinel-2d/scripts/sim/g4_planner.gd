class_name G4Planner2D
extends RefCounted
## Reuses the G4 Ambush Preparation Planner contract (budget=5, maxItems=3, 5 guerrilla tools).
## Each chosen preparation spends budget points, places a visible prop on Eagles' Road,
## and applies concrete mechanical consequences during the battle simulation.

const BUDGET := 5
const MAX_ITEMS := 3

var map: EaglesRoadMap
var selected := {}          # anchor_id -> anchor dict
var triggered := {}         # anchor_id -> bool / timer info
var event_log: Array[String] = []

func _init(p_map: EaglesRoadMap) -> void:
	map = p_map

func reset() -> void:
	selected.clear()
	triggered.clear()
	event_log.clear()

func spent() -> int:
	var s := 0
	for id in selected:
		s += int(selected[id]["cost"])
	return s

func remaining() -> int:
	return BUDGET - spent()

func count() -> int:
	return selected.size()

func is_selected(anchor_id: String) -> bool:
	return selected.has(anchor_id)

func find_anchor(anchor_id: String) -> Dictionary:
	for a in map.prep_anchors:
		if str(a["id"]) == anchor_id:
			return a
	return {}

func toggle(anchor_id: String) -> Dictionary:
	if selected.has(anchor_id):
		selected.erase(anchor_id)
		return {"ok": true, "added": false, "reason": "Removed", "remaining": remaining()}
	var anc := find_anchor(anchor_id)
	if anc.is_empty():
		return {"ok": false, "added": false, "reason": "Unknown anchor", "remaining": remaining()}
	if selected.size() >= MAX_ITEMS:
		return {"ok": false, "added": false, "reason": "Max %d preparations reached" % MAX_ITEMS, "remaining": remaining()}
	var c := int(anc["cost"])
	if c > remaining():
		return {"ok": false, "added": false, "reason": "Need %d pts (%d left)" % [c, remaining()], "remaining": remaining()}
	selected[anchor_id] = anc.duplicate(true)
	return {"ok": true, "added": true, "reason": "Prepared %s (-%d pts)" % [anc["name"], c], "remaining": remaining()}

func apply_ids(ids: Array) -> void:
	reset()
	for id in ids:
		toggle(str(id))

func active_of_kind(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in selected:
		var a: Dictionary = selected[id]
		if str(a["kind"]) == kind:
			out.append(a)
	return out

## Concealment sight multiplier (forest screen halves Roman detection distance).
func sight_factor_at(pos: Vector2) -> float:
	var f := 1.0
	for a in active_of_kind("screen"):
		if pos.distance_to(a["pos"]) <= float(a["radius"]):
			f = minf(f, float(a["effect"]["sight_factor"]))
	return f

## Elevated slinger perch bonus (damage & range boost).
func sling_bonus_at(pos: Vector2) -> Dictionary:
	for a in active_of_kind("slingPosition"):
		if pos.distance_to(a["pos"]) <= float(a["radius"]):
			return {"active": true, "volley": float(a["effect"]["volley_factor"]), "range": float(a["effect"]["range_factor"])}
	return {"active": false, "volley": 1.0, "range": 1.0}

## Prepared withdrawal route speed boost near marked escape lane.
func withdrawal_speed_at(pos: Vector2) -> float:
	for a in active_of_kind("withdrawalMark"):
		var a0: Vector2 = a["pos"]
		var a1: Vector2 = a.get("lane_end", a0)
		if _dist_to_segment(pos, a0, a1) <= float(a["radius"]):
			return float(a["effect"]["speed_factor"])
	return 1.0

## Active road blockade affecting convoy carts/soldiers at `pos` (returns dict or empty).
func obstruction_at(pos: Vector2) -> Dictionary:
	for a in active_of_kind("obstruction"):
		var id := str(a["id"])
		if float(triggered.get(id + "_cleared", 0.0)) >= 1.0:
			continue
		if pos.distance_to(a["pos"]) <= float(a["radius"]):
			return a
	return {}

func mark_triggered(anchor_id: String, msg: String) -> void:
	if not triggered.has(anchor_id):
		triggered[anchor_id] = true
		event_log.append(msg)

static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
