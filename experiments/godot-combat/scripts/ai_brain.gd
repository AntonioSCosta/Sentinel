class_name AiBrain
extends RefCounted
## Basic opponent: approaches, circles, swings in a random direction after a short charge, and blocks the direction of the
## player's incoming blow after a reaction delay with limited accuracy. Seeded RNG: the same seed gives the same fight
## for the same inputs. Produces an `intent` Dictionary like the player does.

var rng := RandomNumberGenerator.new()
var reach := 1.75              # centre distance at which the blade can connect (see Swing: shoulder + ARM + BLADE)
var react_delay := 0.20        # s before it reacts to a blow it sees coming
var block_chance := 0.6
var block_accuracy := 0.7      # probability that it guards the right direction
var aggression := 0.6
var _mode := &"approach"
var _t := 0.0
var _circle := 1.0
var _swing_hold := 0.0
var _dir: StringName = &"right"
var _seen_t := 0.0
var _guard_dir: StringName = &"up"
var _guarding := false
var _cool := 0.4

func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value

func think(me: Fighter, dt: float) -> Dictionary:
	var out := {"move": Vector2.ZERO, "run": false, "attack": false, "block": false}
	var foe := me.foe
	if foe == null or foe.state == Fighter.S.DEAD or me.state == Fighter.S.DEAD:
		return out
	me.face_toward(foe.global_position, dt)
	var to := foe.global_position - me.global_position; to.y = 0
	var d := to.length()
	_t += dt; _cool -= dt
	# the foe is committing to a blow: guard after the reaction delay
	var threatened := foe.state in [Fighter.S.WINDUP, Fighter.S.STRIKE] and d < reach + 1.2
	if threatened:
		_seen_t += dt
		if _seen_t >= react_delay and not _guarding and rng.randf() < block_chance:
			_guarding = true
			_guard_dir = foe.attack_dir if rng.randf() < block_accuracy else [&"up", &"left", &"right", &"thrust"][rng.randi() % 4]
		elif _seen_t >= react_delay and not _guarding:
			_guarding = false
	else:
		_seen_t = 0.0
		if foe.state not in [Fighter.S.WINDUP, Fighter.S.STRIKE]:
			_guarding = false
	if _guarding and me.state in [Fighter.S.FREE, Fighter.S.BLOCK]:
		out["block"] = true; out["block_dir"] = _guard_dir
		out["move"] = Vector2(0.0, -0.4 if d < reach - 0.2 else 0.0)
		return out
	match _mode:
		&"approach":
			if d > reach:
				out["move"] = Vector2(0, 1); out["run"] = d > 5.0
			else:
				_mode = &"fight"; _t = 0.0; _circle = 1.0 if rng.randf() < 0.5 else -1.0
		&"fight":
			if d > reach + 0.6:
				_mode = &"approach"
			elif d < reach - 0.5:
				out["move"] = Vector2(_circle * 0.5, -0.6)
			else:
				out["move"] = Vector2(_circle * 0.7, 0.15 if d > reach - 0.1 else 0.0)
			if _t > 1.2:
				_t = 0.0; _circle = -_circle
			if _cool <= 0.0 and me.state == Fighter.S.FREE and d <= reach + 0.15 and rng.randf() < aggression * dt * 4.0:
				_mode = &"swing"; _t = 0.0
				_dir = [&"up", &"left", &"right", &"thrust"][rng.randi() % 4]
				_swing_hold = rng.randf_range(0.0, 0.5)
		&"swing":
			out["attack"] = true; out["attack_dir"] = _dir
			out["move"] = Vector2(0, 0.2 if d > reach - 0.1 else 0.0)
			if _t >= Fighter.T_WINDUP + _swing_hold or me.state in [Fighter.S.STRIKE, Fighter.S.RECOVER]:
				out["attack"] = false
			if me.state == Fighter.S.STRIKE or me.state == Fighter.S.RECOVER:
				_mode = &"fight"; _t = 0.0; _cool = rng.randf_range(0.5, 1.2)
			elif me.state == Fighter.S.STAGGER:
				_mode = &"fight"; _cool = 0.8
	return out
