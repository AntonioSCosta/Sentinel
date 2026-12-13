extends SceneTree
## Lusitanian Heavy V1.4 disc cuirass: a bronze breast disc and a back disc of the Iberian "discos-coraza" family (the
## Greek kardiophylax of Polybius 6.23.14 is the Roman counterpart), held by leather straps over the shoulders and round
## the flanks. Iberian finds and sculpture run from the 6th to the 3rd c. BC (Graells i Fabregat, Discos-coraza de la
## península ibérica, JbRGZM 2012; the Aguilar de Anguita pectoral; the Porcuna warriors): in 147 BC such a piece would
## be old, an heirloom; Strabo III, 3, 6 gives the Lusitanian elite mail. Optional kit, as the user asked; see
## LUSITANIAN-HEAVY-V1.4.md for the sources and the caveat.
##
## Shape: each disc is a shallow raised dome (21 cm, 1.4 cm deep) with three repoussé ribs, a small central boss and a
## rolled rim, placed on the chest's (back's) own mean plane so its inner face clears every torso vertex inside its
## footprint by LINER. Straps are bands laid over the body by angular sweeps (the body's outermost vertex per 2° bin,
## plus LINER). Built in model space at the T-pose rest and worn rigid on Spine2 (identity transform in model space), like
## the helmet on the Head. Writes <out>.json beside the GLB: the discs and strap centrelines validate.gd measures
## the torso against (an analytic proxy: a mesh query per vertex per frame is too slow in GDScript).
##
## The fit takes the body as it moves, not only at rest: with --anim (the cooked character), every trunk vertex of every
## clip at 15 fps, brought back to the Spine2 rest frame where the armour is worn rigid, joins the rest positions; the
## discs then sit out of the way of the belly and chest as they bend and breathe (the V1 idle rounds the back: the belly
## came 2.3 cm through a disc fitted at rest).
##
## usage: godot --headless --path <this folder> -s build_armor_v14.gd -- --glb <V1 character.glb> [--anim <cooked.glb>]
##        --out <armor.glb>

const ArmorProxy := preload("armor_proxy.gd")
const R := 0.105  # m, disc radius (Iberian discs about 15-25 cm across)
const DOME := 0.014  # m, dome depth at the centre
const THICK := 0.0016  # m, bronze sheet
const LINER := 0.006  # m between the outermost torso vertex and the inner face (the tunic under it)
const RINGS := 36
const SEG := 96
const STRAP_HW := 0.016  # m, strap half width (3.2 cm leather)
const STRAP_T := 0.003  # m, strap thickness
const FRONT_Y := 1.33  # m, breast disc centre height (on the pectorals; Spine2 is at 1.353)
const BACK_Y := 1.33  # m, back disc centre height (between the shoulder blades)

