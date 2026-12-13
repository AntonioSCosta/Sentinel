extends SceneTree
## Lusitanian Heavy V1.3 helmet: a plain bronze bowl of the Montefortino family as found in the Iberian Peninsula in the
## 3rd-2nd c. BC (Tomar, in Lusitanian land; the iron Calaceite helmet, no cheek guards): a smooth raised bowl a little
## taller than a half sphere, a small cast button knob, a rope-moulded rim, a narrow neck flange; no plume, no cheek
## pieces (often missing in Iberian finds). Strabo III, 3, 6: most Lusitanians wore sinew helmets (the V1.2 cap), a few
## metal ones. Research: LUSITANIAN-HEAVY-V1.3.md. No Meshy credits for this candidate.
##
## Fit: the bowl is the smallest ellipsoid (centre and axes searched) that holds every head vertex above the rim, hair
## included, LINER metres inside its inner face: a raised bowl does not follow the skull's bumps as a cap does. Built
## in model space at the T-pose rest, attached to the Head bone with sockets.gd helmet() (identity), like V1.2's.
##
## usage: godot --headless --path <this folder> -s build_helmet_v13.gd -- --glb <V1 character.glb> --out <helmet.glb>

const S := preload("sockets.gd")
const AZ := 128  # columns round the bowl
const ROWS := 40  # rows from the apex to the rim
const RIM_AZ := 640  # columns of the rope moulding (about 8 per twist)
const LINER := 0.006  # m between the farthest head (or hair) vertex and the inner face: the felt or leather liner (V1.3-A 8 mm; 6 after the art-director review: the bowl read 15% too wide)
const THICK := 0.0018  # m, raised bronze sheet
const RIM_FRONT := 1.665  # m, brow edge (1.5-2 cm above the brows)
const RIM_SIDE := 1.652  # over the tops of the ears (ears free)
const RIM_BACK := 1.622  # at the nape, where the flange starts
const ROPE_H := 0.008  # m, rope moulding height
const ROPE_OUT := 0.0035  # m, how far it stands out
const TWISTS := 80  # twists round the rim (about 7.5 mm each)
const FLANGE := 0.018  # m, neck flange reach at the back (V1.3-A 3 cm, level: read as a brim)
const FLANGE_DROP := 0.010  # m it slopes down over that reach: about 30° down, over the nape
const FLANGE_SPAN := 1.05  # radians either side of straight back where the flange fades out (the rear 120°)
const APEX_MIN := 0.118  # m, inner bowl top over the brow edge: with the knob about 14 cm (Montefortino: 15-16 cm on a 57 cm head), inside validate.gd's 25 mm crown gap

