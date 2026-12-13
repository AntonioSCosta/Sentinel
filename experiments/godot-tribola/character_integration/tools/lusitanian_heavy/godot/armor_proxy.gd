## Analytic proxy of the V1.4 disc cuirass (build_armor_v14.gd writes it beside the GLB as <armor>.json), shared by the
## builder and validate.gd: the clearance of a body point from the armour's inner faces, in the armour's own rest space.

## Trunk bones whose vertices the armour must clear.
const TORSO := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"]


## Clearance (m) of point [p] (armour rest space) from the inner faces: > 0 clear, < 0 through; INF when no part of the
## armour lies over it (outside every disc's footprint and every strap's band).
static func clearance(proxy: Dictionary, p: Vector3) -> float:
	var best := INF
	for d: Dictionary in proxy["discs"]:
		var o := _v(d["origin"])
		var q := p - o
		var x := q.dot(_v(d["x"]))
		var y := q.dot(_v(d["y"]))
		var r := Vector2(x, y).length()
		var z := q.dot(_v(d["z"]))
		if r <= float(d["r"]) and z > -0.15:
			best = minf(best, _profile(r, float(d["r"]), float(d["dome"])) - z)
	for s: Dictionary in proxy["straps"]:  # polar in the strap's plane about its centre, as build_armor_v14.gd swept it
		var q := p - _v(s["c"])
		if absf(q.dot(_v(s["n"]))) > float(s["hw"]):
			continue
		var ang := atan2(q.dot(_v(s["v"])), q.dot(_v(s["u"])))
		if ang < 0.0:
			ang += TAU
		var end := float(s["end"])
		if ang > end:
			continue
		var reach: Array = s["reach"]
		var x := ang / end * (reach.size() - 1)
		var k := mini(int(x), reach.size() - 2)
		var r := lerpf(float(reach[k]), float(reach[k + 1]), x - k)
		var rr := Vector2(q.dot(_v(s["u"])), q.dot(_v(s["v"]))).length()
		if rr > r - 0.08:  # skip what lies deep inside the body under it
			best = minf(best, r - rr)
	return best


## True when [p] lies inside a disc's footprint (1 cm in from the rim) behind its outer face and less than 8 cm behind
## its inner face: between the plate and the chest, where an arm cannot be without going through one or the other.
static func between_disc_and_chest(proxy: Dictionary, p: Vector3) -> bool:
	for d: Dictionary in proxy["discs"]:
		var q := p - _v(d["origin"])
		var r := Vector2(q.dot(_v(d["x"])), q.dot(_v(d["y"]))).length()
		var z := q.dot(_v(d["z"]))
		var h := _profile(minf(r, float(d["r"])), float(d["r"]), float(d["dome"]))
		if r <= float(d["r"]) - 0.01 and z < h + 0.0016 and z > h - 0.08:
			return true
	return false


static func _profile(r: float, rad: float, dome: float) -> float:
	var u := clampf(r / rad, 0.0, 1.0)
	var h := dome * (1.0 - u * u)
	for rib in [0.38, 0.62, 0.84]:
		h += 0.0016 * exp(-pow((u - rib) / 0.025, 2.0))
	h += 0.006 * exp(-pow(u / 0.09, 2.0))
	h -= 0.002 * smoothstep(0.93, 1.0, u)
	return h


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
