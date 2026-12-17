extends SceneTree
const March = preload("res://scripts/campaign/view/march_presentation.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	var march := March.new()
	var a := march.sample(Vector2(100, 100), 0.0, 0.2, 40.0)
	check(not a.moving, "Initial position is stationary")
	march.sample(Vector2(90, 100), 0.2, 0.2, 40.0)
	var b := march.sample(Vector2(90, 100), 0.3, 0.2, 40.0)
	check(b.moving and b.left and b.pos.is_equal_approx(Vector2(95, 100)), "Westbound travel interpolates and faces left")
	check(is_equal_approx(b.phase, 5.0 / 3.2), "Gait phase scales with display displacement")
	check(march.position_at(Vector2(90, 100), 0.3, 40.0).is_equal_approx(b.pos), "Camera and overlays use the same read-only position")
	march.sample(Vector2(90, 100), 0.5, 0.2, 40.0)
	var c := march.sample(Vector2(90, 100), 1.0, 0.2, 40.0)
	check(not c.moving and c.left, "Stopped party remains idle facing last direction")
	march.sample(Vector2(100, 100), 1.2, 0.2, 40.0)
	var d := march.sample(Vector2(100, 100), 1.3, 0.2, 40.0)
	check(d.moving and not d.left, "Eastbound turn mirrors direction")
	var e := march.sample(Vector2(400, 400), 1.4, 0.2, 40.0)
	check(not e.moving and e.pos == Vector2(400, 400), "Long jump snaps, never moonwalks across map")
	march.sample(Vector2(405, 400), 2.0, 0.2, 40.0, false)
	var f := march.sample(Vector2(409, 400), 2.2, 0.2, 40.0, true)
	check(not f.moving and f.pos == Vector2(409, 400), "Reacquired stale report snaps without invented motion")
	quit(1 if failures else 0)
