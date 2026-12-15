extends RefCounted
## Walks Viriato through a local scene the way a player holding the movement keys does: a breadth-first route over
## passable tiles, followed with the scene's own scripted movement input (set_scripted_input → advance). No placement.
## Used by the V0.7 integration test and the journey recorder.

const DT := 1.0 / 60.0


## Tile centres from the figure to `target` (8-way, no corner cutting), or [] when there is no way.
static func route(map: EaglesRoadMap, from: Vector2, target: Vector2) -> Array:
	var a := map.world_to_tile(from)
	var b := map.world_to_tile(target)
	var prev := {a: a}
	var queue := [a]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == b:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if prev.has(n) or not map.in_bounds(n.x, n.y) or not map.passable_tile(n.x, n.y):
				continue
			if d.x != 0 and d.y != 0 and not (map.passable_tile(c.x + d.x, c.y) and map.passable_tile(c.x, c.y + d.y)):
				continue
			prev[n] = c
			queue.append(n)
	if not prev.has(b):
		return []
	var out := []
	var t := b
	while t != a:
		out.push_front(map.tile_to_world(t.x, t.y))
		t = prev[t]
	out.append(target)
	return out


## Walks until `reached.call()` is true or the route ends. `on_step` (optional) runs after every step (a recorder
## captures frames there). Returns true when reached.
static func walk(scene, target: Vector2, reached: Callable, on_step: Callable = Callable()) -> bool:
	var path := route(scene.map, scene.avatar.position, target)
	for p: Vector2 in path:
		for i in 60 * 20:
			if reached.call():
				scene.clear_scripted_input()
				return true
			var to: Vector2 = p - scene.avatar.position
			if to.length() < 4.0:
				break
			scene.set_scripted_input(to.normalized())
			scene.advance(DT)
			if on_step.is_valid():
				on_step.call()
	scene.clear_scripted_input()
	return reached.call()
