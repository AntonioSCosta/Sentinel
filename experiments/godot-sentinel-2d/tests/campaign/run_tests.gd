extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd [-- <filter>]
## Runs every `test_*` method of the suites below; each test gets a fresh context. Exit code 0 only if all pass.

const SUITES := [
	"res://tests/campaign/sim_rng_test.gd",
	"res://tests/campaign/settlements_rules_test.gd",
	"res://tests/campaign/world_determinism_test.gd",
	"res://tests/campaign/encounter_contract_test.gd",
	"res://tests/campaign/save_load_test.gd",
	"res://tests/campaign/acceptance_flow_test.gd",
	"res://tests/campaign/village_threat_test.gd",
	"res://tests/campaign/world_experience_test.gd",
]


func _init() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var passed := 0
	var failed := []
	for path in SUITES:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			failed.append("%s: does not load (parse error above)" % path.get_file())   # a broken suite must not vanish from the count
			print("FAIL ", path.get_file(), " — does not load")
			continue
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_") or (filter != "" and not name.contains(filter)):
				continue
			var suite: Object = script.new()
			suite.set("ctx", SimContext.load_from())
			var err: Variant = suite.call(name)
			if not (err is String) or err != "":
				var why: String = err if err is String else "script error (see above)"
				failed.append("%s.%s: %s" % [path.get_file(), name, why])
				print("FAIL ", name, " — ", why)
			else:
				passed += 1
				print("ok   ", name)
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  ", f)
	quit(0 if failed.is_empty() else 1)
