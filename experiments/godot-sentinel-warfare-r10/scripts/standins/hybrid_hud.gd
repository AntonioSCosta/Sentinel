class_name HybridHud
extends RefCounted
## Stand-in with the one line of the battle HUD the renderer reads (godot-sentinel-2d/scripts/hybrid/hybrid_hud.gd).
static func doing(sq: HybridSim.Squad) -> String:
	if sq.routed: return "Fleeing"
	if sq.ambush_hold: return "In ambush"
	match sq.order:
		"move": return "Moving"
		"attack": return "Attacking"
		"follow": return "Following"
		"retreat": return "Retreating"
	return "Moving" if sq.path_i < sq.path.size() else "Holding"
