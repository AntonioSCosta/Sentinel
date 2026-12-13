extends RefCounted
## Death clip for the approved Roman Heavy V2 and Lusitanian Light bodies, which had only a rigid fall.
## It reuses the project's CC0 Quaternius UAL Death01 (Troops.lib), retargeted onto the mixamo rig by the same
## world-space formula as the Lusitanian Heavy (LusitanianHeavyBody.retarget_reactions): no new asset, no Meshy.
## The retarget is baked once per rig and shared by every body that has it.

const LH := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const CLIP := &"reactions/LH_death"

static var _cache := {}   # model id -> AnimationLibrary (or null when the retarget failed)


## Adds the "reactions" library to the presenter's player. `source` is a Troops.make_man Skel in the UAL rest.
static func install(presenter: Node3D, library: AnimationLibrary, source: Skeleton3D) -> bool:
	var player: AnimationPlayer = presenter.player
	var skel: Skeleton3D = presenter.skeleton
	if player == null or skel == null:
		return false
	var id: String = presenter.model_id
	if not _cache.has(id):
		_cache[id] = null
		if library != null and source != null:
			var prefix := _prefix(player)
			if prefix != "":
				_cache[id] = LH.retarget_reactions(library, source, skel, _basis(skel, presenter), prefix)
	var lib: AnimationLibrary = _cache[id]
	if lib == null or not lib.has_animation(&"LH_death"):
		return false
	if not player.has_animation_library(&"reactions"):
		player.add_animation_library(&"reactions", lib)
	return true


static func known(id: String) -> bool:
	return _cache.has(id)


static func has_clip(presenter: Node3D) -> bool:
	return presenter.player != null and presenter.player.has_animation(CLIP)


static func _prefix(player: AnimationPlayer) -> String:
	for name_: StringName in player.get_animation_list():
		var a := player.get_animation(name_)
		for t in a.get_track_count():
			var p := String(a.track_get_path(t))
			if p.contains(":"):
				return p.get_slice(":", 0)
	return ""


## Target skeleton space from the UAL skeleton's, as LusitanianHeavyBody._skeleton_basis.
static func _basis(skel: Skeleton3D, root: Node) -> Basis:
	var b := Basis()
	var n: Node = skel
	while n != null and n != root:
		if n is Node3D:
			b = (n as Node3D).transform.basis.orthonormalized() * b
		n = n.get_parent()
	return b.inverse()
