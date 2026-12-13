class_name PresentationBridge
extends RefCounted
## One-way, read-only bridge from core_cp5 simulation phases and CombatEvent batches to Agent visuals/SFX/FX.
## The simulation remains strictly authoritative over timing, hit detection, stamina, state transitions and death.
## Drives the existing Agent AnimationPlayer + kit contract so both legacy Tribola bodies and approved
## UnitPresentation facades react without altering any frozen anatomical solver in character_integration/.
##
## IMPORTANT: VISUAL_SYNC_APPROVED stays false until private clips in character_integration/local/ are measured
## visually on the local PC. Timings flagged "provisional" in combat-timings.json remain explicitly marked.

const VISUAL_SYNC_APPROVED := false
const HIT_FLASH_DUR_S := 0.14
const ACTOR_HITSTOP_S := 0.055 # visual-only AnimationPlayer pause on involved fighters (never scales sim dt)
const FLANK_CUE_COOLDOWN_S := 2.0
const HEAVY_DAMAGE_THRESHOLD := 40.0

var enabled: bool = true
var channel_counts: Dictionary = {
	"attack": 0,
	"guard": 0,
	"block": 0,
	"interrupt": 0,
	"hit": 0,
	"death": 0,
	"weapon_swap": 0,
}
var last_cue_by_agent: Dictionary = {} # sim_id -> Dictionary cue snapshot
var provisional_events: Array[Dictionary] = []

var _guard_active: Dictionary = {}     # sim_id -> bool (prevents re-counting sustained guard every tick)
var _actor_freeze_t: Dictionary = {}   # sim_id -> float remaining visual-only anim freeze
var _flank_pair_t: Dictionary = {}     # "att:def" -> last sim_time flank/rear cue fired
var _tele_target: Dictionary = {}      # sim_id -> float windup duration for active telegraph wedge
var _last_clip_flip: Dictionary = {}   # sim_id -> bool alternates Sword_Regular_A / Sword_Regular_B


func reset() -> void:
	for k: String in channel_counts:
		channel_counts[k] = 0
	last_cue_by_agent.clear()
	provisional_events.clear()
	_guard_active.clear()
	_actor_freeze_t.clear()
	_flank_pair_t.clear()
	_tele_target.clear()
	_last_clip_flip.clear()


func _record(channel: String, entity_id: int, cue: String, status: String, extra: Dictionary = {}) -> void:
	channel_counts[channel] = int(channel_counts.get(channel, 0)) + 1
	var entry := {
		"channel": channel,
		"cue": cue,
		"timing_status": status,
		"visual_sync_approved": VISUAL_SYNC_APPROVED,
	}
	for k: Variant in extra:
		entry[k] = extra[k]
	last_cue_by_agent[entity_id] = entry
	if status == "provisional" and provisional_events.size() < 64:
		var rec := entry.duplicate()
		rec["entity_id"] = entity_id
		provisional_events.append(rec)


func _timing_status(a: Agent) -> String:
	if a != null and a.combat != null:
		return String(a.combat.state.active_timing.get("status", "provisional"))
	return "provisional"


func _hide_telegraph(a: Agent) -> void:
	if a != null and a._tele != null:
		a._tele.visible = false
	if a != null:
		_tele_target.erase(a.sim_id)


func _play_sfx(m: Match, clip_name: String, at: Vector3, db: float) -> void:
	if m != null and m.sfx != null and m.sfx.is_node_ready():
		m.sfx.play(clip_name, at, db)


func _spawn_burst(m: Match, at: Vector3, col: Color, count: int, speed: float, size: float) -> void:
	if m != null and m.is_inside_tree():
		Fx.burst(m, at, col, count, speed, size)


func _play_scaled(a: Agent, clip: String, target_dur_s: float, hold: bool = false) -> void:
	if a == null or a.ap == null or not a.ap.has_animation(clip):
		return
	var clip_len := a.ap.get_animation(clip).length
	var rate := clampf(clip_len / maxf(target_dur_s, 0.08), 0.45, 2.2)
	if hold:
		a.hold_anim(clip, maxf(target_dur_s, 0.2) + 0.4)
	else:
		a.oneshot(clip, maxf(target_dur_s, 0.12))
	a.ap.speed_scale = rate