var torso := PackedVector3Array()  # rest positions of vertices on Hips/Spine*/Neck/Shoulder bones
var body := PackedVector3Array()  # torso plus, with --anim, the same vertices through every clip (Spine2 rest frame)
var proxy := {"liner": LINER, "discs": [], "straps": []}


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	torso = _torso_vertices(args["glb"], false)
	assert(torso.size() > 1000, "torso vertices not found")
	body = torso.duplicate()
	if args.has("anim"):
		body.append_array(_torso_vertices(args["anim"], true))
	var bronze := SurfaceTool.new()
	bronze.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leather := SurfaceTool.new()
	leather.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front := _disc(bronze, Vector3(0.0, FRONT_Y, 0.0), Vector3.BACK)
	var back := _disc(bronze, Vector3(0.0, BACK_Y, 0.0), Vector3.FORWARD)
	for sx in [1.0, -1.0]:
		# over the shoulder, near the neck: from the breast disc's upper rim to the back disc's
		var fa: Vector3 = front["frame"].basis * _rim_dir(sx, 62.0) * (R - 0.012) + front["frame"].origin
		var ba: Vector3 = back["frame"].basis * _rim_dir(-sx, 62.0) * (R - 0.012) + back["frame"].origin
		_strap(leather, fa, ba, Vector3(sx * 0.09, 1.30, -0.015), Vector3.UP)
		# round the flank, under the arm: from the breast disc's side to the back disc's side
		var fs: Vector3 = front["frame"].basis * _rim_dir(sx, -20.0) * (R - 0.012) + front["frame"].origin
		var bs: Vector3 = back["frame"].basis * _rim_dir(-sx, -20.0) * (R - 0.012) + back["frame"].origin
		_strap(leather, fs, bs, Vector3(0.0, (fs.y + bs.y) * 0.5, -0.02), Vector3(sx, 0.0, 0.0))  # level round the ribs
	var mesh := ArrayMesh.new()
	for pair in [[bronze, _bronze("lus_armor_bronze")], [leather, _leather()]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, pair[1])
	var node := MeshInstance3D.new()
	node.name = "lus_armor"
	node.mesh = mesh
	var top := Node3D.new()
	top.name = "lus_armor_root"
	top.add_child(node)
	node.owner = top
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_scene(top, st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot export the armour scene")
	err = doc.write_to_filesystem(st, args["out"])
	assert(err == OK, "cannot write " + args["out"])
	var f := FileAccess.open(args["out"] + ".json", FileAccess.WRITE)
	assert(f != null, "cannot write the proxy")
	f.store_string(JSON.stringify(proxy))
	var tris := 0
	for s in mesh.get_surface_count():
		tris += mesh.surface_get_array_len(s) / 3
	print("ARMOR %s: %d triangles; breast disc at %s (normal %s), back disc at %s; worst torso clearance %.4f m"
		% [args["out"], tris, front["frame"].origin, front["frame"].basis.z, back["frame"].origin, _self_check()])
	quit()


## Direction on a disc's rim at [deg] above its horizontal, toward [sx] (+1 the wearer's left = +X) in the disc's frame.
func _rim_dir(sx: float, deg: float) -> Vector3:
	return Vector3(sx * cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0.0)


## Dome height of the inner face over the rim plane at radius r (m): a shallow cap with three ribs and a boss.
func _profile(r: float) -> float:
	var u := clampf(r / R, 0.0, 1.0)
	var h := DOME * (1.0 - u * u)
	for rib in [0.38, 0.62, 0.84]:
		h += 0.0016 * exp(-pow((u - rib) / 0.025, 2.0))
	h += 0.006 * exp(-pow(u / 0.09, 2.0))  # boss
	h -= 0.002 * smoothstep(0.93, 1.0, u)  # rolled rim turns down
	return h


## A disc on the torso: centre height [c].y, facing roughly [facing]. Its plane is the mean plane of the torso surface
## under it, then it moves out until the inner face clears every vertex in its footprint by LINER. Returns its frame.
func _disc(st: SurfaceTool, c: Vector3, facing: Vector3) -> Dictionary:
	# the surface under it: the outermost vertex along [facing] in small columns over the footprint
	var pts := []
	var cols := {}
	for v in torso:
		var d := Vector2(v.x - c.x, v.y - c.y)
		if d.length() > R * 1.15 or (v - c).dot(facing) < 0.0:
			continue
		var key := Vector2i(int(floor(d.x / 0.01)), int(floor(d.y / 0.01)))
		if not cols.has(key) or (cols[key] as Vector3).dot(facing) < v.dot(facing):
			cols[key] = v
	for k in cols:
		pts.append(cols[k])
	assert(pts.size() > 50, "no torso surface under the disc")
	var mean := Vector3.ZERO
	for p: Vector3 in pts:
		mean += p / pts.size()
	# plane normal: least squares on depth (z along facing) over x, y
	var sxx := 0.0
	var sxy := 0.0
	var syy := 0.0
	var sxz := 0.0
	var syz := 0.0
	for p: Vector3 in pts:
		var q := p - mean
		var z := q.dot(facing)
		sxx += q.x * q.x
		sxy += q.x * q.y
		syy += q.y * q.y
		sxz += q.x * z
		syz += q.y * z
	var det := sxx * syy - sxy * sxy
	var gx := (sxz * syy - syz * sxy) / det
	var gy := (syz * sxx - sxz * sxy) / det
	var n := (facing - Vector3(gx, gy, 0.0) * facing.z).normalized()  # facing is +-Z: depth grows along it
	var up := (Vector3.UP - n * n.dot(Vector3.UP)).normalized()
	var basis := Basis(up.cross(n).normalized(), up, n)
	var origin := Vector3(c.x, c.y, mean.z)
	# out until the inner face clears the footprint by LINER
	var push := -INF
	var inv := Transform3D(basis, origin).affine_inverse()
	for v in body:
		var q: Vector3 = inv * v
		var r := Vector2(q.x, q.y).length()
		if r <= R + 0.004 and q.z > -0.2:
			push = maxf(push, q.z + LINER - _profile(minf(r, R)))
	origin += n * push
	var frame := Transform3D(basis, origin)
	_disc_mesh(st, frame)
	proxy["discs"].append({"origin": [origin.x, origin.y, origin.z], "x": [basis.x.x, basis.x.y, basis.x.z],
		"y": [basis.y.x, basis.y.y, basis.y.z], "z": [n.x, n.y, n.z], "r": R, "dome": DOME})
	return {"frame": frame}


func _disc_mesh(st: SurfaceTool, f: Transform3D) -> void:
	var outer := []
	var inner := []
	for i in RINGS + 1:
		var r := R * maxf(float(i) / RINGS, 0.01)
		outer.append([])
		inner.append([])
		for j in SEG:
			var a := TAU * (j + 0.5) / SEG
			var h := _profile(r)
			outer[i].append(f * Vector3(cos(a) * r, sin(a) * r, h + THICK))
			inner[i].append(f * Vector3(cos(a) * r, sin(a) * r, h))
	_grid(st, outer, false, Vector2(0.5, 0.5), f)
	_grid(st, inner, true, Vector2(0.5, 0.5), f)
	# rolled rim: a short band joining the two faces
	for j in SEG:
		var j2 := (j + 1) % SEG
		_quad(st, outer[RINGS][j], outer[RINGS][j2], inner[RINGS][j2], inner[RINGS][j], f)


func _grid(st: SurfaceTool, g: Array, flip: bool, _c: Vector2, f: Transform3D) -> void:
	for i in g.size() - 1:
		for j in SEG:
			var j2 := (j + 1) % SEG
			if flip:
				_quad(st, g[i][j], g[i + 1][j], g[i + 1][j2], g[i][j2], f)
			else:
				_quad(st, g[i][j], g[i][j2], g[i + 1][j2], g[i + 1][j], f)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, f: Transform3D) -> void:
	var inv := f.affine_inverse()
	for p: Vector3 in [a, b, c, a, c, d]:
		var q: Vector3 = inv * p
		st.set_uv(Vector2(q.x, q.y) / (2.0 * R) + Vector2(0.5, 0.5))
		st.add_vertex(p)


