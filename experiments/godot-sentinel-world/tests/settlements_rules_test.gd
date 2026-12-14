extends RefCounted
## Posture and recruit rules are ports of src/campaign/communities.js: same thresholds, hysteresis and limits.

var ctx: SimContext


func test_posture_thresholds_match_js_table() -> String:
	var cases := [[-50.0, "colabora"], [-39.0, "receosa"], [-14.0, "neutra"], [15.0, "amiga"], [40.0, "comprometida"], [14.9, "neutra"]]
	for c in cases:
		var got := Settlements.posture_for(ctx, c[0])
		if got != c[1]:
			return "margin %s: %s, expected %s" % [c[0], got, c[1]]
	return ""


func test_posture_hysteresis_holds_near_threshold() -> String:
	# From amiga, a margin of 12 (3 below the 15 threshold, inside the 5-point band) stays amiga; 9 drops.
	if Settlements.posture_for(ctx, 12.0, "amiga") != "amiga":
		return "dropped too early"
	if Settlements.posture_for(ctx, 9.0, "amiga") != "neutra":
		return "did not drop"
	if Settlements.posture_for(ctx, 18.0, "neutra") != "neutra":
		return "rose too early"
	return ""


func test_recruit_limit_follows_posture_rule() -> String:
	var s := {"id": "souto", "families": 30, "away": 0, "posture": "amiga", "situation": "free"}
	# souto: 30 families x 0.5 = 15 youths; amiga takes 1/4 -> 3, limited by arms.
	if int(Settlements.recruit_limit(ctx, s, 10).limit) != 3:
		return "amiga limit %d" % Settlements.recruit_limit(ctx, s, 10).limit
	if int(Settlements.recruit_limit(ctx, s, 1).limit) != 1:
		return "arms limit"
	s.posture = "receosa"
	if Settlements.recruit_limit(ctx, s, 10).why != "posture":
		return "receosa should refuse"
	return ""
