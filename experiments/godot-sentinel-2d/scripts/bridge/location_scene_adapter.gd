class_name LocationSceneAdapter
extends RefCounted
## Campaign side of `sentinel.location.scene` v1 (contracts/location_scene.v1.md), V0.7. Pure: builds the scene's entry
## from the frozen `sentinel.location.enter` request, reads which discoveries the campaign SAVE says were already read,
## and turns the scene's exit document into the result `Locations.apply` applies once. The save is the only discovery
## store in a campaign: the scene gets the ids in memory and writes no file, so campaigns, slots and the standalone
## scene never share discoveries.


## The scene's entry document for the pending visit `req`, from the place's exploration export `data`.
static func scene_entry(req: Dictionary, data: Dictionary) -> Dictionary:
	var doc := LocationSceneContract.entry(data, str(req.visit_id), str(req.get("campaign_id", "")))
	doc.entry.weather = str(req.get("weather", "clear"))
	doc.entry.world_time = (req.get("world_time", {}) as Dictionary).duplicate()
	return doc


## Discovery ids already read in this campaign: the finds of place `id` that the save records as taken.
static func known(state: Dictionary, ctx: SimContext, id: String) -> Array:
	var finds: Array = Locations.spec(ctx, id).get("finds", [])
	var out := []
	for i in state.locations.visited.get(id, {}).get("taken", []):
		if int(i) < finds.size() and str(finds[int(i)].get("discovery", "")) != "":
			out.append(str(finds[int(i)].discovery))
	return out


## The campaign result for the scene's exit document: `taken` holds the finds whose discovery the player read during
## this visit AND that the request offered (an already-taken find is never offered, so nothing is granted twice).
## What each find is worth stays the campaign's (world_rules.places); the scene only says what was read.
static func to_result(req: Dictionary, ctx: SimContext, scene_result: Dictionary) -> Dictionary:
	var out := scene_result.duplicate(true)
	var read: Array = (scene_result.get("provider", {}) as Dictionary).get("discovered", [])
	var finds: Array = Locations.spec(ctx, str(req.location.id)).get("finds", [])
	var taken := []
	for o in req.offers:
		var i := int(o.find)
		if i < finds.size() and read.has(str(finds[i].get("discovery", ""))):
			taken.append(i)
	out["taken"] = taken
	return out