## A strap from [from] to [to] laid over the body: swept about [centre] in the plane through the three points, the
## radius at each step the body's outermost vertex near the plane in that direction plus LINER, or the straight line
## between the ends where that lies further out (off the discs' rims onto the body). The sweep goes the short way, through [via] (up over the shoulder, out round the flank).
func _strap(st: SurfaceTool, from: Vector3, to: Vector3, centre: Vector3, via: Vector3) -> void:
	var u := (from - centre).normalized()
	var n := u.cross(to - centre).normalized()
	if n.cross(u).dot(via) < 0.0:
		n = -n
	var v := n.cross(u).normalized()
	var end := atan2((to - centre).dot(v), (to - centre).dot(u))
	if end < 0.0:
		end += TAU
	var steps := maxi(24, int(end / deg_to_rad(2.0)))
	var reach := []
	var a := Vector2((from - centre).dot(u), (from - centre).dot(v))
	var b := Vector2((to - centre).dot(u), (to - centre).dot(v))
	for k in steps + 1:  # the chord's radius along each step's direction
		var d := Vector2(cos(end * k / steps), sin(end * k / steps))
		var den := (b - a).cross(d)
		var sc := clampf(-a.cross(d) / den, 0.0, 1.0) if absf(den) > 1e-6 else 0.0
		reach.append(maxf((a + (b - a) * sc).dot(d), 0.0))
	for p in body:
		var q := p - centre
		var off := q.dot(n)
		if absf(off) > STRAP_HW + 0.012:
			continue
		var ang := atan2(q.dot(v), q.dot(u))
		if ang < 0.0:
			ang += TAU
		if ang > end:
			continue
		var k := int(round(ang / end * steps))
		var rr := Vector2(q.dot(u), q.dot(v)).length() + LINER
		for kk in range(maxi(0, k - 1), mini(steps, k + 1) + 1):
			reach[kk] = maxf(reach[kk], rr)
	var line := []
	for k in steps + 1:
		var ang := end * k / steps
		var dir := u * cos(ang) + v * sin(ang)
		line.append([centre + dir * float(reach[k]), dir])
	proxy["straps"].append({"hw": STRAP_HW, "c": [centre.x, centre.y, centre.z], "u": [u.x, u.y, u.z], "v": [v.x, v.y, v.z],
		"n": [n.x, n.y, n.z], "end": end, "reach": reach})
	for k in steps:
		var a0: Vector3 = line[k][0]
		var a1: Vector3 = line[k + 1][0]
		var d0: Vector3 = line[k][1]
		var d1: Vector3 = line[k + 1][1]
		var corners := [a0 - n * STRAP_HW, a0 + n * STRAP_HW, a1 + n * STRAP_HW, a1 - n * STRAP_HW]
		var outs := [corners[0] + d0 * STRAP_T, corners[1] + d0 * STRAP_T, corners[2] + d1 * STRAP_T, corners[3] + d1 * STRAP_T]
		for tri in [[outs[0], outs[1], outs[2]], [outs[0], outs[2], outs[3]], [corners[0], corners[2], corners[1]], [corners[0], corners[3], corners[2]],
				[corners[0], corners[1], outs[1]], [corners[0], outs[1], outs[0]], [corners[3], outs[2], corners[2]], [corners[3], outs[3], outs[2]]]:
			for i in 3:
				st.set_uv(Vector2(float(k) / steps * 6.0, float(i % 2)))
				st.add_vertex(tri[i])


