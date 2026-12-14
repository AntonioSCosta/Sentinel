class_name Readability
extends Node
## EXPERIMENTAL, reversible legibility aids for the tactical and third-person cameras. Neither changes gameplay, the
## models or the global light, and neither adds an interface element.
##   F7  see-through: vegetation on the line between the camera and the fight dissolves (shaders/lod_dither.gdshaderinc,
##       see_discard). The instances stay; only their pixels on that line are dithered away.
##   F8  soldier fill: a weak directional light that lights only the soldiers (render layer 2), from the camera's side, so
##       they do not vanish into the shadow of the gorge. The terrain and everything else keep their lighting.
## Start state: --see=off / --fill=off (default on).

const FOCUS_R := 3.4             # m, radius of the see-through tube around the camera-to-fight line
const FILL_LAYER := 2
const FILL_ENERGY := 0.55
const FILL_PITCH := -32.0        # degrees below the horizon

var see_on := true
var fill_on := true
var main: Node
var fill := DirectionalLight3D.new()
var _seen := {}                  # Agent instance id -> child count when its meshes were last tagged
var _t := 0.0


func _init(p_main: Node) -> void:
	main = p_main
	for a in OS.get_cmdline_user_args():
		if a == "--see=off": see_on = false
		elif a == "--fill=off": fill_on = false
	name = "Readability"
	fill.name = "SoldierFill"
	fill.light_cull_mask = 1 << (FILL_LAYER - 1)
	fill.light_energy = FILL_ENERGY
	fill.light_color = Color(1.0, 0.93, 0.82)
	fill.shadow_enabled = false
	fill.light_specular = 0.2
	fill.visible = fill_on


func _ready() -> void:
	add_child(fill)


func toggle_see() -> void:
	see_on = not see_on
	if not see_on: RenderingServer.global_shader_parameter_set("see_focus", Color(0, 0, 0, 0))


func toggle_fill() -> void:
	fill_on = not fill_on
	fill.visible = fill_on


func update(dt: float, focus: Vector3) -> void:
	var cam: Camera3D = main.cam
	if see_on:
		var eye := cam.global_position
		# a camera very close to its focus (third person) needs a thinner tube so the hero's own surroundings stay
		var r := clampf(eye.distance_to(focus) * 0.16, 1.2, FOCUS_R)
		RenderingServer.global_shader_parameter_set("see_focus", Color(focus.x, focus.y, focus.z, r))
	if fill_on:
		var f := -cam.global_transform.basis.z
		fill.global_rotation = Vector3(deg_to_rad(FILL_PITCH), atan2(-f.x, -f.z), 0.0)
	_t -= dt
	if _t <= 0.0:
		_t = 0.4
		_tag_new_agents()


## Puts every soldier's meshes on the fill light's render layer too (they stay on layer 1, so the sun, shadows and
## the camera see them as before). Bodies are rebuilt on F5/F6, so this re-checks an agent when its child count changes.
func _tag_new_agents() -> void:
	var m: Match = main.match_node
	if m == null: return
	for a in m.agents:
		var id := a.get_instance_id()
		var n := a.get_child_count()
		if _seen.get(id, -1) == n: continue
		_seen[id] = n
		for mi in a.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers |= 1 << (FILL_LAYER - 1)
