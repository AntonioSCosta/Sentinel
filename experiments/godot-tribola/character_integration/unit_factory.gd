class_name UnitFactory
extends Node
## TRIBOLA PLAYGROUND V2 (CP4): chooses each soldier's body. Match calls make() in place of Troops.make_man().
## Approved characters where an approved, complete presentation exists:
##   rom legionary -> Roman Heavy V2 (M4.1F)        lus warrior -> Lusitanian swordsman / spearman (M4.2E.3)
##   rom velite    -> Roman Light V1.1
## The Tribola body otherwise (Viriato, the centurion, the slingers: no approved model yet), when approved is off,
## or when the private assets in character_integration/local/ are missing (tools/restore_local.py installs them).
##
## EXPERIMENTAL Lusitanian Heavy V1.5 (outfit CombatProfiles.LH_OUTFIT, scenarios scenarios/lh_*.json or --lh): the
## lh_example body behind the same facade contract. Never a silent swap: a Tribola body standing in for it is counted
## in fallbacks with its reason, warned, and carries meta "fallback"; strict makes that an error (acceptance tests).

const DeathReaction := preload("res://character_integration/death_reaction.gd")
const Catalog := preload("res://character_integration/catalog.gd")
const UnitPresentation := preload("res://character_integration/unit_presentation.gd")
const LusitanianHeavyBody := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const LH_PROFILE := "lusitanian_heavy"
const LH_CONTRACT := Catalog.DATA + "lusitanian-heavy-integration.json"
## restore_assets.py clones AntonioSCosta/sentinel-assets here (private, Git LFS, SHA-256 checked).
const LH_ASSETS := Catalog.LOCAL + "sentinel-assets/"
const LH_GLB := LH_ASSETS + "lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb"
const LH_HELMET := LH_ASSETS + "lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb"
const LH_LOADOUT := {"pole": "spear", "shield": "caetra"}

var approved := true
var troops: Troops
var ground: Callable
var catalog: Catalog
var counts := {"approved": 0, "legacy": 0}
var by_profile := {}          # profile id -> {"approved": n, "legacy": n}
var fallbacks: Array[Dictionary] = []  # {"profile", "reason"} for every approved body that could not be built
var strict := false           # a Lusitanian Heavy fallback is an error, not a warning
## Approved soldiers (Roman Heavy V2, Roman Light V1.1, Lusitanian Light M4.2E.3) whose private files are not installed:
## profile id -> reason. Each is warned once and shown on screen by main.gd; never a silent Tribola body.
var provisional := {}
const PROVISIONAL_REASON := "approved model files not installed in character_integration/local/ (see D-DRIVE-MIGRATION.md)"
var _lh_contract := {}
var _lh_reactions_failed := false
var _lh_check := ""           # "" until checked, then "ok" or the reason the V1.5 body cannot be built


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
	if outfit == CombatProfiles.LH_OUTFIT:
		var lh := _lusitanian_heavy() if approved else null
		if lh == null:
			return _fallback(LH_PROFILE, _lh_check if approved else "approved bodies off (--bodies=legacy / F6)",
				troops.make_man("guerreiro", tunic))
		_count(LH_PROFILE, "approved")
		return lh
	var profile_id := String(catalog.profile_for(side, role, outfit).get("id", "%s_%s" % [side, role]))
	var body := _approved(side, role, outfit) if approved else null
	if body == null:
		if approved and _has_approved_model(side, role, outfit) and not provisional.has(profile_id):
			provisional[profile_id] = PROVISIONAL_REASON
			push_warning("UnitFactory: %s -> Tribola body (%s)" % [profile_id, PROVISIONAL_REASON])
		_count(profile_id, "legacy")
		return troops.make_man(outfit, tunic)
	_count(profile_id, "approved")
	return body


func _count(profile_id: String, kind: String) -> void:
	counts[kind] += 1
	var per: Dictionary = by_profile.get_or_add(profile_id, {"approved": 0, "legacy": 0})
	per[kind] += 1


