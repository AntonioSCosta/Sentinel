class_name Company
extends RefCounted
## Stand-in with the two rules of training a battle reads (godot-sentinel-2d/scripts/campaign/sim/company.gd).
const GROUP_SERVICE_CAP := 4
static func group_service(w: Dictionary) -> int: return clampi(int(w.get("group_service", 0)), 0, GROUP_SERVICE_CAP)
static func training_tier(n: int, average: float) -> int:
	if n < 2: return 0
	return 2 if average >= 3.2 else (1 if average >= 2.0 else 0)
