class_name Chronicle
extends RefCounted
## The world's memory: events as stable codes with arguments (never prose), so any language can tell them and saves
## stay language-free. Capped at rules.chronicle_max entries.


static func add(state: Dictionary, ctx: SimContext, code: String, args: Dictionary = {}) -> void:
	var entries: Array = state.chronicle
	entries.append({"h": state.hours, "code": code, "args": args})
	var cap := int(ctx.rules.chronicle_max)
	if entries.size() > cap:
		entries.remove_at(0)


## Entries newer than `since_hours`.
static func since(state: Dictionary, since_hours: float) -> Array:
	return state.chronicle.filter(func(e): return float(e.h) > since_hours)
