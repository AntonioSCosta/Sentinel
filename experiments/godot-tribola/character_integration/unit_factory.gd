class_name UnitFactory
extends Node
## TRIBOLA PLAYGROUND V2 (CP4): chooses each soldier's body. Match calls make() in place of Troops.make_man().
## Approved characters where an approved, complete presentation exists:
##   rom legionary -> Roman Heavy V2 (M4.1F)        lus warrior -> Lusitanian swordsman / spearman (M4.2E.3)
##   rom velite    -> Roman Light V1.1
## The Tribola body otherwise (Viriato, the centurion, the slingers: no approved model yet), when approved is off,
## or when the private assets in character_integration/local/ are missing (tools/restore_local.py installs them).

const Catalog := preload("res://character_integration/catalog.gd")
const UnitPresentation := preload("res://character_integration/unit_presentation.gd")

var approved := true
var troops: Troops
var ground: Callable
var catalog: Catalog
var counts := {"approved": 0, "legacy": 0}


func _init(p_troops: Troops, p_ground: Callable) -> void:
	troops = p_troops
	ground = p_ground
	catalog = Catalog.new()
	# The M4.2E.3 Lusitanian rig and sockets, applied the way its review build does (demo_m42.gd).
	var data := Catalog.read_object(Catalog.DATA + "m42-presentation.json")
	if data.has("variant") and catalog.models.has("lusitan_light_v1_smooth"):
		catalog.models["lusitan_light_v1_smooth"]["variants"] = [data["variant"]]
		catalog.attachment_profiles["mixamo28_lusitanian_grip"] = data["rig"]


func make(side: String, role: String, outfit: String, tunic: int) -> Node3D:
	var body := _approved(side, role, outfit) if approved else null
	if body == null:
		counts["legacy"] += 1
		return troops.make_man(outfit, tunic)
	counts["approved"] += 1
	return body


func _approved(side: String, role: String, outfit: String) -> Node3D:
	var profile := catalog.profile_for(side, role, outfit)
	var body := UnitPresentation.new()
	add_child(body)  # built inside the tree (the pose setup reads global transforms), then handed to Agent
	var ok := false
	if side == "rom" and role == "legionary":
		ok = body.build_legionary(catalog, profile, ground)
	elif side == "rom" and role == "velite":
		ok = body.build_velite()
	elif side == "lus" and role == "warrior" and not profile.is_empty():
		ok = body.build_lusitanian(catalog, profile, profile["id"] == "lusitanian_spearman", ground)
	remove_child(body)
	if not ok:
		body.free()
		return null
	body.equip(troops.lib, Troops.KIT_LOADOUT.get(outfit, {}))
	return body
