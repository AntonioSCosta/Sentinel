class_name ScenarioConfig2D
extends RefCounted
## Unified data-driven encounter configurations for SENTINEL 2D V2.
## Three distinct encounter types sharing ONE simulation engine (BattleSim2D) and replaceable map queries:
##   1. convoy_ambush   — Eagles' Road: Hit-and-run heist on a 50-man Roman supply convoy (2 ox-carts).
##   2. village_defense — Castro da Serra: Defend 3 Lusitanian roundhouses & villagers vs 3 Roman waves.
##   3. outpost_raid    — Castra Minora: Free prisoners & raid Roman arms caches before the Relief Column arrives.

const WARRIOR_NAMES := [
	"Viriato", "Tautalo", "Audax", "Ditalco", "Minuro",
	"Bodo", "Caisaro", "Punico", "Tangino", "Aranto",
	"Caturis", "Boutio", "Dobitero", "Reburro", "Tongio",
	"Alburo", "Camalo", "Cloutio", "Medamo", "Pintamo",
	"Talabo", "Virio", "Maelo", "Corocotta", "Endovelo",
]

static func list_ids() -> Array[String]:
	return ["convoy_ambush", "village_defense", "outpost_raid"]

static func get_scenario(id: String, map: EaglesRoadMap) -> Dictionary:
	match id:
		"village_defense":
			return _build_village_defense(map)
		"outpost_raid":
			return _build_outpost_raid(map)
		_:
			return _build_convoy_ambush(map)

