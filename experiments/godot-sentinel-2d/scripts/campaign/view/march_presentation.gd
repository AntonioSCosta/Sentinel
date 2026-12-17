extends RefCounted
## View-only interpolation of successive visible/known campaign positions.
## No hidden world-state reads, prediction or animation while stationary.
var _known := false
var _fresh := false
var _target := Vector2.ZERO
var _from := Vector2.ZERO
var _shown := Vector2.ZERO
var _start := 0.0
var _duration := 0.12
var _phase := 0.0
var _left := false

func _at(now: float) -> Vector2:
	return _from.lerp(_target, clampf((now - _start) / _duration, 0.0, 1.0))

# Read-only position for camera, interaction labels and other overlays. They must
# share interpolation without advancing the underlying gait phase twice.
func position_at(pos: Vector2, now: float, max_jump: float) -> Vector2:
	if not _known or not _fresh or _target.distance_to(pos) > max_jump:
		return pos
	return _at(now)

func sample(pos: Vector2, now: float, interval: float, max_jump: float, fresh: bool = true) -> Dictionary:
	var snap := not _known or not fresh or not _fresh
	if not snap and pos != _target:
		var previous := _at(now)
		if previous.distance_to(pos) > max_jump:
			snap = true
		else:
			_from = previous
			_target = pos
			_start = now
			_duration = maxf(interval, 0.001)
			if absf(pos.x - previous.x) > 0.05:
				_left = pos.x < previous.x
	if snap:
		_from = pos
		_target = pos
		_shown = pos
		_start = now
		_duration = maxf(interval, 0.001)
		_phase = 0.0
	_known = true
	_fresh = fresh
	var shown := _at(now)
	var delta := shown - _shown
	_shown = shown
	var moving := fresh and delta.length_squared() > 0.0001
	if moving:
		_phase = fposmod(_phase + delta.length() / 3.2, 8.0)
		if absf(delta.x) > 0.01:
			_left = delta.x < 0.0
	return {"pos": shown, "moving": moving, "left": _left, "phase": _phase,
		"back": (_from - _target).normalized()}