var c := Vector3.ZERO  # ellipsoid centre
var ax := Vector3.ONE  # inner face semi-axes (x, y, z)


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	var verts := []
	for v: Vector3 in _head_vertices(args["glb"]):
		if v.y > _rim(atan2(v.x - S.HELMET_CENTER.x, v.z - S.HELMET_CENTER.z)) - 0.004:
			verts.append(v)
	_fit(verts)
	var bronze := SurfaceTool.new()
	bronze.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer := []
	var inner := []
	var uv := []
	for row in ROWS + 1:
		outer.append([])
		inner.append([])
		uv.append([])
		for col in AZ:
			var az := TAU * (col + 0.5) / AZ  # half a column off: no edge on the symmetry plane, where ray tests graze edges
			var t := maxf(_t_at(az) * row / ROWS, 0.015)  # row 0 a small ring: a pole of zero-area triangles lets a ray through
			outer[row].append(_surf(t, az, THICK))
			inner[row].append(_surf(t, az, 0.0))
			uv[row].append(Vector2(float(col) / AZ * 3.0, float(row) / ROWS * 1.5))
	_grid(bronze, outer, uv, false)
	_grid(bronze, inner, uv, true)
	_cap(bronze, outer[0], _surf(0.0, 0.0, THICK), false)
	_cap(bronze, inner[0], _surf(0.0, 0.0, 0.0), true)
	_flange(bronze, outer, inner)
	_knob(bronze)
	var rope := SurfaceTool.new()
	rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rope(rope)
	var liner := SurfaceTool.new()
	liner.begin(Mesh.PRIMITIVE_TRIANGLES)
	_liner(liner)
	var mesh := ArrayMesh.new()
	for pair in [[bronze, _bronze("lus_helmet_bronze", Color(1, 1, 1))], [rope, _bronze("lus_helmet_rope", Color(0.78, 0.74, 0.70))], [liner, _leather()]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, pair[1])
	var node := MeshInstance3D.new()
	node.name = "lus_helmet"
	node.mesh = mesh
	var top := Node3D.new()
	top.name = "lus_helmet_root"
	top.add_child(node)
	node.owner = top
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_scene(top, st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot export the helmet scene")
	err = doc.write_to_filesystem(st, args["out"])
	assert(err == OK, "cannot write " + args["out"])
	var tris := 0
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for s in mesh.get_surface_count():
		tris += mesh.surface_get_array_len(s) / 3
		for p: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			lo = lo.min(p)
			hi = hi.max(p)
	var size := hi - lo
	print("HELMET %s: %d triangles; outside %.1f long x %.1f wide x %.1f high cm; inner axes %.1f x %.1f x %.1f cm; apex %.1f cm over the brow edge"
		% [args["out"], tris, size.z * 100, size.x * 100, size.y * 100, ax.z * 200, ax.x * 200, ax.y * 100, (c.y + ax.y - RIM_FRONT) * 100])
	quit()


## Smallest ellipsoid that holds [verts] LINER inside: centre offsets and axis ratios searched, then scaled to fit.
func _fit(verts: Array) -> void:
	var best := INF
	for oy in range(-6, 9):
		for oz in range(-5, 6):
			for rx in [0.80, 0.84, 0.88, 0.92, 0.96]:
				for ry in [0.95, 1.0, 1.05, 1.10, 1.15, 1.20, 1.25, 1.30]:
					var cc := S.HELMET_CENTER + Vector3(0.0, oy * 0.005, oz * 0.004)
					var shape := Vector3(float(rx), float(ry), 1.0)
					var k := 0.0  # the scale that puts every vertex inside, LINER clear
					for v: Vector3 in verts:
						var d: Vector3 = v - cc
						var r := (d / shape).length()
						k = maxf(k, r + LINER / minf(minf(float(rx), float(ry)), 1.0))
					var vol: float = k * k * k * rx * ry
					# a Montefortino bowl is taller than a half sphere: its top APEX_MIN or more over the brow edge (the
					# smallest enclosing ellipsoid alone sits its equator on the rim, a squat 11 cm cap)
					if cc.y + shape.y * k - RIM_FRONT < APEX_MIN:
						continue
					if vol < best:
						best = vol
						c = cc
						ax = shape * k
	# the true clearance: every vertex's ellipsoidal depth, in metres along the radius
	assert(best < INF, "no ellipsoid holds the head with the apex floor: the fit found nothing")
	var worst := INF
	for v: Vector3 in verts:
		var d: Vector3 = v - c
		var r := (d / ax).length()
		worst = minf(worst, d.length() * (1.0 / r - 1.0))
	print("FIT centre %s axes %s; nearest head or hair vertex %.1f mm inside the inner face" % [c, ax, worst * 1000.0])
	assert(worst >= LINER - 0.0005, "a head or hair vertex is closer to the inner face than the liner")


## Point on the bowl at parameter t (0 apex .. _t_at(az) rim) and azimuth az, [out] metres outside the inner face.
func _surf(t: float, az: float, out: float) -> Vector3:
	var d := Vector3(sin(t) * sin(az), cos(t), sin(t) * cos(az))
	var p := c + d * ax
	var n := (d / ax).normalized()  # ellipsoid normal (gradient)
	return p + n * out


## Parameter where the bowl's inner face comes down to the rim height at an azimuth.
func _t_at(az: float) -> float:
	var lo := 0.0
	var hi := PI
	for i in 40:
		var m := (lo + hi) * 0.5
		if _surf(m, az, 0.0).y > _rim(az):
			lo = m
		else:
			hi = m
	return lo


func _rim(az: float) -> float:
	var b := (RIM_FRONT - RIM_BACK) / 2.0
	var a := ((RIM_FRONT + RIM_BACK) / 2.0 + RIM_SIDE) / 2.0
	var cc := ((RIM_FRONT + RIM_BACK) / 2.0 - RIM_SIDE) / 2.0
	return a + b * cos(az) + cc * cos(2.0 * az)


## The rope moulding: a band ROPE_H high on the rim, standing out ROPE_OUT, with TWISTS slanted strands.
func _rope(st: SurfaceTool) -> void:
	var levels := 9
	var grid := []
	var uv := []
	for k in levels:
		grid.append([])
		uv.append([])
	for col in RIM_AZ:
		var az := TAU * (col + 0.5) / RIM_AZ
		var t1 := _t_at(az)
		for k in levels:
			var h := float(k) / (levels - 1)  # 0 rim edge .. 1 top of the band
			var y := _rim(az) + h * ROPE_H
			var t := t1
			for i in 30:  # parameter at height y on this azimuth
				var p := _surf(t, az, THICK)
				t -= (y - p.y) / maxf(0.02, sin(t) * ax.y) * 0.8
			var bulge := sin(PI * h)  # round cross-section
			var strand := 0.6 + 0.4 * absf(sin(PI * (TWISTS * col / float(RIM_AZ) + h * 1.0)))  # slanted twists
			var out := THICK + ROPE_OUT * bulge * strand
			if k == 0:
				out = 0.0  # down to the inner face: the rim's turned edge
			grid[k].append(_surf(t, az, out))
			uv[k].append(Vector2(float(col) / RIM_AZ * 20.0, h))
	_grid(st, grid, uv, false)


## Neck flange: from the rim at the back, FLANGE out and FLANGE_DROP down, fading to nothing FLANGE_SPAN to the sides.
func _flange(st: SurfaceTool, outer: Array, inner: Array) -> void:
	var top := []
	var bot := []
	var edge_t := []
	var edge_b := []
	var uv := [[], [], [], []]
	for col in AZ:
		var az := TAU * (col + 0.5) / AZ  # half a column off: no edge on the symmetry plane, where ray tests graze edges
		var off := absf(wrapf(az - PI, -PI, PI))
		var w := 0.0 if off > FLANGE_SPAN else pow(cos(off / FLANGE_SPAN * PI * 0.5), 1.5)
		var o: Vector3 = outer[ROWS][col]
		var i: Vector3 = inner[ROWS][col]
		var radial := Vector3(o.x - c.x, 0.0, o.z - c.z).normalized()
		var reach := radial * FLANGE * w + Vector3.DOWN * FLANGE_DROP * w
		top.append(o)
		bot.append(i)
		edge_t.append(o + reach + Vector3.UP * 0.0005)
		edge_b.append(i + reach - Vector3.UP * 0.0005 + radial * 0.0)
		for k in 4:
			uv[k].append(Vector2(float(col) / AZ * 3.0, 1.5 + k * 0.02))
	_grid(st, [top, edge_t, edge_b, bot], uv, false)


## Cast button knob at the apex: a turned profile (radius, height) in metres.
func _knob(st: SurfaceTool) -> void:
	# a stubby cast button about 2 cm across and 2.5 cm tall on a collar, legible at game distance (V1.3-A: 1.5 x 2 cm)
	var prof := [[0.0125, -0.002], [0.011, 0.002], [0.0078, 0.005], [0.0072, 0.008], [0.0095, 0.012], [0.0102, 0.017], [0.0096, 0.021], [0.0072, 0.024], [0.0042, 0.0255]]
	var base := _surf(0.0, 0.0, THICK)
	var grid := []
	var uv := []
	for p in prof:
		var ring := []
		var ru := []
		for col in 32:
			var az := TAU * col / 32.0
			ring.append(base + Vector3(sin(az) * p[0], p[1], cos(az) * p[0]))
			ru.append(Vector2(col / 32.0, p[1] * 20.0))
		grid.append(ring)
		uv.append(ru)
	_grid(st, grid, uv, false)
	_cap(st, grid[grid.size() - 1], base + Vector3(0.0, 0.0262, 0.0), true)  # no zero-radius ring (degenerate triangles)


## Leather liner edge: a strip 1 cm up the inner face from the rim, 1.5 mm in from it.
func _liner(st: SurfaceTool) -> void:
	var grid := [[], []]
	var uv := [[], []]
	for col in AZ:
		var az := TAU * (col + 0.5) / AZ  # half a column off: no edge on the symmetry plane, where ray tests graze edges
		var t1 := _t_at(az)
		var t0 := t1
		for i in 30:
			t0 -= (_rim(az) + 0.010 - _surf(t0, az, 0.0).y) / maxf(0.02, sin(t0) * ax.y) * 0.8
		grid[0].append(_surf(t1 + 0.004, az, -0.0015))
		grid[1].append(_surf(t0, az, -0.0015))
		uv[0].append(Vector2(float(col) / AZ * 8.0, 0.0))
		uv[1].append(Vector2(float(col) / AZ * 8.0, 0.2))
	_grid(st, grid, uv, true)


## A fan from [centre] to a closed [ring]; [flip] turns it inward.
func _cap(st: SurfaceTool, ring: Array, centre: Vector3, flip: bool) -> void:
	for col in ring.size():
		var tri := [centre, ring[col], ring[(col + 1) % ring.size()]]
		for k in ([0, 2, 1] if flip else [0, 1, 2]):
			st.set_uv(Vector2(0.5, 0.0))
			st.add_vertex(tri[k])


## A quad grid (rows x columns, columns wrapping) as triangles; [flip] turns the faces inward.
func _grid(st: SurfaceTool, grid: Array, uv: Array, flip: bool) -> void:
	var cols: int = (grid[0] as Array).size()
	for row in grid.size() - 1:
		for col in cols:
			var c2 := (col + 1) % cols
			var q := [[row, col], [row + 1, col], [row + 1, c2], [row, c2]]
			for k in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
				var rc: Array = q[k]
				var u: Vector2 = uv[rc[0]][rc[1]]
				if rc[1] == 0 and col == cols - 1:  # close the seam: one step past the last column
					u.x = uv[rc[0]][cols - 1].x + uv[rc[0]][1].x - uv[rc[0]][0].x
				st.set_uv(u)
				st.add_vertex(grid[rc[0]][rc[1]])


## Bronze in use: warm brown-gold, darker oxidised patches, polished high spots, hammer marks (normal map), scratches;
## no verdigris. Fixed seeds: the same file every build.
func _bronze(name: String, tint: Color) -> StandardMaterial3D:
	var size := 1024
	var hammer := FastNoiseLite.new()
	hammer.seed = 147
	hammer.noise_type = FastNoiseLite.TYPE_CELLULAR
	hammer.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	hammer.frequency = 0.035
	var ox := FastNoiseLite.new()
	ox.seed = 149
	ox.fractal_octaves = 5
	ox.frequency = 0.004
	var fine := FastNoiseLite.new()
	fine.seed = 151
	fine.frequency = 0.08
	var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rough := Image.create(size, size, false, Image.FORMAT_RGB8)
	var height := PackedFloat32Array()
	height.resize(size * size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 152
	var scratch := PackedFloat32Array()
	scratch.resize(size * size)
	for s in 120:  # fine scratches: short straight lines
		var p := Vector2(rng.randf() * size, rng.randf() * size)
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var n := rng.randi_range(20, 90)
		for k in n:
			var q := p + dir * k
			var idx := (int(q.y) % size + size) % size * size + (int(q.x) % size + size) % size
			scratch[idx] = 1.0
	for y in size:
		for x in size:
			var h := hammer.get_noise_2d(x, y) * 0.5 + 0.5
			var o := clampf(ox.get_noise_2d(x, y) * 0.9 + 0.5, 0.0, 1.0)
			var f := fine.get_noise_2d(x, y) * 0.5 + 0.5
			height[y * size + x] = h * 0.9 + f * 0.1 - scratch[y * size + x] * 0.25
			# worn campaign bronze: dark, oxidised brown with a dull green-brown patina gathered in the hammer dents (V1.3-A
			# read as polished gold in the art-director review)
			var base := Color(0.50, 0.35, 0.18).lerp(Color(0.27, 0.18, 0.09), o * 0.8)
			base = base.lerp(Color(0.26, 0.27, 0.17), o * o * 0.45 * (1.0 - h))
			base = base.lerp(Color(0.66, 0.50, 0.29), (1.0 - o) * 0.18 * h)
			base = base.lightened(scratch[y * size + x] * 0.18)
			albedo.set_pixel(x, y, Color(base.r * tint.r, base.g * tint.g, base.b * tint.b))
			var r := 0.42 + 0.30 * o + 0.06 * f - scratch[y * size + x] * 0.12
			rough.set_pixel(x, y, Color(1.0, r, 0.85 - 0.25 * o * o))  # glTF: roughness G, metallic B
	var normal := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var dx: float = height[y * size + (x + 1) % size] - height[y * size + (x - 1 + size) % size]
			var dy: float = height[((y + 1) % size) * size + x] - height[((y - 1 + size) % size) * size + x]
			var n := Vector3(-dx * 2.2, -dy * 2.2, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_texture = ImageTexture.create_from_image(albedo)
	m.metallic = 1.0
	m.roughness = 1.0
	m.metallic_texture = ImageTexture.create_from_image(rough)
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.roughness_texture = ImageTexture.create_from_image(rough)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(normal)
	return m


func _leather() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "lus_helmet_liner"
	m.albedo_color = Color(0.24, 0.15, 0.09)
	m.roughness = 0.8
	return m


## Model-space rest positions of the vertices skinned to the Head bone (any weight). From build_helmet.gd (V1.2).
func _head_vertices(path: String) -> Array:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot read " + path)
	var model := doc.generate_scene(st)
	root.add_child(model)
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := b.size() / v.size()
	var head := sk.find_bone("mixamorig_Head")
	var bind := []
	for j in mi.skin.get_bind_count():
		bind.append(sk.find_bone(mi.skin.get_bind_name(j)) if mi.skin.get_bind_name(j) != "" else mi.skin.get_bind_bone(j))
	var out := []
	for i in v.size():
		for k in n:
			if w[i * n + k] > 0.0 and bind[b[i * n + k]] == head:
				out.append(mi.transform * v[i])
				break
	model.queue_free()
	return out
