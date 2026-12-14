# Warrior Rules Test — Sentinel 2D Campaign
#
# Tests the warrior_rules_2d.gd module against the existing combat engine.
# Uses Godot's built-in TestCase framework.

extends TestCase

# --- Test Setup ---

func _test_ready() -> void:
	pass

# --- Test: Default modifiers are bounded and valid ---

func test_default_modifiers_bounded() -> void:
	var module = WarriorRules.new()
	var attrs = {"weapon_proficiency": 30, "defensive_skill": 25, "endurance": 20, "discipline": 15, "courage": 10, "leadership": 20}
	var mods = module.get_modifiers("espadeiro", attrs)
	
	# All modifiers should be within bounds
	for k in mods:
		var v = mods[k]
		print_line("Modifier '"+k+"': "+v)
		if k == "weapon_proficiency_mod":
			assert(v >= 0.0 && v <= 0.3, "weapon_proficiency_mod out of range: "+v)
		elif k == "defensive_skill_mod":
			assert(v >= 0.0 && v <= 0.08, "defensive_skill_mod out of range: "+v)
		elif k == "endurance_mod":
			assert(v >= 0.0 && v <= 0.4, "endurance_mod out of range: "+v)
		elif k == "discipline_mod":
			assert(v >= 0.0 && v <= 0.25, "discipline_mod out of range: "+v)
		elif k == "courage_mod":
			assert(v >= 0.0 && v <= 15.0, "courage_mod out of range: "+v)
		elif k == "leadership_mod":
			assert(v >= 0.0 && v <= 0.20, "leadership_mod out of range: "+v)
	
	print_line("PASS: All default modifiers are bounded")

# --- Test: Equipment modifiers ---

func test_equipment_modifiers() -> void:
	var module = WarriorRules.new()
	var eq = {"weapon_type": "spear", "shield_type": "scutum", "protection": 8, "fatigue": 10, "mobility": -6, "reach_bonus": 2.0}
	var mods = module._equipment_modifiers(eq)
	
	# Scutum shield should give shield_front_mult < 0.5
	assert(mods.has("shield_front_mult"), "Missing shield_front_mult")
	assert(mods["shield_front_mult"] < 0.5, "Scutum should have shield_front_mult < 0.5, got "+mods["shield_front_mult"])
	
	# Spearman should have reach adjustment
	assert(mods.has("reach"), "Missing reach for spear")
	
	# Fatigue should reduce stamina recovery
	assert(mods.has("stamina_recovery_multiplier"), "Missing stamina_recovery_multiplier")
	assert(mods["stamina_recovery_multiplier"] < 1.0, "Fatigue should reduce recovery, got "+mods["stamina_recovery_multiplier"])
	
	# Negative mobility should reduce speed
	assert(mods.has("speed_mult_penalty"), "Missing speed_mult_penalty")
	assert(mods["speed_mult_penalty"] < 1.0, "Negative mobility should reduce speed, got "+mods["speed_mult_penalty"])
	
	print_line("PASS: Equipment modifiers are correct")

# --- Test: Encirclement computation ---

func test_encirclement_computation() -> void:
	var module = WarriorRules.new()
	var pos = Vector2(0, 0)
	var allies = [Vector2(10, 0), Vector2(-10, 0)]
	var enemies = [Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5)]  # 3 enemies
	
	var result = module.compute_encirclement(pos, allies, enemies)
	
	# 3 enemies should give encirclement penalty
	assert(result["enemies_nearby"] == 3, "Expected 3 enemies nearby, got "+str(result["enemies_nearby"]))
	assert(result["encirclement_penalty"] > 0, "Should have encirclement penalty with 3 enemies")
	assert(result["encirclement_penalty"] <= 0.25, "Encirclement penalty should be <= 0.25, got "+str(result["encirclement_penalty"]))
	
	# With many allies, support bonus should be positive
	var many_allies = [Vector2(10, 0), Vector2(-10, 0), Vector2(20, 0), Vector2(-20, 0)]
	var result2 = module.compute_encirclement(pos, many_allies, [])
	assert(result2["support_bonus"] > 0, "Should have support bonus with allies")
	assert(result2["allies_nearby"] == 4, "Expected 4 allies nearby")
	
	print_line("PASS: Encirclement computation is correct")

