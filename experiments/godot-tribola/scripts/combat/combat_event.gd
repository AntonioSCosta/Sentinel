class_name CombatEvent
extends RefCounted
## Typed combat simulation event emitted in deterministic (tick, seq) order.
## Presentation, audio, HUD and diagnostic traces read these events without mutating combat state.

enum Type {
	ATTACK_PREP,
	ATTACK_ACTIVE,
	ATTACK_RECOVER,
	ATTACK_FEINTED,
	HIT_LANDED,
	BLOCKED,
	PARRIED,
	GUARD_BROKEN,
	STAGGERED,
	INTERRUPTED,
	PROJECTILE_RELEASED,
	WEAPON_SWAPPED,
	DIED,
	EXHAUSTED,
}

const TYPE_NAMES: PackedStringArray = [
	"ATTACK_PREP",
	"ATTACK_ACTIVE",
	"ATTACK_RECOVER",
	"ATTACK_FEINTED",
	"HIT_LANDED",
	"BLOCKED",
	"PARRIED",
	"GUARD_BROKEN",
	"STAGGERED",
	"INTERRUPTED",
	"PROJECTILE_RELEASED",
	"WEAPON_SWAPPED",
	"DIED",
	"EXHAUSTED",
]

var tick: int = 0
var seq: int = 0
var sim_time: float = 0.0
var type: int = Type.ATTACK_PREP
var attacker_id: int = -1
var defender_id: int = -1
var attack_id: int = 0
var weapon_id: StringName = &""
var facing_zone: int = CombatState.FacingZone.FRONT
var damage: float = 0.0
var stamina_cost: float = 0.0
var power: float = 1.0
var stagger_s: float = 0.0
var position: Vector2 = Vector2.ZERO
var direction: Vector2 = Vector2.ZERO
var knockback: Vector2 = Vector2.ZERO
var meta: Dictionary = {}


static func make(p_type: int, p_tick: int, p_sim_time: float, p_attacker_id: int, fields: Dictionary = {}) -> CombatEvent:
	var ev := CombatEvent.new()
	ev.type = p_type
	ev.tick = p_tick
	ev.sim_time = p_sim_time
	ev.attacker_id = p_attacker_id
	ev.defender_id = int(fields.get("defender_id", -1))
	ev.attack_id = int(fields.get("attack_id", 0))
	ev.weapon_id = StringName(fields.get("weapon_id", &""))
	ev.facing_zone = int(fields.get("facing_zone", CombatState.FacingZone.FRONT))
	ev.damage = float(fields.get("damage", 0.0))
	ev.stamina_cost = float(fields.get("stamina_cost", 0.0))
	ev.power = float(fields.get("power", 1.0))
	ev.stagger_s = float(fields.get("stagger_s", 0.0))
	ev.position = fields.get("position", Vector2.ZERO) as Vector2
	ev.direction = fields.get("direction", Vector2.ZERO) as Vector2
	ev.knockback = fields.get("knockback", Vector2.ZERO) as Vector2
	ev.meta = (fields.get("meta", {}) as Dictionary).duplicate()
	return ev


static func type_name(t: int) -> String:
	if t >= 0 and t < TYPE_NAMES.size():
		return TYPE_NAMES[t]
	return "UNKNOWN"


func to_dict() -> Dictionary:
	return {
		"tick": tick,
		"seq": seq,
		"time": snappedf(sim_time, 0.0001),
		"type": type_name(type),
		"attacker_id": attacker_id,
		"defender_id": defender_id,
		"attack_id": attack_id,
		"weapon_id": String(weapon_id),
		"facing_zone": facing_zone,
		"damage": snappedf(damage, 0.0001),
		"stamina_cost": snappedf(stamina_cost, 0.0001),
		"power": snappedf(power, 0.0001),
		"stagger_s": snappedf(stagger_s, 0.0001),
		"pos": [snappedf(position.x, 0.0001), snappedf(position.y, 0.0001)],
		"kb": [snappedf(knockback.x, 0.0001), snappedf(knockback.y, 0.0001)],
	}
