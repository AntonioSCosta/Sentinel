class_name Valley
extends RefCounted
## The Tribola gorge as pure functions of (x, z) in metres: relief, stream, road and the masks that place ground
## materials and vegetation. Deterministic (fixed noise seeds) and free of scene state, so the same field can drive
## rendering, navigation and physics later. +X runs down the valley (the column marches from x = 0 towards x = W),
## +Z runs from the granite wall (south, small z) towards the heath slope (north, large z).

const W := 240.0          # playable width (m)
const H := 160.0          # playable depth (m)
const MARGIN := 80.0      # terrain continues this far beyond the playable area, for the horizon
const GORGE_X := 128.0    # where the valley is narrowest
const FORD_X := 205.0     # where the road crosses the stream

## Loose boulders perched on the wall above the road (T1 trap). Each entry: Vector2(x, s) with s = metres up-slope
## from the foot of the wall.
const LOOSE := [Vector2(114.0, 8.0), Vector2(128.0, 9.5), Vector2(142.0, 8.5)]

var _relief := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _patch := FastNoiseLite.new()
var _detail := FastNoiseLite.new()

var _hills := FastNoiseLite.new()
## Rounded granite domes and tors (as on the Gerês, Alvão and Estrela slopes): Vector4(x, z, radius, height).
var domes: Array[Vector4] = []

func _init(seed_v := 147) -> void:
	_hills.seed = seed_v + 4; _hills.frequency = 0.004; _hills.fractal_octaves = 4
	var r := RandomNumberGenerator.new(); r.seed = seed_v * 31 + 7
	var x := -60.0
	while x < W + 60.0:   # domes bulging out of the granite wall
		var s := r.randf_range(5.0, 30.0)
		domes.append(Vector4(x, foot(x) - s, r.randf_range(5.0, 11.0), r.randf_range(2.0, 6.5)))
		x += r.randf_range(8.0, 15.0)
	x = -40.0
	while x < W + 40.0:   # smaller whalebacks on the heath slope: cover for an ambush
		var n := r.randf_range(10.0, 55.0)
		domes.append(Vector4(x, centre(x) + half_width(x) * 0.95 + n, r.randf_range(3.5, 7.0), r.randf_range(1.2, 3.2)))
		x += r.randf_range(18.0, 34.0)
	_relief.seed = seed_v; _relief.frequency = 0.018; _relief.fractal_octaves = 4
	_ridge.seed = seed_v + 1; _ridge.frequency = 0.032; _ridge.fractal_octaves = 3
	_patch.seed = seed_v + 2; _patch.frequency = 0.028; _patch.fractal_octaves = 3
	_detail.seed = seed_v + 3; _detail.frequency = 0.11; _detail.fractal_octaves = 2

static func _gauss(t: float) -> float:
	return exp(-t * t)

## Valley axis (z of the valley centre line) at x.
func centre(x: float) -> float:
	return 84.0 + 10.0 * sin(x * 0.022) + 4.0 * sin(x * 0.061 + 1.3)

## Half-width of the flat valley floor: wide upstream and downstream, 9 m at the gorge.
func half_width(x: float) -> float:
	return 26.0 - 17.0 * _gauss((x - GORGE_X) / 30.0)

## Floor level: the valley drops gently downstream.
func floor_height(x: float) -> float:
	return 4.0 - 0.012 * x

func stream_z(x: float) -> float:
	return centre(x) + half_width(x) * 0.45

## The road runs at the foot of the granite wall, crosses the ford and continues on the north bank.
func road_z(x: float) -> float:
	var south := centre(x) - half_width(x) * 0.5
	var north := stream_z(x) + 7.0
	return lerpf(south, north, smoothstep(FORD_X - 9.0, FORD_X + 9.0, x))

func _fordness(x: float) -> float:
	return 1.0 - smoothstep(4.0, 11.0, absf(x - FORD_X))

## Foot of the granite wall: an irregular line, never closer to the road than the valley floor's edge.
func foot(x: float) -> float:
	return centre(x) - half_width(x) - (1.4 + 1.2 * sin(x * 0.083 + 0.7) + 0.7 * sin(x * 0.21 + 2.0))

