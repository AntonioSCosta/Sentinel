class_name Squad
extends RefCounted
## A group of agents with one order and a formation around a moving leader point. Lusitanian bands keep a loose
## cluster; Roman units march in two files and close up when alerted.

var name := ""
var side := "lus"
var key := 0                       # 1..3 for Lusitanian selection keys
var members: Array[Agent] = []
var order := "hold"                # hold | move | march | attack | retreat | pry | take | guard | follow
var follow_hero: Agent             # follow: the man the band keeps around (Viriato in the player's hands)
var follow_yaw := 0.0              # follow: Viriato's heading, smoothed (the band keeps to his flanks)
var lost_t := 0.0                  # Roman: seconds since the attacked band was last seen (attack is kept a while)
var reach := {}                    # Roman: target squad -> [time checked, reachable by a sensible path]
var prepared := {}                 # Lusitanian: the order kept for the signal {"kind", "target", "run"} (T2.1a)
var path := PackedVector2Array()
var path_i := 0
var leader := Vector2.ZERO
var heading := 0.0                 # radians, 0 = +Z
var speed := 1.3
var running := false
var gait_run := false              # the gait the player chose (X): move and attack orders follow it, Shift forces a run
var breath := 100.0                # the band's wind: it drains while running, and a winded band walks until it has recovered
var winded := false
var column := false
var target_squad: Squad
var target_obj = null              # Boulder or Cart
var hidden := false
var discovered := false
var alerted := false
var calm_t := 0.0
var routed := false
var escort := false
var scouts := false
var start_count := 0
var exit_point := Vector2.ZERO
var detour := false                # no straight walk to the target: the men follow the leader along a nav path
var detour_t := 0.0
var crumbs := PackedVector2Array() # where the leader has walked, every metre: the file follows these footprints                # seconds until the detour path may be recomputed (the target keeps moving)

## Whether an order given now runs: the chosen gait or Shift, unless the band is winded.
func wants_run(shift := false) -> bool:
	return (shift or gait_run) and not winded

func alive_members() -> Array[Agent]:
	var out: Array[Agent] = []
	for a in members:
		if a.alive and not a.gone: out.append(a)
	return out

func count() -> int:
	return alive_members().size()

func losses() -> float:
	return 1.0 - float(count()) / maxf(start_count, 1)

func centroid() -> Vector2:
	var al := alive_members()
	if al.is_empty(): return leader
	var c := Vector2.ZERO
	for a in al: c += a.p2()
	return c / al.size()

## The agent that does a squad's task (prying a boulder): the first living member.
func worker() -> Agent:
	var al := alive_members()
	return al[0] if not al.is_empty() else null

func set_path(p: PackedVector2Array, run := false) -> void:
	path = p; path_i = 0; running = run
	crumbs = PackedVector2Array([leader])

## The footprint `k` places behind the leader (about a metre apart), or the oldest one.
func crumb(k: int) -> Vector2:
	if crumbs.is_empty(): return leader
	return crumbs[maxi(crumbs.size() - 1 - k, 0)]

## Formation slot of member `i` in world space.
func slot(i: int) -> Vector2:
	var fwd := Vector2(sin(heading), cos(heading)); var right := Vector2(fwd.y, -fwd.x)
	var off: Vector2
	if column:
		var tight := 0.8 if alerted else 1.0
		off = right * ((i % 2) * 1.5 - 0.75) * tight - fwd * float(i / 2) * 1.7 * tight
	else:
		var r := 1.25 * sqrt(float(i) + 0.5)
		var a := float(i) * 2.39996
		off = right * cos(a) * r + fwd * sin(a) * r * 0.8
	return leader + off

## Slot `i`, moved off rock: the nearest open ground within 3 m that the leader can walk to in a straight line, else a
## place close round the leader (a band hidden on a narrow ledge used to pile every man whose slot was rock on the
## leader's own spot, where they shoved each other for minutes).
func walk_slot(i: int, nav: NavGrid) -> Vector2:
	var s := slot(i)
	if nav.passable(s.x, s.y): return s
	for r in [0.8, 1.6, 2.4, 3.2]:
		for k in 8:
			var q: Vector2 = s + Vector2.from_angle(k * TAU / 8.0 + float(i)) * float(r)
			if nav.passable(q.x, q.y) and nav._clear_line(leader, q): return q
	return leader + Vector2.from_angle(float(i) * 2.39996) * 0.9

func exit_for(a: Agent) -> Vector2:
	return exit_point + (a.p2() - leader) * 0.3

## Moves the leader along its path; waits for stragglers so the squad stays together.
func update(dt: float, nav: NavGrid) -> void:
	if not order in ["move", "march", "retreat", "pry", "take"] and not (detour and order == "attack"): return
	if path_i >= path.size(): return
	var lag := 0.0
	var al := alive_members()
	var wait := false
	if detour or order == "retreat":
		# in file behind the leader: wait only if the leader has got away from every man
		var nearest := INF
		for a in al: nearest = minf(nearest, a.p2().distance_to(leader))
		wait = nearest > 6.0
	else:
		for k in al.size(): lag += al[k].p2().distance_to(slot(al[k].index))
		lag /= maxf(al.size(), 1)
		wait = lag > 4.0
	var sp := (3.2 if running else speed) * nav.speed_factor(leader.x, leader.y) * (0.45 if wait else 1.0)
	var to := path[path_i] - leader
	var d := to.length()
	if d < 0.4:
		path_i += 1
		if path_i >= path.size() and order == "move": order = "hold"
		if path_i >= path.size() and order == "retreat": leader = path[path.size() - 1]
		return
	var step := minf(sp * dt, d)
	leader += to / d * step
	if crumbs.is_empty() or crumbs[crumbs.size() - 1].distance_to(leader) > 1.0:
		crumbs.append(leader)
		if crumbs.size() > 48: crumbs = crumbs.slice(crumbs.size() - 48)
	heading = lerp_angle(heading, atan2(to.x, to.y), 1.0 - exp(-dt * 4.0))
