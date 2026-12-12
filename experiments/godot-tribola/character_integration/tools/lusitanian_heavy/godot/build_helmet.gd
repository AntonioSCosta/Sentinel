extends SceneTree
## Lusitanian Heavy V1.2 helmet: a close leather-and-sinew cap (Strabo III, 3, 6: most Lusitanians wear sinew helmets),
## shaped on the V1 character's own head so it sits on the skull without gaps or penetration. No Meshy credits.
##
## The shape is measured from HELMET_CENTER (sockets.gd) in model space at the T-pose rest: for every direction of a
## 96 x 30 grid over the crown, the farthest head vertex in a 14° cone sets the inner surface (+ CLEAR), the shell is
## THICK, the rim runs above the brows, over the ears and lower at the nape (RIM_*), with a raised rim band and two
## crossed sinew bands over the crown, their own strips in a darker material. Leather albedo and a grain normal map are generated (FastNoiseLite, fixed seed).
## Written as a GLB in model space: attach it to the Head bone with sockets.gd helmet() (identity model transform).
##
## usage: godot --headless --path <this folder> -s build_helmet.gd -- --glb <V1 or V1.x character.glb> --out <helmet.glb>

const S := preload("sockets.gd")
const AZ := 96  # columns around (6 mm apart at the crown's edge: the bands need several)
const ROWS := 30  # rows from the crown to the rim
const CONE := 10.0  # degrees: head vertices that set one direction's radius
const CLEAR := 0.006  # m between the farthest head vertex and the inner surface
const THICK := 0.005  # m shell
const RIM_FRONT := 1.668  # m, rim height above the brows
const RIM_SIDE := 1.652  # over the ears
const RIM_BACK := 1.585  # at the nape
const BAND := 0.022  # m, rim band height
const RAISE := 0.004  # m, rim band and sinew bands stand out of the shell
const SINEW_W := 0.012  # m, half-width of a sinew band


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	var verts := _head_vertices(args["glb"])
	var c := S.HELMET_CENTER
	var dirs := []  # unit directions of the head vertices from the centre
	var dist := []
	for v: Vector3 in verts:
		# only the skull above the rim shapes the shell: the neck and shoulder vertices that carry some Head weight
		# would flare the rim out (first build)
		if v.y < _rim(atan2(v.x - c.x, v.z - c.z)) - 0.012:
			continue
		dirs.append((v - c).normalized())
		dist.append((v - c).length())
	# radius per grid direction: farthest head vertex in the cone, gaps filled from neighbours, then smoothed
	var polar_max := deg_to_rad(125.0)
	var r := []
	for row in ROWS + 1:
		var line := []
		for col in AZ:
			var d := _dir(float(row) / ROWS * polar_max, TAU * col / AZ)
			var best := 0.0
			for k in dirs.size():
				if d.angle_to(dirs[k]) < deg_to_rad(CONE):
					best = maxf(best, dist[k])
			line.append(best)
		r.append(line)
	r = _fill(r)
	r = _dilate(r)
	r = _smooth(r, 2)
	_r = r
	_polar_max = polar_max
	# shell: per column, rows spread from the crown down to the polar angle where it meets the rim height
	var inner := []
	var outer := []
	var uv := []
	for row in ROWS + 1:
		inner.append([])
		outer.append([])
		uv.append([])
	for col in AZ:
		var az := TAU * col / AZ
		var edge := _edge(az)
		for row in ROWS + 1:
			var d := _dir(edge * row / ROWS, az)
			inner[row].append(_shell(d, -THICK))
			outer[row].append(_shell(d, 0.0))
			uv[row].append(Vector2(4.0 * col / AZ, 2.0 * row / ROWS))  # the grain repeats 4 x 2 times
	var leather := SurfaceTool.new()
	leather.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grid(leather, outer, uv, false)
	_grid(leather, inner, uv, true)
	# sinew: two crossed bands over the crown and the rim band, their own raised strips (a darker material: vertex
	# colours are dropped by some glTF loaders, Godot's runtime one among them)
	var sinew := SurfaceTool.new()
	sinew.begin(Mesh.PRIMITIVE_TRIANGLES)
	for normal in [Vector3.RIGHT, Vector3.BACK]:
		_band(sinew, normal)
	_rim_band(sinew, inner)
	var mesh := ArrayMesh.new()
	for pair in [[leather, _material(Color(1, 1, 1), 0.72, "lus_helmet_leather")], [sinew, _material(Color(0.5, 0.4, 0.31), 0.6, "lus_helmet_sinew")]]:
		var s: SurfaceTool = pair[0]
		s.generate_normals()
		s.generate_tangents()
		s.commit(mesh)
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
	assert(doc.append_from_scene(top, st) == OK)
	assert(doc.write_to_filesystem(st, args["out"]) == OK)
	var tris := 0
	for s in mesh.get_surface_count():
		tris += mesh.surface_get_array_len(s) / 3
	var rims := []
	for col in AZ:
		rims.append((outer[ROWS][col] as Vector3).y)
	print("HELMET %s: %d triangles, crown %.3f m above the centre, rim %.3f..%.3f m" % [args["out"], tris, (outer[0][0] as Vector3).y - c.y, rims.min(), rims.max()])
	quit()


