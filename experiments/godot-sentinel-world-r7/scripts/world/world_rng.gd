class_name WorldRng
extends RefCounted
## Deterministic seeded RNG matching SENTINEL's LCG / Mulberry32 convention (src/campaign/rng.js & sim_rng.gd).
## Never uses wall-clock time or global randomize().

const M32 := 0xFFFFFFFF

var state: int


func _init(seed_value: int = 147) -> void:
	state = seed_value & M32


## Advances state with the same 32-bit LCG constants used by src/campaign/rng.js / sim_rng.gd.
func next_u32() -> int:
	state = (state * 1664525 + 1013904223) & M32
	return state


func next_float() -> float:
	return float(next_u32()) / 4294967296.0


func range_f(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next_float()


func range_i(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	return lo + (next_u32() % (hi - lo + 1))


func chance(p: float) -> bool:
	return next_float() < p


func pick(items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[next_u32() % items.size()]


## Pure coordinate hash for deterministic spatial detail without altering sequential stream order.
static func hash2d(seed_value: int, x: int, y: int, salt: int = 0) -> float:
	var h: int = (seed_value ^ (x * 374761393) ^ (y * 668265263) ^ (salt * 1442695041)) & M32
	h = ((h ^ (h >> 13)) * 1274126177) & M32
	h = (h ^ (h >> 16)) & M32
	return float(h) / 4294967296.0
