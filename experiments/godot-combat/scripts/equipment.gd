class_name Equipment
extends RefCounted
## Equipment meshes re-authored in GDScript from the parametric shapes in src/tactical/proto/troops.js
## (kitPieces/oval). The Three.js game builds them from primitives at load time, so there is no GLB to reuse;
## dimensions are the same (metres). Original shapes, no third-party assets.

static func _mat(color: String, metallic := 0.0, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.metallic = metallic
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _mi(mesh: Mesh, color: String, pos := Vector3.ZERO, rot := Vector3.ZERO, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color, metallic)
	mi.position = pos
	mi.rotation = rot
	return mi

## Curved oval shield face in XY facing +Z (port of oval() in troops.js), centred on the origin.
static func oval_shield(hw: float, hh: float, bulge: float, color: String, back_color: String) -> Node3D:
	var root := Node3D.new()
	for side in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var nu := 10; var nv := 14
		var verts: Array[Vector3] = []
		for j in nv + 1:
			for i in nu + 1:
				var u := (float(i) / nu) * 2.0 - 1.0
				var v := (float(j) / nv) * 2.0 - 1.0
				var w := hw * sqrt(maxf(0.0, 1.0 - 0.72 * v * v))
				var x := u * w; var y := v * hh
				verts.append(Vector3(x, y, bulge * (1.0 - pow(x / hw, 2.0)) - (0.004 if side == 1 else 0.0)))
		for j in nv:
			for i in nu:
				var a := j * (nu + 1) + i; var b := a + 1; var c := a + nu + 1; var d := c + 1
				var tri: Array = [a, c, b, b, c, d] if side == 0 else [a, b, c, b, d, c]
				for idx in tri:
					st.add_vertex(verts[idx])
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat(color if side == 0 else back_color)
		root.add_child(mi)
	return root

static func _boss(radius: float, color: String, z: float) -> MeshInstance3D:
	var s := SphereMesh.new(); s.radius = radius; s.height = radius; s.is_hemisphere = true
	return _mi(s, color, Vector3(0, 0, z), Vector3(PI / 2, 0, 0), 0.7)

## Roman scutum: red oval shield with bronze boss and spine. Faces +Z.
static func scutum() -> Node3D:
	var n := oval_shield(0.33, 0.56, 0.16, "#8d221f", "#5a3a22")
	n.add_child(_boss(0.075, "#b8913f", 0.18))
	var spine := BoxMesh.new(); spine.size = Vector3(0.035, 0.98, 0.03)
	n.add_child(_mi(spine, "#c9a24a", Vector3(0, 0, 0.175), Vector3.ZERO, 0.6))
	return n

## Lusitanian caetra: small round leather shield with a metal boss. Faces +Z.
static func caetra() -> Node3D:
	var n := Node3D.new()
	var c := CylinderMesh.new(); c.top_radius = 0.27; c.bottom_radius = 0.27; c.height = 0.035; c.radial_segments = 20
	n.add_child(_mi(c, "#6a4a2a", Vector3.ZERO, Vector3(PI / 2, 0, 0)))
	var t := TorusMesh.new(); t.inner_radius = 0.26; t.outer_radius = 0.29; t.rings = 20; t.ring_segments = 5
	n.add_child(_mi(t, "#3e2a18", Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0)))
	n.add_child(_boss(0.065, "#b8913f", 0.018))
	return n

## Sword with the grip at the origin and the blade along +Y. `curved`: Iberian falcata.
static func sword(curved: bool) -> Node3D:
	var n := Node3D.new()
	var segs := 8; var blade_len := 0.55 if curved else 0.5
	for i in segs:
		var k := (float(i) + 0.5) / segs
		var seg := BoxMesh.new(); seg.size = Vector3(0.075 if curved else 0.06, blade_len / segs + 0.004, 0.025)
		var bend := sin(k * PI) * 0.03 + (-(k - 0.85) * 0.2 if k > 0.85 and curved else 0.0)
		n.add_child(_mi(seg, "#a9aba6", Vector3(bend if curved else 0.0, 0.08 + k * blade_len, 0), Vector3.ZERO, 0.85))
	var grip := BoxMesh.new(); grip.size = Vector3(0.03, 0.13, 0.03)
	n.add_child(_mi(grip, "#4a3020", Vector3(0, -0.02, 0)))
	var guard := BoxMesh.new(); guard.size = Vector3(0.11, 0.02, 0.04)
	n.add_child(_mi(guard, "#7a6a3a", Vector3(0, 0.05, 0), Vector3.ZERO, 0.6))
	return n

## Montefortino bronze helmet (port of kitPieces 'montefortino'), centred on the head origin.
static func montefortino() -> Node3D:
	var n := Node3D.new()
	var bowl := SphereMesh.new(); bowl.radius = 0.145; bowl.height = 0.145 * 2.0 * 0.56; bowl.is_hemisphere = false
	var dome := SphereMesh.new(); dome.radius = 0.145; dome.height = 0.145; dome.is_hemisphere = true
	n.add_child(_mi(dome, "#a8823a", Vector3(0, 0.04, 0), Vector3.ZERO, 0.8))
	var rim := TorusMesh.new(); rim.inner_radius = 0.126; rim.outer_radius = 0.158; rim.rings = 16; rim.ring_segments = 5
	n.add_child(_mi(rim, "#8a6a2c", Vector3(0, 0.02, 0), Vector3.ZERO, 0.8))
	var knob := CylinderMesh.new(); knob.top_radius = 0.0; knob.bottom_radius = 0.03; knob.height = 0.06; knob.radial_segments = 6
	n.add_child(_mi(knob, "#a8823a", Vector3(0, 0.21, 0), Vector3.ZERO, 0.8))
	for s in [-1, 1]:
		var cheek := BoxMesh.new(); cheek.size = Vector3(0.02, 0.1, 0.08)
		n.add_child(_mi(cheek, "#9c7834", Vector3(s * 0.13, -0.05, 0.03), Vector3.ZERO, 0.8))
	return n

## Lusitanian headband (port of 'faixa').
static func headband() -> Node3D:
	var n := Node3D.new()
	var t := TorusMesh.new(); t.inner_radius = 0.118; t.outer_radius = 0.138; t.rings = 16; t.ring_segments = 5
	n.add_child(_mi(t, "#b39a6a", Vector3(0, 0.035, 0.005)))
	return n
