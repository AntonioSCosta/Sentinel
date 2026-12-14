class_name AbstractLocationResolver
extends RefCounted
## ABSTRACT RESOLVER — not a local scene. Plays a `sentinel.location.enter` v1 visit without anyone walking it: the band
## searches the place and takes everything on offer in the time the place asks for. It stands in until the direct-control
## local scenes exist (after the hybrid experiment is approved); those return the same `sentinel.location.exit` v1.
## Reads only the request, never campaign state, and is deterministic.


func info() -> Dictionary:
	return {"id": "abstract_location_resolver", "version": 1, "is_abstract": true}


func resolve(request: Dictionary) -> Dictionary:
	var taken := []
	for o in request.offers:
		taken.append(int(o.find))
	return {"contract": Locations.EXIT, "contract_version": Locations.VERSION, "visit_id": request.visit_id,
		"outcome": "done", "taken": taken, "hurt": [], "hours": float(request.limits.max_hours), "provider": info()}