## Height of the south (granite) wall above the floor; also used as a mask for rock and outcrops.
func wall(x: float, z: float) -> float:
	var s := foot(x) - z
	if s <= 0.0: return 0.0
	var g := _gauss((x - GORGE_X) / 42.0)
	var hs := 14.0 + 18.0 * g + 3.5 * sin(x * 0.047 + 1.0)
	var ls := 24.0 - 8.0 * g + 40.0 * gully(x)   # two goat paths up the wall
	var t := clampf(s / ls, 0.0, 1.0)
	var prof := hs * (1.0 - pow(1.0 - t, 2.2))
	if s > ls: prof += 0.10 * (s - ls)
	return prof

## 1 on the two goat paths that climb the granite wall (x = 84 and x = 176), 0 elsewhere.
func gully(x: float) -> float:
	return clampf(_gauss((x - 84.0) / 8.0) + _gauss((x - 176.0) / 8.0), 0.0, 1.0)

## Height of the north (heath) slope above the floor.
func heath_slope(x: float, z: float) -> float:
	var n := z - (centre(x) + half_width(x) * 0.95)
	if n <= 0.0: return 0.0
	var hn := 11.0 + 5.0 * _gauss((x - GORGE_X) / 60.0)
	var prof := hn * smoothstep(0.0, 48.0, n)
	if n > 48.0: prof += 0.06 * (n - 48.0)
	return prof

## Distance up-slope from the foot of the wall (negative on the valley floor).
func wall_distance(x: float, z: float) -> float:
	return foot(x) - z

## 0 on the road and the stream, 1 a few metres away: keeps domes and crags off the tracks.
func _clear_of_tracks(x: float, z: float) -> float:
	return smoothstep(3.5, 7.0, absf(z - road_z(x))) * smoothstep(3.0, 6.0, absf(z - stream_z(x)))

## Summed height of the granite domes at (x, z). Domes are bucketed by x (12 m bins, radius at most 11 m).
func dome_height(x: float, z: float) -> float:
	if _bins.is_empty():
		for d in domes:
			var k := int(floor(d.x / 12.0))
			if not _bins.has(k): _bins[k] = []
			_bins[k].append(d)
	var h := 0.0
	var k0 := int(floor(x / 12.0))
	for k in [k0 - 1, k0, k0 + 1]:
		if _bins.has(k): h += _dome_sum(_bins[k], x, z)
	return h

var _bins := {}

func _dome_sum(list: Array, x: float, z: float) -> float:
	var h := 0.0
	for d: Vector4 in list:
		var dx := x - d.x; var dz := z - d.y
		var q := (dx * dx + dz * dz) / (d.z * d.z)
		if q < 1.0: h += d.w * pow(1.0 - q, 1.5)
	return h

func height(x: float, z: float) -> float:
	var fl := floor_height(x)
	var wl := wall(x, z)
	var hn := heath_slope(x, z)
	var wallness := clampf(wl / 6.0, 0.0, 1.0)
	var h := fl + wl + hn
	var calm := 0.2 + 0.8 * smoothstep(3.0, 12.0, absf(z - stream_z(x)))   # a level floor along the stream
	h += _relief.get_noise_2d(x, z) * (1.2 + 1.6 * clampf(hn / 8.0, 0.0, 1.0)) * (1.0 - 0.5 * wallness) * calm
	var crag := pow(_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 2.0)
	h += crag * 4.5 * (1.0 - gully(x)) * wallness * (1.0 - clampf((wl - 26.0) / 10.0, 0.0, 1.0))
	h += _detail.get_noise_2d(x, z) * 0.25 * calm
	h += dome_height(x, z) * _clear_of_tracks(x, z) * (1.0 - gully(x))
	# stream channel, shallow at the ford
	var ds := absf(z - stream_z(x))
	var depth := lerpf(1.5, 0.4, _fordness(x))
	h -= depth * (1.0 - smoothstep(1.6, 4.4, ds))
	# road: a levelled track at floor height
	var dr := absf(z - road_z(x))
	var level := fl + 0.12 - depth * (1.0 - smoothstep(1.6, 4.4, ds)) * _fordness(x)
	h = lerpf(h, level, (1.0 - smoothstep(2.2, 4.8, dr)) * 0.9)
	# small ledges where the loose boulders sit
	for spot in LOOSE:
		var lz: float = foot(spot.x) - spot.y
		var dl := Vector2(x - spot.x, z - lz).length()
		if dl < 4.0:
			var ledge := floor_height(spot.x) + wall(spot.x, lz) + 0.3
			h = lerpf(h, ledge, (1.0 - smoothstep(1.6, 4.0, dl)) * 0.8)
	return h