## Consumes one fixed-step batch of authoritative CombatEvent records using only visual_rng for variation.
func consume_events(m: Match, events: Array[CombatEvent]) -> void:
	if not enabled or m == null:
		return
	for ev: CombatEvent in events:
		var att := m.agent_by_id(ev.attacker_id)
		var def := m.agent_by_id(ev.defender_id)
		match ev.type:
			CombatEvent.Type.ATTACK_PREP:
				_on_attack_prep(m, att, ev)
			CombatEvent.Type.ATTACK_ACTIVE:
				_on_attack_active(m, att, ev)
			CombatEvent.Type.ATTACK_RECOVER:
				_on_attack_recover(att, ev)
			CombatEvent.Type.ATTACK_FEINTED:
				_on_interrupt_like(att, "attack_feinted", 0.0, ev)
			CombatEvent.Type.PROJECTILE_RELEASED:
				_on_projectile_released(m, att, ev)
			CombatEvent.Type.BLOCKED:
				_on_blocked(m, att, def, ev, false)
			CombatEvent.Type.PARRIED:
				_on_blocked(m, att, def, ev, true)
			CombatEvent.Type.GUARD_BROKEN:
				_on_guard_broken(m, def, ev)
			CombatEvent.Type.INTERRUPTED:
				_on_interrupt_like(def, "interrupted", ev.stagger_s, ev)
			CombatEvent.Type.STAGGERED:
				_on_interrupt_like(def, "staggered", ev.stagger_s, ev)
			CombatEvent.Type.HIT_LANDED:
				_on_hit_landed(m, att, def, ev)
			CombatEvent.Type.DIED:
				_on_died(def, ev)
			CombatEvent.Type.WEAPON_SWAPPED:
				_on_weapon_swapped(att, ev)


## Syncs continuous phase cues (guard posture, held windup pose freeze, telegraph scaling, visual-only hitstop).
func sync_agents(m: Match, dt: float) -> void:
	if not enabled or m == null:
		return
	for a: Agent in m.agents:
		if a == null or a.combat == null or a.gone:
			continue
		if a.core_hit_flash > 0.0:
			a.core_hit_flash = maxf(0.0, a.core_hit_flash - dt)
		var sid := a.sim_id
		if _actor_freeze_t.has(sid):
			var rem := float(_actor_freeze_t[sid]) - dt
			if rem <= 0.0:
				_actor_freeze_t.erase(sid)
				if a.ap != null:
					a.ap.speed_scale = 1.0
			else:
				_actor_freeze_t[sid] = rem
				if a.ap != null:
					a.ap.speed_scale = 0.0
		if not a.alive:
			_guard_active.erase(sid)
			_hide_telegraph(a)
			continue
		var st := a.combat.state
		var is_guarding := st.phase == CombatState.Phase.GUARD or st.blocking
		var was_guarding := bool(_guard_active.get(sid, false))
		_guard_active[sid] = is_guarding
		if is_guarding and not was_guarding:
			var g_clip := "Idle_Shield" if a.shield else "Sword_Idle"
			if a.ap != null and a._oneshot <= 0.0:
				a._play(g_clip, 0.12)
			_record("guard", sid, "guard_raise", "provisional", {"clip": g_clip})
		elif not is_guarding and was_guarding and st.phase == CombatState.Phase.READY and a._oneshot > 0.2:
			a.release_anim()
		if st.phase == CombatState.Phase.WINDUP:
			var hit_start := float(st.active_timing.get("hit_start_s", 0.30))
			if not st.attack_released and st.action_t >= hit_start and a.ap != null:
				a.ap.speed_scale = 0.0 # visual hold at apex while player charges; sim controls release
			if a._tele != null and a._tele.visible and _tele_target.has(sid):
				var dur := maxf(float(_tele_target[sid]), 0.05)
				var k := clampf(st.action_t / dur, 0.0, 1.0)
				a._tele.scale = Vector3.ONE * (0.55 + 0.65 * k)
				var mat := a._tele.material_override as StandardMaterial3D
				if mat != null:
					mat.albedo_color.a = 0.45 + 0.55 * k
		elif a._tele != null and a._tele.visible:
			_hide_telegraph(a)
		if st.phase == CombatState.Phase.SWAP and not is_guarding:
			a._play("Idle_Shield" if a.shield else "Idle", 0.1)


func _on_attack_prep(m: Match, att: Agent, ev: CombatEvent) -> void:
	if att == null or not att.alive:
		return
	var st := att.combat.state
	var status := _timing_status(att)
	var total_s := float(st.active_timing.get("total_s", 0.85))
	var windup_s := float(st.active_timing.get("hit_start_s", 0.30))
	var clip := "Sword_Regular_A"
	if ev.weapon_id == &"hasta_velitaris" or ev.weapon_id == &"sling":
		clip = "OverhandThrow"
	elif ev.weapon_id == CombatProfiles.BASH_WEAPON_ID:
		clip = "Shield_OneShot"
	else:
		var flip := not bool(_last_clip_flip.get(att.sim_id, false))
		_last_clip_flip[att.sim_id] = flip
		clip = "Sword_Regular_A" if flip else "Sword_Regular_B"
		if att.combat.profile.id == &"legionario" and m.visual_rng.randf() < 0.45:
			clip = "Sword_Attack"
	_play_scaled(att, clip, total_s, true)
	# Keep telegraph indicator visible only against a player-controlled target.
	var tgt := m.agent_by_id(att.combat.intent.target_id)
	if tgt != null and tgt.controller is PlayerController and ev.weapon_id != &"sling":
		att._telegraph(windup_s)
		_tele_target[att.sim_id] = windup_s
	_record("attack", att.sim_id, "attack_prep", status, {
		"weapon_id": String(ev.weapon_id),
		"clip": clip,
		"attack_id": ev.attack_id,
	})