static func _build_convoy_ambush(map: EaglesRoadMap) -> Dictionary:
	var ry26 := int(round(map.road_y_at_tile(26)))
	var ry38 := int(round(map.road_y_at_tile(38)))
	return {
		"id": "convoy_ambush",
		"type": "convoy_ambush",
		"title": "Eagles' Road — Convoy Ambush",
		"subtitle": "Seize provisions from the Roman ox-carts and escape into the Serra.",
		"briefing": "A 50-man Roman column escorts 2 supply carts through the gorge. Stall the carts, shatter an escort, loot provisions, and withdraw — you do NOT need to fight the whole legion.",
		"camera_focus": map.tile_to_world(28, 19),
		"camera_zoom": 2.15,
		"prep_min_x": 165.0,
		"allow_extract_victory": true,
		"time_limit_s": 210.0,
		"relief_eta_s": 0.0,
		"lus_spawns": [
			{"id": 1, "key": 1, "name": "Wolves", "role_label": "Viriato & Blades", "pos": map.tile_to_world(19, 16), "heading": PI * 0.45,
				"roles": ["viriato", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 2, "key": 2, "name": "Bears", "role_label": "Spearmen", "pos": map.tile_to_world(23, 15), "heading": PI * 0.50,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
			{"id": 3, "key": 3, "name": "Lynx", "role_label": "Swordsmen", "pos": map.tile_to_world(22, 25), "heading": -PI * 0.45,
				"roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 4, "key": 4, "name": "Hawks", "role_label": "Slingers", "pos": map.tile_to_world(22, 7), "heading": PI * 0.50,
				"roles": ["fundeiro", "fundeiro", "fundeiro", "fundeiro", "fundeiro"]},
			{"id": 5, "key": 5, "name": "Stags", "role_label": "Spearmen", "pos": map.tile_to_world(31, 26), "heading": -PI * 0.55,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
		],
		"carts": [
			{"id": 1, "name": "Supply Cart I", "road_dist": 218.0, "bundles": 3},
			{"id": 2, "name": "Supply Cart II", "road_dist": 134.0, "bundles": 3},
		],
		"rom_groups": [
			{"id": 101, "name": "Vanguard Scouts", "dist": 298.0, "roles": _rep("velite", 6), "scout": true, "escort_cart_id": 0, "officer": false, "ai": "convoy", "wave_t": 0.0},
			{"id": 102, "name": "First Maniple", "dist": 258.0, "roles": _rep("legionario", 12), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "convoy", "wave_t": 0.0},
			{"id": 103, "name": "Cart I Escort", "dist": 210.0, "roles": _rep("legionario", 6), "scout": false, "escort_cart_id": 1, "officer": false, "ai": "convoy", "wave_t": 0.0},
			{"id": 104, "name": "Skirmish Screen", "dist": 172.0, "roles": _rep("velite", 8), "scout": true, "escort_cart_id": 0, "officer": false, "ai": "convoy", "wave_t": 0.0},
			{"id": 105, "name": "Cart II Escort", "dist": 126.0, "roles": _rep("legionario", 6), "scout": false, "escort_cart_id": 2, "officer": false, "ai": "convoy", "wave_t": 0.0},
			{"id": 106, "name": "Rearguard Maniple", "dist": 72.0, "roles": _rep("legionario", 12), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "convoy", "wave_t": 0.0},
		],
		"buildings": [],
		"caches": [],
		"prisoner_pens": [],
		"prep_anchors": map.prep_anchors.duplicate(true),
		"presets": [
			{"name": "Gorge Hammer", "ids": ["obstruction_defile", "sling_perch_north"]},
			{"name": "Ghost Pincer", "ids": ["false_trail", "screen_north", "withdrawal_north"]},
			{"name": "Ford Trap", "ids": ["obstruction_ford", "withdrawal_south"]},
		],
		"default_anchor_pos": map.tile_to_world(26, ry26),
		"alt_anchor_pos": map.tile_to_world(38, ry38),
	}

static func _build_village_defense(map: EaglesRoadMap) -> Dictionary:
	var anchors: Array[Dictionary] = [
		{
			"id": "obstruction_east_pass",
			"kind": "obstruction",
			"name": "East Pass Barricade",
			"cost": 3,
			"pos": map.tile_to_world(47, 13),
			"radius": 34.0,
			"desc": "Blocks Roman raiders climbing East Crag Pass (0.45x speed, 12s breach).",
			"effect": {"stall_s": 12.0, "speed_factor": 0.45},
		},
		{
			"id": "obstruction_west_pass",
			"kind": "obstruction",
			"name": "West Pass Barricade",
			"cost": 3,
			"pos": map.tile_to_world(15, 13),
			"radius": 34.0,
			"desc": "Stalls flanking Romans ascending the West Goat Pass (12s breach).",
			"effect": {"stall_s": 12.0, "speed_factor": 0.45},
		},
		{
			"id": "sling_perch_hamlet",
			"kind": "slingPosition",
			"name": "Hamlet Overlook Perch",
			"cost": 2,
			"pos": map.tile_to_world(44, 7),
			"radius": 48.0,
			"desc": "Stone breastwork overlooking East Pass (+35% volley power, +28% range).",
			"effect": {"volley_factor": 1.35, "range_factor": 1.28},
		},
		{
			"id": "screen_east_woods",
			"kind": "screen",
			"name": "Hillside Ambush Blind",
			"cost": 1,
			"pos": map.tile_to_world(45, 23),
			"radius": 52.0,
			"desc": "Hides counter-attackers below the cliff for a rear Wedge strike (-55% sight).",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "screen_ridge_pines",
			"kind": "screen",
			"name": "Ridge Pine Blind",
			"cost": 1,
			"pos": map.tile_to_world(37, 6),
			"radius": 52.0,
			"desc": "Conceals plateau reserves for a sudden flank charge (-55% sight).",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "false_trail_raiders",
			"kind": "falseTrail",
			"name": "Decoy Campfire Lure",
			"cost": 2,
			"pos": map.tile_to_world(31, 25),
			"radius": 46.0,
			"desc": "Draws Roman Vanguard scouts away from the hamlet approach for 16s.",
			"effect": {"lure_s": 16.0},
		},
		{
			"id": "withdrawal_hamlet",
			"kind": "withdrawalMark",
			"name": "Mountain Evacuation Way",
			"cost": 2,
			"pos": map.tile_to_world(52, 6),
			"lane_end": map.tile_to_world(59, 5),
			"radius": 62.0,
			"desc": "Prepared escape lane (+35% retreat speed & stamina recovery near hamlet).",
			"effect": {"speed_factor": 1.35},
		},
	]
	return {
		"id": "village_defense",
		"type": "village_defense",
		"title": "Castro da Serra — Village Defense",
		"subtitle": "Defend the 3 Lusitanian roundhouses against Roman punitive raiders.",
		"briefing": "Three waves of Roman raiders are storming the hillfort hamlet to burn its roundhouses. Hold the stepped passes in Shield Wall, shatter their morale with flank Wedge charges, or evacuate survivors if overwhelmed.",
		"camera_focus": map.tile_to_world(48, 12),
		"camera_zoom": 1.95,
		"prep_min_x": 180.0,
		"allow_extract_victory": false,
		"time_limit_s": 105.0,
		"relief_eta_s": 0.0,
		"lus_spawns": [
			{"id": 1, "key": 1, "name": "Wolves", "role_label": "Viriato & Blades", "pos": map.tile_to_world(49, 7), "heading": PI * 0.65,
				"roles": ["viriato", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 2, "key": 2, "name": "Bears", "role_label": "Spearmen", "pos": map.tile_to_world(47, 9), "heading": PI * 0.50,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
			{"id": 3, "key": 3, "name": "Lynx", "role_label": "Swordsmen", "pos": map.tile_to_world(38, 6), "heading": PI * 0.20,
				"roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 4, "key": 4, "name": "Hawks", "role_label": "Slingers", "pos": map.tile_to_world(44, 7), "heading": PI * 0.50,
				"roles": ["fundeiro", "fundeiro", "fundeiro", "fundeiro", "fundeiro"]},
			{"id": 5, "key": 5, "name": "Stags", "role_label": "Spearmen", "pos": map.tile_to_world(45, 22), "heading": -PI * 0.50,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
		],
		"carts": [],
		"rom_groups": [
			# Wave 1 — Immediate punitive vanguard marching toward East Pass & Hamlet!
			{"id": 201, "name": "Arsonist Scouts", "spawn_pos": map.tile_to_world(34, 20), "roles": _rep("velite", 8), "scout": true, "escort_cart_id": 0, "officer": false, "ai": "raider", "wave_t": 0.0},
			{"id": 202, "name": "First Assault Cohort", "spawn_pos": map.tile_to_world(30, 20), "roles": _rep("legionario", 8), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "raider", "wave_t": 0.0},
			# Wave 2 — Flanking push via both passes at t = 22s
			{"id": 203, "name": "West Pass Raiders", "spawn_pos": map.tile_to_world(15, 20), "roles": _rep("legionario", 8), "scout": false, "escort_cart_id": 0, "officer": false, "ai": "raider", "wave_t": 22.0},
			{"id": 204, "name": "Tribune's Torchmen", "spawn_pos": map.tile_to_world(26, 20), "roles": _rep("velite", 8), "scout": true, "escort_cart_id": 0, "officer": true, "ai": "raider", "wave_t": 24.0},
			# Wave 3 — Final heavy push at t = 44s
			{"id": 205, "name": "Heavy Assault Maniple", "spawn_pos": map.tile_to_world(20, 20), "roles": _rep("legionario", 10), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "raider", "wave_t": 44.0},
		],
		"buildings": [
			{"id": "house_west", "name": "Elder's Roundhouse", "pos": map.tile_to_world(51, 4), "hp": 100.0, "max_hp": 100.0, "villagers": 2},
			{"id": "house_north", "name": "Granary Roundhouse", "pos": map.tile_to_world(56, 3), "hp": 100.0, "max_hp": 100.0, "villagers": 2},
			{"id": "house_south", "name": "Smith's Roundhouse", "pos": map.tile_to_world(55, 7), "hp": 100.0, "max_hp": 100.0, "villagers": 2},
		],
		"caches": [],
		"prisoner_pens": [],
		"prep_anchors": anchors,
		"presets": [
			{"name": "Pass Hold", "ids": ["obstruction_east_pass", "sling_perch_hamlet"]},
			{"name": "Counter Ambush", "ids": ["false_trail_raiders", "screen_east_woods", "sling_perch_hamlet"]},
			{"name": "Double Barricade", "ids": ["obstruction_east_pass", "screen_ridge_pines", "screen_east_woods"]},
		],
	}

static func _build_outpost_raid(map: EaglesRoadMap) -> Dictionary:
	var ry38 := int(round(map.road_y_at_tile(38)))
	var anchors: Array[Dictionary] = [
		{
			"id": "obstruction_ford_relief",
			"kind": "obstruction",
			"name": "Ford Delay Barricade",
			"cost": 3,
			"pos": map.tile_to_world(37, ry38),
			"radius": 34.0,
			"desc": "Delays the Roman Relief Column crossing the ford (+14s stall).",
			"effect": {"stall_s": 14.0, "speed_factor": 0.45},
		},
		{
			"id": "false_trail_patrol",
			"kind": "falseTrail",
			"name": "False Alarm Decoy",
			"cost": 2,
			"pos": map.tile_to_world(41, 25),
			"radius": 46.0,
			"desc": "Draws Outpost Patrol Velites away from the Prisoner Pen for 16s.",
			"effect": {"lure_s": 16.0},
		},
		{
			"id": "sling_perch_outpost",
			"kind": "slingPosition",
			"name": "East Cliff Perch",
			"cost": 2,
			"pos": map.tile_to_world(46, 7),
			"radius": 48.0,
			"desc": "Elevated stone parapet dominating the watchpost (+35% volley, +28% range).",
			"effect": {"volley_factor": 1.35, "range_factor": 1.28},
		},
		{
			"id": "screen_raid_woods",
			"kind": "screen",
			"name": "East Woods Blind",
			"cost": 1,
			"pos": map.tile_to_world(50, 24),
			"radius": 54.0,
			"desc": "Hides your infiltration strike force in the East Woods (-55% Roman sight).",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "screen_north_ridge",
			"kind": "screen",
			"name": "Pass Approach Blind",
			"cost": 1,
			"pos": map.tile_to_world(46, 13),
			"radius": 52.0,
			"desc": "Conceals raiders descending East Crag Pass onto the prisoner pen.",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "withdrawal_raid_north",
			"kind": "withdrawalMark",
			"name": "Hamlet Escape Way",
			"cost": 2,
			"pos": map.tile_to_world(48, 12),
			"lane_end": map.tile_to_world(59, 5),
			"radius": 58.0,
			"desc": "Marked exit route up East Crag Pass (+35% carry & retreat speed).",
			"effect": {"speed_factor": 1.35},
		},
		{
			"id": "withdrawal_raid_south",
			"kind": "withdrawalMark",
			"name": "South Trail Escape",
			"cost": 2,
			"pos": map.tile_to_world(48, 30),
			"lane_end": map.tile_to_world(59, 32),
			"radius": 58.0,
			"desc": "Marked southern escape lane (+35% carry & retreat speed).",
			"effect": {"speed_factor": 1.35},
		},
	]
	return {
		"id": "outpost_raid",
		"type": "outpost_raid",
		"title": "Castra Minora — Outpost Raid",
		"subtitle": "Free Lusitanian prisoners & loot Roman arms before the Relief Column arrives.",
		"briefing": "A Roman forward watchpost holds 4 Lusitanian captives and 3 crates of Roman weapons. Strike fast, break the Centurion's watch, free the captives, seize the arms, and escape before the Relief Column traps you!",
		"camera_focus": map.tile_to_world(47, 19),
		"camera_zoom": 2.05,
		"prep_min_x": 200.0,
		"allow_extract_victory": true,
		"time_limit_s": 165.0,
		"relief_eta_s": 40.0,
		"lus_spawns": [
			{"id": 1, "key": 1, "name": "Wolves", "role_label": "Viriato & Blades", "pos": map.tile_to_world(47, 13), "heading": PI * 0.50,
				"roles": ["viriato", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 2, "key": 2, "name": "Bears", "role_label": "Spearmen", "pos": map.tile_to_world(52, 24), "heading": -PI * 0.70,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
			{"id": 3, "key": 3, "name": "Lynx", "role_label": "Swordsmen", "pos": map.tile_to_world(48, 25), "heading": -PI * 0.55,
				"roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
			{"id": 4, "key": 4, "name": "Hawks", "role_label": "Slingers", "pos": map.tile_to_world(46, 7), "heading": PI * 0.50,
				"roles": ["fundeiro", "fundeiro", "fundeiro", "fundeiro", "fundeiro"]},
			{"id": 5, "key": 5, "name": "Stags", "role_label": "Spearmen", "pos": map.tile_to_world(31, 26), "heading": -PI * 0.20,
				"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
		],
		"carts": [],
		"rom_groups": [
			# Fortified Watchpost Garrison (30 Romans)
			{"id": 301, "name": "Ford Patrol", "spawn_pos": map.tile_to_world(41, 20), "roles": _rep("velite", 6), "scout": true, "escort_cart_id": 0, "officer": false, "ai": "garrison", "wave_t": 0.0},
			{"id": 302, "name": "Prisoner Pen Guard", "spawn_pos": map.tile_to_world(45, 17), "roles": _rep("legionario", 6), "scout": false, "escort_cart_id": 0, "officer": false, "ai": "garrison", "wave_t": 0.0},
			{"id": 303, "name": "Centurion's Watch", "spawn_pos": map.tile_to_world(49, 18), "roles": _rep("legionario", 8), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "garrison", "wave_t": 0.0},
			{"id": 304, "name": "Depot Sentries", "spawn_pos": map.tile_to_world(46, 21), "roles": _rep("legionario", 6), "scout": false, "escort_cart_id": 0, "officer": false, "ai": "garrison", "wave_t": 0.0},
			# Relief Column marching in from the West at t = 40s!
			{"id": 305, "name": "Relief Vanguard", "spawn_pos": map.tile_to_world(12, 20), "roles": _rep("velite", 6), "scout": true, "escort_cart_id": 0, "officer": false, "ai": "relief", "wave_t": 40.0},
			{"id": 306, "name": "Relief Century", "spawn_pos": map.tile_to_world(8, 20), "roles": _rep("legionario", 12), "scout": false, "escort_cart_id": 0, "officer": true, "ai": "relief", "wave_t": 40.0},
		],
		"buildings": [],
		"caches": [
			{"id": "cache_arms_1", "name": "Gladius & Scutum Rack", "pos": map.tile_to_world(49, 19), "bundles": 2, "kind": "weapons"},
			{"id": "cache_arms_2", "name": "Roman Supply Chest", "pos": map.tile_to_world(45, 22), "bundles": 2, "kind": "provisions"},
		],
		"prisoner_pens": [
			{"id": "pen_main", "name": "Captive Pen", "pos": map.tile_to_world(44, 16), "prisoners": 4},
		],
		"prep_anchors": anchors,
		"presets": [
			{"name": "Prison Break", "ids": ["false_trail_patrol", "screen_raid_woods", "withdrawal_raid_north"]},
			{"name": "Decapitation", "ids": ["sling_perch_outpost", "screen_north_ridge", "withdrawal_raid_north"]},
			{"name": "Delay Relief", "ids": ["obstruction_ford_relief", "sling_perch_outpost"]},
		],
	}

static func _rep(role: String, n: int) -> Array:
	var a := []
	for _i in n: a.append(role)
	return a

## BENCHMARK ONLY (performance and sprite/unit tests): the Eagles' Road convoy ambush at 25, 75 or 150 people in
## total. 75 is the shipped scenario (25 Lusitanians against 50 Romans). Not an encounter of the campaign.
static func benchmark(map: EaglesRoadMap, people: int) -> Dictionary:
	var sc := _build_convoy_ambush(map)
	if people == 75:
		return sc
	var lus: Array = sc["lus_spawns"]
	var rom: Array = sc["rom_groups"]
	if people <= 25:
		sc["lus_spawns"] = [lus[0], lus[2]]
		var keep := [rom[2], rom[3], rom[4]]
		keep[1]["roles"] = _rep("velite", 3)
		sc["rom_groups"] = keep
	else:
		for i in 5:
			var extra: Dictionary = (lus[i] as Dictionary).duplicate(true)
			extra["id"] = int(extra["id"]) + 5
			extra["key"] = int(extra["key"]) + 5
			extra["name"] = str(extra["name"]) + " II"
			var roles: Array = []
			for r in (extra["roles"] as Array):
				roles.append("espadeiro" if r == "viriato" else r)   # there is only one Viriato
			extra["roles"] = roles
			extra["pos"] = (extra["pos"] as Vector2) + Vector2(34.0, 22.0 if i % 2 == 0 else -22.0)
			lus.append(extra)
		var more := [[107, "Reserve Maniple I", 250.0, "legionario", 12], [108, "Reserve Skirmishers", 290.0, "velite", 8],
			[109, "Reserve Maniple II", 330.0, "legionario", 12], [110, "Reserve Maniple III", 380.0, "legionario", 12],
			[111, "Reserve Rearguard", 430.0, "legionario", 6]]
		for m in more:
			rom.append({"id": m[0], "name": m[1], "dist": m[2], "roles": _rep(m[3], m[4]), "scout": m[3] == "velite",
				"escort_cart_id": 0, "officer": false, "ai": "convoy", "wave_t": 0.0})
	return sc