## World position of loose boulder `i` (centre of its ledge).
func loose_position(i: int) -> Vector3:
	var spot: Vector2 = LOOSE[i]
	var z: float = foot(spot.x) - spot.y
	return Vector3(spot.x, height(spot.x, z), z)

# ─────────── masks (0..1) ───────────

func road_mask(x: float, z: float) -> float:
	return 1.0 - smoothstep(1.7, 2.9, absf(z - road_z(x)))

func wet_mask(x: float, z: float) -> float:
	return 1.0 - smoothstep(1.5, 7.0, absf(z - stream_z(x)))

func water_mask(x: float, z: float) -> float:
	return 1.0 - smoothstep(1.2, 2.4, absf(z - stream_z(x)))

## Woodland density: clumped groves on the heath slope, along the upper wall and up- and downstream on the floor.
func forest(x: float, z: float) -> float:
	var p := _patch.get_noise_2d(x, z) * 0.5 + 0.5
	var wl := wall(x, z)
	var hn := heath_slope(x, z)
	var s := wall_distance(x, z)
	var region := 0.0
	if hn > 0.6: region = 0.75
	elif s > 0.0:
		var g := _gauss((x - GORGE_X) / 42.0)
		var top := 24.0 - 8.0 * g
		region = 0.85 if s > top + 2.0 else (0.12 if wl > 1.0 else 0.4)
	else:
		region = 0.35 * (1.0 - _gauss((x - GORGE_X) / 26.0))
	var keep_clear := smoothstep(5.5, 9.0, absf(z - road_z(x))) * smoothstep(3.5, 6.0, absf(z - stream_z(x)))
	return region * smoothstep(0.42, 0.66, p) * keep_clear

## Heath (urze) on open slopes.
func heath(x: float, z: float) -> float:
	var p := _patch.get_noise_2d(x * 1.7 + 40.0, z * 1.7) * 0.5 + 0.5
	var open_slope := clampf(heath_slope(x, z) / 3.0, 0.0, 1.0) + clampf(wall_distance(x, z) / 30.0, 0.0, 1.0) * 0.6
	var keep_clear := smoothstep(3.5, 6.0, absf(z - road_z(x))) * smoothstep(2.5, 4.5, absf(z - stream_z(x)))
	return clampf(open_slope, 0.0, 1.0) * smoothstep(0.35, 0.6, p) * (1.0 - forest(x, z)) * keep_clear

## Exposed granite: the steep part of the wall plus crags.
func rock(x: float, z: float) -> float:
	var wl := wall(x, z)
	var g := _gauss((x - GORGE_X) / 42.0)
	var hs := 14.0 + 18.0 * g
	var band := smoothstep(1.0, 4.0, wl) * (1.0 - smoothstep(hs - 3.0, hs + 2.0, wl))
	var crag := pow(_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 2.0)
	var dome := clampf(dome_height(x, z) / 1.2, 0.0, 1.0) * _clear_of_tracks(x, z)
	return clampf(band * (0.12 + 0.95 * pow(crag, 1.4)) + dome, 0.0, 1.0) * (1.0 - gully(x))

## Dry ground (versus green grass): heath slopes, upper wall and patches on the floor.
func dry(x: float, z: float) -> float:
	var p := _relief.get_noise_2d(x * 2.3, z * 2.3) * 0.5 + 0.5
	var slope_dry := clampf(heath_slope(x, z) / 6.0, 0.0, 1.0) * 0.7 + clampf(wall_distance(x, z) / 20.0, 0.0, 1.0) * 0.5
	return clampf(slope_dry + (p - 0.45) * 0.9, 0.0, 1.0) * (1.0 - wet_mask(x, z) * 0.8)

## Distant country around the playable terrain (backdrop only): the valley's slopes keep rising and big rolling hills
## grow with the distance from the terrain edge, so the gorge sits in a landscape instead of on a plate.
func backdrop_height(x: float, z: float) -> float:
	var ex := maxf(maxf(-MARGIN - x, x - (W + MARGIN)), 0.0)
	var ez := maxf(maxf(-MARGIN - z, z - (H + MARGIN)), 0.0)
	var out := sqrt(ex * ex + ez * ez)
	return height(x, z) + (_hills.get_noise_2d(x, z) * 0.5 + 0.5) * 70.0 * smoothstep(0.0, 260.0, out) + out * 0.05