## Rest-pose torso clearance from the proxy (m, > 0 = clear): the builder's own check of what validate.gd tests per frame.
func _self_check() -> float:
	var worst := INF
	for v in body:
		worst = minf(worst, ArmorProxy.clearance(proxy, v))
	if OS.has_environment("DEBUG_ARMOR"):  # per part: its worst vertex
		var parts := []
		for d in proxy["discs"]:
			parts.append({"discs": [d], "straps": []})
		for st in proxy["straps"]:
			parts.append({"discs": [], "straps": [st]})
		for i in parts.size():
			var w := INF
			var at := Vector3.ZERO
			for v in body:
				var c := ArmorProxy.clearance(parts[i], v)
				if c < w:
					w = c
					at = v
			print("PART %d worst %.4f at %s" % [i, w, at])
	return worst


func _bronze(name: String) -> StandardMaterial3D:
	var size := 512
	var noise := FastNoiseLite.new()
	noise.seed = 1471
	noise.fractal_octaves = 5
	noise.frequency = 0.006
	var hammer := FastNoiseLite.new()
	hammer.seed = 1472
	hammer.noise_type = FastNoiseLite.TYPE_CELLULAR
	hammer.frequency = 0.05
	var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rough := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var o := clampf(noise.get_noise_2d(x, y) * 0.9 + 0.5, 0.0, 1.0)
			var h := hammer.get_noise_2d(x, y) * 0.5 + 0.5
			# the helmet's worn campaign bronze: oxidised brown, green-brown patina in the dents
			var base := Color(0.50, 0.35, 0.18).lerp(Color(0.27, 0.18, 0.09), o * 0.8)
			base = base.lerp(Color(0.26, 0.27, 0.17), o * o * 0.45 * (1.0 - h))
			base = base.lerp(Color(0.66, 0.50, 0.29), (1.0 - o) * 0.18 * h)
			albedo.set_pixel(x, y, base)
			rough.set_pixel(x, y, Color(1.0, 0.42 + 0.30 * o, 0.85 - 0.25 * o * o))  # glTF: roughness G, metallic B
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_texture = ImageTexture.create_from_image(albedo)
	m.metallic = 1.0
	m.roughness = 1.0
	m.metallic_texture = ImageTexture.create_from_image(rough)
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.roughness_texture = ImageTexture.create_from_image(rough)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	return m


func _leather() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "lus_armor_strap"
	m.albedo_color = Color(0.28, 0.17, 0.10)
	m.roughness = 0.85
	return m


## The vertices weighted mostly (≥ 0.5) on the trunk bones: Hips, Spine, Spine1, Spine2, Neck and both Shoulders (the
## clavicles carry the top of the shoulders, where the straps lie). [moving] false: their rest positions; true: their
## skinned positions through every clip of the file at 15 fps, in the Spine2 rest frame.
func _torso_vertices(path: String, moving: bool) -> PackedVector3Array:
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
	var want := []
	for bone in ArmorProxy.TORSO:
		want.append(sk.find_bone("mixamorig_" + bone))
	var bind := []
	for j in mi.skin.get_bind_count():
		bind.append(sk.find_bone(mi.skin.get_bind_name(j)) if mi.skin.get_bind_name(j) != "" else mi.skin.get_bind_bone(j))
	var verts := []  # [rest position, [[bone, bind index, weight], ...]]
	for i in v.size():
		var s := 0.0
		var infl := []
		for k in n:
			if w[i * n + k] > 0.0:
				infl.append([bind[b[i * n + k]], b[i * n + k], w[i * n + k]])
				if bind[b[i * n + k]] in want:
					s += w[i * n + k]
		if s >= 0.5:
			verts.append([mi.transform * v[i], infl])
	var out := PackedVector3Array()
	if not moving:
		for e: Array in verts:
			out.append(e[0])
	else:
		var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
		var spine2 := sk.find_bone("mixamorig_Spine2")
		var rest2 := sk.get_bone_global_rest(spine2)
		for clip in player.get_animation_list():
			var length := player.get_animation(clip).length
			for f in int(length * 15.0) + 1:
				sk.reset_bone_poses()
				player.play(clip, 0.0)
				player.seek(minf(f / 15.0, length), true)
				player.advance(0)
				var back := rest2 * sk.get_bone_global_pose(spine2).affine_inverse()
				for e: Array in verts:
					var p := Vector3.ZERO
					for inf: Array in e[1]:
						p += (sk.get_bone_global_pose(inf[0]) * mi.skin.get_bind_pose(inf[1]) * (e[0] as Vector3)) * float(inf[2])
					out.append(back * p)
	model.queue_free()
	return out
