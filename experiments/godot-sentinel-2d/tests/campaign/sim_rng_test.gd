extends RefCounted
## mulberry32 must match src/campaign/rng.js bit for bit (fixture written by tools/export-world-rules.mjs).

var ctx: SimContext


func test_rng_matches_js_fixture_exactly() -> String:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/campaign/fixtures/rng_parity.json"))
	for seed_s in fixture:
		var h := SimRng.holder(int(seed_s))
		for expected in fixture[seed_s]:
			var got := int(SimRng.next(h) * 4294967296.0)
			if got != int(expected):
				return "seed %s: got %d expected %d" % [seed_s, got, int(expected)]
	return ""


func test_rng_state_resumes_from_saved_integer() -> String:
	var a := SimRng.holder(147)
	for i in 5:
		SimRng.next(a)
	var b := {"rng": int(JSON.parse_string(JSON.stringify(a)).rng)}
	for i in 5:
		if SimRng.next(a) != SimRng.next(b):
			return "diverged at draw %d" % i
	return ""