# --- Test: Extreme fatigue ---

func test_extreme_fatigue() -> void:
	var module = WarriorRules.new()
	var attrs = {"weapon_proficiency": 10, "defensive_skill": 10, "endurance": 5, "discipline": 10, "courage": 10, "leadership": 10}
	var mods = module.get_modifiers("espadeiro", attrs)
	
	# Low endurance should give high stamina recovery penalty (slow recovery)
	assert(mods["endurance_mod"] < 0.2, "Low endurance should give low endurance_mod, got "+str(mods["endurance_mod"]))
	
	# Equipment with high fatigue should further reduce recovery
	var eq = {"weapon_type": "falcata", "fatigue": 15, "mobility": -8}
	var eq_mods = module._equipment_modifiers(eq)
	assert(eq_mods["stamina_recovery_multiplier"] < 0.93, "High fatigue should reduce stamina recovery significantly")
	
	print_line("PASS: Extreme fatigue is handled correctly")

# --- Test: Defensive skill ---

func test_defensive_skill() -> void:
	var module = WarriorRules.new()
	
	# High defensive skill should give higher defensive_skill_mod
	var high_def = module.get_modifiers("espadeiro", {"defensive_skill": 100, "weapon_proficiency": 10, "endurance": 10, "discipline": 10, "courage": 10, "leadership": 10})
	var low_def = module.get_modifiers("espadeiro", {"defensive_skill": 10, "weapon_proficiency": 10, "endurance": 10, "discipline": 10, "courage": 10, "leadership": 10})
	
	assert(high_def["defensive_skill_mod"] > low_def["defensive_skill_mod"], 
		"High def skill should give higher mod, high="+str(high_def["defensive_skill_mod"])+" low="+str(low_def["defensive_skill_mod"]))
	
	print_line("PASS: Defensive skill scaling is correct")

# --- Test: Numerical disadvantage ---

func test_numerical_disadvantage() -> void:
	var module = WarriorRules.new()
	
	# Isolated warrior (0 allies, 3 enemies) should have encirclement penalty
	var result = module.compute_encirclement(Vector2(0, 0), [], [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)])
	assert(result["encirclement_penalty"] > 0, "Isolated warrior against 3 enemies should have penalty")
	assert(result["allies_nearby"] == 0, "Should have 0 allies nearby")
	
	# Warrior with allies should have reduced penalty
	var result2 = module.compute_encirclement(Vector2(0, 0), [Vector2(10, 0), Vector2(-10, 0)], [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)])
	assert(result2["encirclement_penalty"] < result["encirclement_penalty"], 
		"Warrior with allies should have lower penalty")
	assert(result2["allies_nearby"] == 2, "Should have 2 allies nearby")
	
	print_line("PASS: Numerical disadvantage is handled correctly")

# --- Test: Backward compatibility (empty attributes) ---

func test_backward_compatibility() -> void:
	var module = WarriorRules.new()
	
	# Empty attributes should use defaults (all 0)
	var mods = module.get_modifiers("espadeiro", {})
	
	# Should not crash
	assert(mods != {}, "Should return non-empty modifiers")
	
	# All modifiers should have default values
	assert(has(mods, "weapon_proficiency_mod"), "Should have weapon_proficiency_mod")
	assert(has(mods, "defensive_skill_mod"), "Should have defensive_skill_mod")
	assert(has(mods, "endurance_mod"), "Should have endurance_mod")
	assert(has(mods, "discipline_mod"), "Should have discipline_mod")
	assert(has(mods, "courage_mod"), "Should have courage_mod")
	assert(has(mods, "leadership_mod"), "Should have leadership_mod")
	
	print_line("PASS: Backward compatibility works")

print_line("ALL TESTS PASSED")