func _on_attack_active(m: Match, att: Agent, ev: CombatEvent) -> void:
	if att == null or not att.alive:
		return
	_hide_telegraph(att)
	var status := _timing_status(att)
	if att.ap != null and not _actor_freeze_t.has(att.sim_id):
		if ev.power >= 1.45 and att.ap.has_animation("Sword_Attack") and ev.weapon_id not in [&"spear", &"spear_lh"]:  # spear_lh: the experimental LH spear
			var rem := maxf(0.25, float(att.combat.state.active_timing.get("total_s", 0.85)) - att.combat.state.action_t)
			_play_scaled(att, "Sword_Attack", rem, false)
		else:
			att.ap.speed_scale = 1.25
	_play_sfx(m, "clash1", att.position + Vector3(0.0, 1.3, 0.0), -16.0)
	_record("attack", att.sim_id, "attack_active", status, {
		"weapon_id": String(ev.weapon_id),
		"attack_id": ev.attack_id,
		"power": snappedf(ev.power, 0.01),
	})


func _on_attack_recover(att: Agent, ev: CombatEvent) -> void:
	if att == null:
		return
	_hide_telegraph(att)
	var status := _timing_status(att)
	if att.alive and att.ap != null and not _actor_freeze_t.has(att.sim_id):
		att.ap.speed_scale = 1.0
	_record("attack", att.sim_id, "attack_recover", status, {
		"weapon_id": String(ev.weapon_id),
		"attack_id": ev.attack_id,
	})


func _on_projectile_released(m: Match, att: Agent, ev: CombatEvent) -> void:
	if att == null:
		return
	_hide_telegraph(att)
	var status := _timing_status(att)
	if ev.weapon_id == &"hasta_velitaris":
		att.release_javelin()
	_play_sfx(m, "sling", att.position + Vector3(0.0, 1.6, 0.0), -3.0)
	if att.controller is PlayerController:
		var pc := att.controller as PlayerController
		pc.kick = maxf(pc.kick, 0.22)
	_record("attack", att.sim_id, "projectile_released", status, {
		"weapon_id": String(ev.weapon_id),
		"ammo_left": int(ev.meta.get("ammo_left", 0)),
	})


func _on_blocked(m: Match, att: Agent, def: Agent, ev: CombatEvent, parried: bool) -> void:
	if def == null:
		return
	var at := def.position + Vector3(0.0, 1.25, 0.0) - Vector3(ev.direction.x, 0.0, ev.direction.y) * 0.35
	var clash_idx := (m.visual_rng.randi() % 3) + 1
	_play_sfx(m, "clash%d" % clash_idx, at, 2.0 if parried else -2.0)
	_spawn_burst(m, at, Fx.PARRY if parried else Fx.SPARK, 26 if parried else 14, 5.8 if parried else 4.2, 0.14)
	_play_scaled(def, "Shield_OneShot", 0.32, false)
	if parried:
		_actor_freeze_t[def.sim_id] = ACTOR_HITSTOP_S
		if att != null:
			_actor_freeze_t[att.sim_id] = ACTOR_HITSTOP_S
	if def.controller is PlayerController:
		var pc := def.controller as PlayerController
		pc.kick = maxf(pc.kick, 0.65 if parried else 0.25)
		m.shake(0.32 if parried else 0.18, def.position)
	elif att != null and att.controller is PlayerController and parried:
		var pc_a := att.controller as PlayerController
		pc_a.kick = maxf(pc_a.kick, 0.55)
		m.shake(0.28, att.position)
	_record("block", def.sim_id, "parried" if parried else "blocked", "provisional", {
		"passive": bool(ev.meta.get("passive", false)),
		"ranged": bool(ev.meta.get("ranged", false)),
	})