var _r := []
var _polar_max := 0.0


## Inner radius toward a direction (bilinear over the grid) + CLEAR: the head's farthest vertex there plus the gap.
func _inner_r(d: Vector3) -> float:
	var rowf := acos(clampf(d.y, -1.0, 1.0)) / _polar_max * ROWS
	var colf := fposmod(atan2(d.x, d.z), TAU) / TAU * AZ
	var i := clampi(int(floor(rowf)), 0, ROWS - 1)
	var j := int(floor(colf)) % AZ
	var tr := clampf(rowf - i, 0.0, 1.0)
	var tc: float = colf - floor(colf)
	var a := lerpf(_r[i][j], _r[i][(j + 1) % AZ], tc)
	var b := lerpf(_r[i + 1][j], _r[i + 1][(j + 1) % AZ], tc)
	return lerpf(a, b, tr) + CLEAR


## Point on the shell's outer face toward [d], [extra] metres further out (negative: into the shell).
func _shell(d: Vector3, extra: float) -> Vector3:
	return S.HELMET_CENTER + d * (_inner_r(d) + THICK + extra)


## Polar angle where the outer face comes down to [y] at an azimuth.
func _polar_at(az: float, y: float) -> float:
	for s in 800:
		var p := _polar_max * s / 799.0
		if _shell(_dir(p, az), 0.0).y < y:
			return p
	return _polar_max


func _edge(az: float) -> float:
	return _polar_at(az, _rim(az))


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
				if rc[1] == 0 and col == cols - 1:  # close the seam at the back: one step past the last column
					u.x = uv[rc[0]][cols - 1].x + uv[rc[0]][1].x - uv[rc[0]][0].x
				st.set_uv(u)
				st.add_vertex(grid[rc[0]][rc[1]])


## One sinew band over the crown, in the plane through the centre square to [normal], from rim to rim: a rounded
## ridge RAISE high in the middle, its edges back down on the shell.
func _band(st: SurfaceTool, normal: Vector3) -> void:
	var along := Vector3.BACK if normal == Vector3.RIGHT else Vector3.RIGHT
	var pts := []
	for k in 161:
		var t := lerpf(-PI * 0.75, PI * 0.75, k / 160.0)
		var d := (Vector3.UP * cos(t) + along * sin(t)).normalized()
		var p := _shell(d, 0.0)
		if p.y < _rim(atan2(d.x, d.z)) + BAND * 0.5:  # ends under the rim band
			continue
		var row := []
		for s in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var off: Vector3 = (d + normal * (s * SINEW_W / _inner_r(d))).normalized()
			row.append(_shell(off, RAISE * (1.0 - s * s * 0.75)))
		pts.append(row)
	for k in pts.size() - 1:
		for s in 4:
			var q := [pts[k][s], pts[k + 1][s], pts[k + 1][s + 1], pts[k][s + 1]]
			for i in [0, 2, 1, 0, 3, 2]:
				st.set_uv(Vector2(k * 0.08, s * 0.25))
				st.add_vertex(q[i])


## The rim band: a strip BAND high round the rim, RAISE proud of the shell, closed below by a lip to the inner face.
func _rim_band(st: SurfaceTool, inner: Array) -> void:
	var rows := [[], [], [], []]  # inner rim, band bottom, band top, back on the shell
	var uv := [[], [], [], []]
	for col in AZ:
		var az := TAU * col / AZ
		var low := _dir(_edge(az), az)
		var high := _dir(_polar_at(az, _rim(az) + BAND), az)
		rows[0].append(inner[ROWS][col])
		rows[1].append(_shell(low, RAISE))
		rows[2].append(_shell(high, RAISE))
		rows[3].append(_shell(_dir(_polar_at(az, _rim(az) + BAND + 0.004), az), 0.0))
		for k in 4:
			uv[k].append(Vector2(8.0 * col / AZ, k * 0.1))
	_grid(st, [rows[3], rows[2], rows[1], rows[0]], [uv[3], uv[2], uv[1], uv[0]], false)


