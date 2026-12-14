extends SceneTree
# Validate the actual inner boundaries of every drawn water scanline, not just
# a representative point per simulation tile. Exercise multiple art seeds.
const M = preload("res://scripts/world/eagles_road_map.gd")
const K = EaglesRoadMap.TileKind
const WET = [K.WATER, K.FORD, K.BRIDGE]
var errors = 0


func expect(ok: bool, why: String):
	if not ok:
		errors += 1
		if errors <= 8:
			push_error(why)


func _initialize():
	run.call_deferred()


func run():
	var source = M.new()
	var original = var_to_bytes(
		[
			source.kind,
			source.elev,
			source.cost,
			source.cover,
			source.props,
			source.reach,
			source.road_waypoints,
			source.prep_anchors
		]
	)
	var profiles = {}
	var average = 0.0
	var old_width = 0.0
	for i in 25:
		var r = MapRenderer2D.new()
		r.profile = r.profile.duplicate()
		r.profile.seed_value = 147 + i % 24
		r.setup(source)
		var art = r.landscape
		var signature = hash([art.channels, art.planted, art.bank_rocks])
		if i < 24:
			expect(not profiles.has(signature), "Repeated composition")
			profiles[signature] = i
		else:
			expect(profiles.get(signature, -1) == 0, "Non-repeatable visual generation")
		expect(art.flights.size() == 3, "Missing or merged pass")
		for tile in r._stairs:
			var visits = 0
			for flight in art.flights:
				if flight.has_point(tile.get_center()):
					visits += 1
			expect(visits == 1, "Unassigned step")
		for site in art.planted:
			expect(art.site_allowed(site[0]), "Ground cluster overlaps a reserved area")
		for y in M.H_PX:
			var span = art.channel(y)
			var next = art.channel(y + 1)
			expect(
				minf(span.y, next.y) - maxf(span.x, next.x) > 0, "Disconnected water near " + str(y)
			)
			for x in range(int(span.x), int(span.y)):
				expect(
					source.tile_kind(x / M.TILE, y / M.TILE) in WET,
					"Water outside mask near " + str(Vector2i(x, y))
				)
			if i == 0:
				average += span.y - span.x
				var lo = -INF
				var hi = INF
				for dy in [-1, 0, 1]:
					var row = r._river[clampi(y / M.TILE + dy, 0, M.H_TILES - 1)]
					lo = maxf(lo, row[0] - row[1] * .5)
					hi = minf(hi, row[0] + row[1] * .5)
				var prev = hi - lo if hi - lo >= 6 else r._river[y / M.TILE][1]
				old_width += maxf(prev - 2, 4)
		expect(
			(
				original
				== var_to_bytes(
					[
						source.kind,
						source.elev,
						source.cost,
						source.cover,
						source.props,
						source.reach,
						source.road_waypoints,
						source.prep_anchors
					]
				)
			),
			"Map state changed"
		)
		r.free()
	print(
		(
			"V0.2 stream mean %.2f px -> %.2f px. %d distinct art seeds, %d errors."
			% [old_width / M.H_PX, average / M.H_PX, profiles.size(), errors]
		)
	)
	quit(1 if errors else 0)
