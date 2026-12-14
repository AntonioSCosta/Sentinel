class_name CombatProfiles2D
extends RefCounted
## CP5.1-aligned weapon & unit profiles adapted to 2D top-down pixel scale (1m ~ 7.5 px).
## Preserves authentic weapon roles (falcata flank/cleave, spear reach/hold, sling range/elevation,
## Roman scutum frontal armor, velite javelins) for collective tactical group combat.

const PIXELS_PER_METER := 7.5

static func get_profile(role: String) -> Dictionary:
	match role:
		"viriato":
			return {
				"id": "viriato", "name": "Viriato", "side": "lus",
				"max_hp": 220.0, "walk": 28.0, "run": 46.0,
				"melee_min": 28.0, "melee_max": 38.0, "reach": 16.0, "cooldown": 0.95,
				"has_shield": true, "shield_front_mult": 0.55, "flank_bonus": 1.45,
				"ranged": false, "ammo": 0, "range_px": 0.0,
				"morale_aura": 1.22,
			}
		"espadeiro":
			return {
				"id": "espadeiro", "name": "Lusitanian Swordsman", "side": "lus",
				"max_hp": 122.0, "walk": 27.0, "run": 46.0,
				"melee_min": 24.0, "melee_max": 32.0, "reach": 15.5, "cooldown": 0.96,
				"has_shield": true, "shield_front_mult": 0.64, "flank_bonus": 1.55,
				"ranged": false, "ammo": 0, "range_px": 0.0,
			}
		"lanceiro":
			return {
				"id": "lanceiro", "name": "Lusitanian Spearman", "side": "lus",
				"max_hp": 134.0, "walk": 25.0, "run": 44.0,
				"melee_min": 21.0, "melee_max": 29.0, "reach": 20.5, "cooldown": 1.05,
				"has_shield": true, "shield_front_mult": 0.56, "flank_bonus": 1.35,
				"ranged": false, "ammo": 0, "range_px": 0.0,
			}
		"fundeiro":
			return {
				"id": "fundeiro", "name": "Lusitanian Slinger", "side": "lus",
				"max_hp": 80.0, "walk": 27.0, "run": 46.0,
				"melee_min": 10.0, "melee_max": 15.0, "reach": 12.0, "cooldown": 1.35,
				"has_shield": false, "shield_front_mult": 1.0, "flank_bonus": 1.15,
				"ranged": true, "ammo": 24, "range_px": 195.0, "proj_dmg": 23.0, "proj_cd": 1.75, "proj_speed": 185.0,
			}
		"legionario":
			return {
				"id": "legionario", "name": "Roman Legionary", "side": "rom",
				"max_hp": 112.0, "walk": 18.5, "run": 32.0,
				"melee_min": 14.0, "melee_max": 20.0, "reach": 14.5, "cooldown": 1.25,
				"has_shield": true, "shield_front_mult": 0.50, "flank_bonus": 1.15,
				"ranged": false, "ammo": 0, "range_px": 0.0,
			}
		"velite":
			return {
				"id": "velite", "name": "Roman Velite", "side": "rom",
				"max_hp": 78.0, "walk": 21.5, "run": 36.0,
				"melee_min": 13.0, "melee_max": 19.0, "reach": 14.0, "cooldown": 1.20,
				"has_shield": true, "shield_front_mult": 0.78, "flank_bonus": 1.15,
				"ranged": true, "ammo": 3, "range_px": 118.0, "proj_dmg": 19.0, "proj_cd": 2.6, "proj_speed": 145.0,
			}
	return get_profile("espadeiro")
