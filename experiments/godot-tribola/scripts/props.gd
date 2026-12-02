class_name Props
extends RefCounted
## Integration point for the placeholder props (T2.1a). The logistics art (bundles, cart, supplies) is being made
## separately: drop a model at the path below and every carried and dropped bundle uses it, with no code change.
## Until then each prop is the box the prototype always had. The cart and its load already load their models from
## `assets/logistics/` (see `scripts/cart.gd`), so replacing those files there is enough for them.

const BUNDLE_MODEL := "res://assets/props/bundle.glb"   # origin at the bottom centre, about 0.5 × 0.35 × 0.35 m

## A bundle of loot: the delivered model if there is one, else the placeholder box (`size` in metres).
static func bundle(size := Vector3(0.5, 0.35, 0.35)) -> Node3D:
	if ResourceLoader.exists(BUNDLE_MODEL):
		return (load(BUNDLE_MODEL) as PackedScene).instantiate() as Node3D
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size; b.mesh = bm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.62, 0.52, 0.36); mat.roughness = 1.0
	b.material_override = mat
	return b