func _on_guard_broken(m: Match, def: Agent, ev: CombatEvent) -> void:
	if def == null:
		return
	_hide_telegraph(def)
	def.core_hit_flash = HIT_FLASH_DUR_S
	var at := def.position + Vector3(0.0, 1.25, 0.0)
	_play_sfx(m, "thud", at, 0.0)
	_spawn_burst(m, at, Fx.SPARK, 18, 4.8, 0.16)
	var clip := "Hit_Knockback" if (def.ap != null and def.ap.has_animation("Hit_Knockback")) else "Hit_Chest"
	_play_scaled(def, clip, maxf(ev.stagger_s, 0.45), false)
	if def.controller is PlayerController:
		var pc := def.controller as PlayerController
		pc.flash = 1.0
		pc.kick = maxf(pc.kick, 0.6)
		m.shake(0.45, def.position)
	_record("block", def.sim_id, "guard_broken", "provisional", {"clip": clip, "damage": snappedf(ev.damage, 0.1)})


func _on_interrupt_like(a: Agent, cue: String, stagger_s: float, ev: CombatEvent) -> void:
	if a == null:
		return
	_hide_telegraph(a)
	var clip := ""
	if cue == "attack_feinted":
		a.release_anim()
	elif a.alive and a.ap != null:
		clip = "Hit_Knockback" if (stagger_s >= 0.55 and a.ap.has_animation("Hit_Knockback")) else "Hit_Chest"
		_play_scaled(a, clip, maxf(stagger_s, 0.24), false)
	_record("interrupt", a.sim_id, cue, "provisional", {"stagger_s": snappedf(ev.stagger_s, 0.01), "clip": clip})


func _on_hit_landed(m: Match, att: Agent, def: Agent, ev: CombatEvent) -> void:
	if def == null:
		return
	def.core_hit_flash = HIT_FLASH_DUR_S
	var at := def.position + Vector3(0.0, 1.25, 0.0) - Vector3(ev.direction.x, 0.0, ev.direction.y) * 0.2
	var heavy := ev.damage >= HEAVY_DAMAGE_THRESHOLD
	_spawn_burst(m, at, Fx.BLOOD_DARK, 16 if heavy else 10, 3.6 if heavy else 2.8, 0.18)
	_play_sfx(m, "thud", at, 0.0 if heavy else -3.0)
	var clip := "Hit_Chest" if m.visual_rng.randf() < 0.6 else "Hit_Head"
	if heavy and def.ap != null and def.ap.has_animation("Hit_Knockback"):
		clip = "Hit_Knockback"
	if def.alive:
		_play_scaled(def, clip, maxf(ev.stagger_s, 0.25), false)
	var flank_cue := false
	if ev.facing_zone != CombatState.FacingZone.FRONT:
		var pair_key := "%d:%d" % [ev.attacker_id, ev.defender_id]
		var prev_t := float(_flank_pair_t.get(pair_key, -99.0))
		if ev.sim_time - prev_t >= FLANK_CUE_COOLDOWN_S:
			_flank_pair_t[pair_key] = ev.sim_time
			flank_cue = true
	if att != null and att.controller is PlayerController:
		var pc_a := att.controller as PlayerController
		pc_a.kick = maxf(pc_a.kick, 0.50 if heavy else 0.28)
		m.shake(0.28 if heavy else 0.16, def.position)
		_actor_freeze_t[att.sim_id] = ACTOR_HITSTOP_S * 0.85
		_actor_freeze_t[def.sim_id] = ACTOR_HITSTOP_S * 0.85
	if def.controller is PlayerController:
		var pc_d := def.controller as PlayerController
		pc_d.flash = 1.0
		pc_d.kick = maxf(pc_d.kick, 0.50)
		m.shake(0.42, def.position)
	_record("hit", def.sim_id, "hit_heavy" if heavy else "hit_light", "provisional", {
		"clip": clip,
		"zone": ev.facing_zone,
		"flank_cue": flank_cue,
		"damage": snappedf(ev.damage, 0.1),
	})


func _on_died(def: Agent, ev: CombatEvent) -> void:
	if def == null:
		return
	_hide_telegraph(def)
	def.core_hit_flash = 0.0
	_guard_active.erase(def.sim_id)
	_actor_freeze_t.erase(def.sim_id)
	_record("death", def.sim_id, "died", "provisional", {
		"killer_id": ev.attacker_id,
		"weapon_id": String(ev.weapon_id),
		"clip": "Death01",
	})


func _on_weapon_swapped(att: Agent, ev: CombatEvent) -> void:
	if att == null:
		return
	att.wield_for_weapon(ev.weapon_id)
	var status := _timing_status(att)
	_record("weapon_swap", att.sim_id, "weapon_swapped", status, {
		"from": String(ev.meta.get("from", "")),
		"to": String(ev.meta.get("to", String(ev.weapon_id))),
		"wield": att.wield,
	})