## Model-space rest positions of the vertices skinned to the Head bone (any weight).
func _head_vertices(path: String) -> Array:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	assert(doc.append_from_file(path, st) == OK, "cannot read " + path)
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


## Direction from the centre: polar angle from straight up, azimuth from +Z (forward) toward +X (the character's left).
func _dir(polar: float, az: float) -> Vector3:
	return Vector3(sin(polar) * sin(az), cos(polar), sin(polar) * cos(az))


## Rim height at an azimuth: RIM_FRONT ahead, RIM_SIDE at the sides, RIM_BACK behind (a + b cos + c cos 2).
func _rim(az: float) -> float:
	var b := (RIM_FRONT - RIM_BACK) / 2.0
	var a := ((RIM_FRONT + RIM_BACK) / 2.0 + RIM_SIDE) / 2.0
	var c := ((RIM_FRONT + RIM_BACK) / 2.0 - RIM_SIDE) / 2.0
	return a + b * cos(az) + c * cos(2.0 * az)


## Directions with no head vertex take their neighbours' mean, until none is left (the crown below the hair line).
func _fill(r: Array) -> Array:
	for pass_ in 200:
		var empty := 0
		var next := r.duplicate(true)
		for row in ROWS + 1:
			for col in AZ:
				if r[row][col] > 0.0:
					continue
				var sum := 0.0
				var n := 0
				for d in [[0, 1], [0, -1], [1, 0], [-1, 0]]:
					var rr: int = row + d[0]
					if rr < 0 or rr > ROWS:
						continue
					var v: float = r[rr][(col + d[1] + AZ) % AZ]
					if v > 0.0:
						sum += v
						n += 1
				if n:
					next[row][col] = sum / n
				else:
					empty += 1
		r = next
		if empty == 0:
			break
	return r


## Each direction takes its 3 x 3 neighbourhood's largest radius: no dip between sparse vertices can cut into the head.
func _dilate(r: Array) -> Array:
	var next := r.duplicate(true)
	for row in ROWS + 1:
		for col in AZ:
			var m := 0.0
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					var rr: int = clampi(row + dr, 0, ROWS)
					m = maxf(m, r[rr][(col + dc + AZ) % AZ])
			next[row][col] = m
	return next


## Neighbour smoothing that never lowers a radius (the shell only grows outward from the dilated hull).
func _smooth(r: Array, passes: int) -> Array:
	for p in passes:
		var next := r.duplicate(true)
		for row in ROWS + 1:
			for col in AZ:
				var s := 0.0
				for d in [[0, 1], [0, -1], [1, 0], [-1, 0]]:
					s += r[clampi(row + d[0], 0, ROWS)][(col + d[1] + AZ) % AZ]
				next[row][col] = maxf(r[row][col], (s + 4.0 * r[row][col]) / 8.0)
		r = next
	return r


## Leather: brown albedo with grain and darker wear (times [tint]), a grain normal map.
func _material(tint: Color, rough: float, name: String) -> StandardMaterial3D:
	var grain := FastNoiseLite.new()
	grain.seed = 147
	grain.noise_type = FastNoiseLite.TYPE_CELLULAR
	grain.frequency = 0.09
	var wear := FastNoiseLite.new()
	wear.seed = 150
	wear.frequency = 0.012
	var size := 512
	var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
	var height := []
	for y in size:
		for x in size:
			var g := grain.get_noise_2d(x, y) * 0.5 + 0.5
			var w := wear.get_noise_2d(x, y) * 0.5 + 0.5
			height.append(g)
			var base := Color(0.40, 0.27, 0.16).lerp(Color(0.26, 0.17, 0.10), w * 0.7)
			albedo.set_pixel(x, y, base.darkened(0.12 * g))
	var normal := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var dx: float = height[y * size + (x + 1) % size] - height[y * size + (x - 1 + size) % size]
			var dy: float = height[((y + 1) % size) * size + x] - height[((y - 1 + size) % size) * size + x]
			var n := Vector3(-dx * 1.5, -dy * 1.5, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_texture = ImageTexture.create_from_image(albedo)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(normal)
	m.roughness = rough
	m.metallic = 0.0
	return m