## The Tribola body in place of an approved one, said out loud: counted, warned (an error when strict) and tagged.
func _fallback(profile_id: String, reason: String, body: Node3D) -> Node3D:
	_count(profile_id, "legacy")
	fallbacks.append({"profile": profile_id, "reason": reason})
	body.set_meta("fallback", {"profile": profile_id, "reason": reason})
	var line := "UnitFactory: %s -> Tribola body (%s)" % [profile_id, reason]
	if strict:
		push_error(line)
	elif fallbacks.size() == 1 or fallbacks[-2]["reason"] != reason:
		push_warning(line)
	return body


## The V1.5 body, or null with the reason in _lh_check. The GLB is checked against the contract once per factory.
func _lusitanian_heavy() -> Node3D:
	if _lh_check == "":
		_lh_check = _check_lusitanian_heavy()
	if _lh_check != "ok":
		return null
	var kit := {"spear": load("res://assets/kit/models/spear.glb").instantiate(),
		"caetra": load("res://assets/kit/models/caetra.glb").instantiate(),
		"helmet": catalog.scene(LH_HELMET).instantiate()}
	var body := LusitanianHeavyBody.new()
	if not body.build(_lh_contract, catalog.scene(LH_GLB).instantiate(), kit):
		for item: Node in kit.values():
			if item.get_parent() == null:  # build() refused before parenting the kit
				item.free()
		body.free()
		_lh_check = "the V1.5 GLB does not match the contract (bones, clips or lengths)"
		return null
	body.equip(troops.lib, LH_LOADOUT)
	body.ground = ground
	# The UAL source skeleton is needed only for the first body: the retargeted clips are cached for the run.
	if not _lh_reactions_failed:
		var man: Node3D = troops.make_man("legionario", 0) if LusitanianHeavyBody._reactions == null else null
		_lh_reactions_failed = not body.add_reactions(troops.lib, man.get_node("Skel") if man != null else null)
		if man != null:
			man.free()
		if _lh_reactions_failed:  # a partial fallback, reported like a whole one; latched: tried once per factory
			_fallbacks_note(LH_PROFILE + "/reactions", "hit and death clips could not be retargeted: rigid fall, no hit layer")
	if _lh_reactions_failed:
		body.set_meta("fallback", "rigid death, no hit reaction")
	return body


func _fallbacks_note(profile_id: String, reason: String) -> void:
	fallbacks.append({"profile": profile_id, "reason": reason})
	var line := "UnitFactory: %s (%s)" % [profile_id, reason]
	if strict:
		push_error(line)
	else:
		push_warning(line)


func _check_lusitanian_heavy() -> String:
	_lh_contract = Catalog.read_object(LH_CONTRACT)
	if _lh_contract.is_empty():
		return "contract missing: " + LH_CONTRACT
	for path: String in [LH_GLB, LH_HELMET]:
		if catalog.scene(path) == null:
			return "private asset missing: %s (run character_integration/tools/lusitanian_heavy/restore_assets.py)" % path
	# The source GLB ships in the editor and the cloud checkout; an exported pack holds only the import.
	if FileAccess.file_exists(LH_GLB) and FileAccess.get_sha256(LH_GLB) != String(_lh_contract.get("source_glb_sha256", "")):
		return "the V1.5 GLB's SHA-256 differs from the contract's"
	return "ok"


## True where an approved model exists for this soldier (the branches of _approved), so a Tribola body is a stand-in.
func _has_approved_model(side: String, role: String, outfit: String) -> bool:
	if side == "rom":
		return role == "legionary" or role == "velite"
	return side == "lus" and role == "warrior" and not catalog.profile_for(side, role, outfit).is_empty()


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
	if ok and body.presenter != null:
		var man: Node3D = null if DeathReaction.known(body.presenter.model_id) else troops.make_man("legionario", 0)
		DeathReaction.install(body.presenter, troops.lib, man.get_node("Skel") if man != null else null)
		if man != null:
			man.free()
	remove_child(body)
	if not ok:
		body.free()
		return null
	body.equip(troops.lib, Troops.KIT_LOADOUT.get(outfit, {}))
	return body
