class_name SimRng
extends RefCounted
## Bit-exact port of mulberry32 from src/campaign/rng.js. The world keeps its 32-bit state in `state.rng`, so a save
## restores the exact sequence. Every draw must happen in a fixed order inside the simulation tick.

const M32 := 0xFFFFFFFF


## 32-bit multiply keeping the low 32 bits (JS Math.imul), without overflowing 64-bit ints.
static func imul(a: int, b: int) -> int:
	a &= M32
	b &= M32
	var lo := a & 0xFFFF
	var hi := a >> 16
	return (lo * b + (((hi * b) & 0xFFFF) << 16)) & M32


## Advances a raw 32-bit state; returns [new_state, value in [0, 1)].
static func advance(s: int) -> Array:
	s = (s + 0x6D2B79F5) & M32
	var t := s
	t = imul(t ^ (t >> 15), t | 1)
	t = t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M32)
	return [s, float((t ^ (t >> 14)) & M32) / 4294967296.0]


## Next value in [0, 1) from a Dictionary holding the state under `rng`.
static func next(holder: Dictionary) -> float:
	var r := advance(int(holder.rng))
	holder.rng = r[0]
	return r[1]


static func range_f(holder: Dictionary, a: float, b: float) -> float:
	return a + next(holder) * (b - a)


static func int_in(holder: Dictionary, a: int, b: int) -> int:
	return a + int(floor(next(holder) * (b - a + 1)))


static func chance(holder: Dictionary, p: float) -> bool:
	return next(holder) < p


static func pick(holder: Dictionary, arr: Array) -> Variant:
	return arr[int(floor(next(holder) * arr.size()))]


## Weighted pick over entries with a `weight` field.
static func weighted(holder: Dictionary, entries: Array) -> Dictionary:
	var total := 0.0
	for e in entries:
		total += float(e.weight)
	var roll := next(holder) * total
	for e in entries:
		roll -= float(e.weight)
		if roll < 0.0:
			return e
	return entries[-1]


## A fresh holder seeded like makeRng(seed).
static func holder(seed: int) -> Dictionary:
	return {"rng": seed & M32}
