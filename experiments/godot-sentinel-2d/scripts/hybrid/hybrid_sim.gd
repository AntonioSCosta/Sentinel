class_name HybridSim
extends RefCounted
## SENTINEL — Hybrid Action & Tactical Combat V2 Simulation.
## Wolf-guerrilla skirmish at O Vau: Viriato + 12 Lusitanians (3 squads of 4) vs 20 Romans (4 squads + Centurion) + Ox-Cart.
## V2 upgrades:
##   - Structured diegetic order feedback (`order_issued` with origins, heading, slots, squad_ids).
##   - Expressive combat state: coiled ready stance, directional hit recoil, shield-block recoil,
##     unmistakable Perfect Parry window, physical death-fall timer (`death_t`), stronger Falcata & Spear contrast.
##   - Visible systemic morale & panic: isolation/encirclement, casualties, officer death, flanks, ambush strikes,
##     and trap impacts visibly crack Roman composure (Steady -> Wavering -> Panicking + dropped shields!).
##   - Rich guerrilla terrain & traps: Defensive Stakes, Burning Straw, Javelin Caches,
##     Ridge War Brazier, Ambush Cover concealment (+40% ambush strike), High Ground (+25% ranged / +15% melee),
##     Ford slowdown (0.68x heavy infantry), and Prepared Withdrawal Cairn (`withdrawal_mark`).

signal sfx_requested(kind: String, pos: Vector2)
signal fx_requested(ev: Dictionary)
signal battle_ended(result: Dictionary)
signal order_feedback(pos: Vector2, kind: String)
signal order_issued(ev: Dictionary)
signal order_refused(reason: String, who: String)   ## why an order was not taken up, or not carried on with (a tr() key); `who` is the band, "" for all
signal anim_event(ev: Dictionary)

const FIXED_DT := 1.0 / 60.0
# Playtest tuning: javelins open engagements, not replace the melee squads.
const HERO_JAVELIN_DAMAGE := 24.0
const HERO_JAVELIN_HIGH_DAMAGE := 29.0
const HERO_JAVELIN_SPEED := 350.0
const HERO_JAVELIN_HIGH_SPEED := 390.0
const HERO_JAVELIN_FLIGHT_S := 0.62
const HERO_JAVELIN_HIGH_FLIGHT_S := 0.70
const HERO_JAVELIN_COOLDOWN := 1.30
const HERO_JAVELIN_STAMINA := 15.0
const CART_UNLOAD_S := 12.0
# R4: Viriato is the best man on the field, not an army. Measured with tools/measure_viriato.gd (docs/r4-company).
const HERO_BLOWS := [20.0, 22.0, 36.0]        # falcata: two cuts and the heavy one
const HERO_SPEAR_DAMAGE := 28.0
const HERO_CLEAVE := [1.0, 0.5, 0.25]         # the man he aims at, then whoever else the blade still reaches
const HERO_POISE_S := 1.2                     # after one stagger a man keeps his feet against light cuts this long
const LEAD_RADIUS := 100.0                    # men who see him fight beside them strike harder and hold their guard
const LEAD_DAMAGE := 1.10
const LEAD_BLOCK := 0.06
const CAVALRY_CHARGE_RUN := 26.0
const CAVALRY_CHARGE_CD := 5.0
# R10-A: horse and rider are hit, tire and are lost apart.
const HORSE := ["equites", "ginete"]
const HORSE_HIT := 0.42           # of the blows struck at a mounted man by hand, how many the horse takes
const HORSE_SHOT := 0.60          # and of the missiles
const HORSE_BLOWN := 25.0         # below this much wind (of 100) a horse neither charges nor gallops
const RIDE_IN_S := 2.6            # horsemen stay at blows this long and then ride clear
const RIDE_OUT := 190.0           # this far
const WAR_HORN_RADIUS := 150.0
const WAR_HORN_COOLDOWN := 22.0
const WAR_HORN_STAMINA := 12.0
const ROCKFALL_TRAVEL_S := 2.45
const ROCKFALL_SETTLE_S := 1.0
const FIRE_ROLL_TRAVEL_S := 2.1
const FIRE_ROLL_BURN_S := 6.0
const FIRE_ROLL_CONTACT_R := 30.0
const PERSONAL_R_FRIEND := 23.0
const POINT_R := 120.0           # R5C: so far from the pointer a Roman group is still "the one pointed at"
const RAID_RETARGET_R := 420.0   # on a night raid a band whose Romans are beaten turns only on others this close, not on the whole sleeping camp
const FOLLOW_LEASH := 170.0      # beside Viriato the men fight; farther from him than this they come along instead
## R5C: how far each shape lets its men go for a foe. A line keeps its ranks until it is close, a compact band drives in together,
## a loose one goes out to meet them.
const ENGAGE_R := [
	{"defend": 115.0, "follow": 140.0, "attack": 165.0},      # Line
	{"defend": 70.0, "follow": 95.0, "attack": 115.0},        # Compact (WEDGE)
	{"defend": 140.0, "follow": 160.0, "attack": 240.0}]      # Loose (COLUMN)
const MISSILE_EXPOSURE := [1.0, 1.2, 0.65]     # damage from javelins and stones: Line, Compact, Loose
const AI_STEPS := 9
# R10-A: what order is worth to a man who stands in it: to his shield in front, to what he takes there, to his nerve.
const ORDER_BLOCK := 0.22
const ORDER_TAKEN := 0.35
const ORDER_NERVE := 0.7
const WALL_FROM := 0.35          # R10-A.5: a wall of shields is worth nothing until this much of it stands, and everything at WALL_FULL
const WALL_FULL := 0.85
const LOST_NERVE := 70.0         # taken off the nerve of a band that has lost everybody; of one that has lost a third, a third of it
const TURNED_NERVE := 30.0       # and of one whose men all fight enemies who are not in front of it
const RELIEF_S := 1.2            # a band looks this often for men to relieve
const BAND_OF_OLD := 8.0         # the size of band the nerve of a band was first weighed for
const SMALL_BAND := 10           # men: up to here the campaign's own fights, as they were played and balanced before large battles
const BAND_GAP := 40.0           # px between two bands drawn up side by side
const WHEEL_PACE := 92.0         # px/s: the outermost man of a band that turns
const AI_DT := 0.15
const SHIELD_ROLES := ["legionario", "lanceiro", "espadeiro", "viriato"]
const STALL_S := 3.0             # a march that gets nowhere this long looks for another way
const PERSONAL_R_ENEMY := 25.0
const HARD_MIN_DIST := 17.5
const WINDUP_S := 0.30           # Readable telegraph before AI strikes land (enables timed Perfect Parry!)
const PARRY_WINDOW_S := 0.26     # Crisp timed RMB block window for Perfect Parry
const THROW_WINDUP_HERO_S := 0.16 # Earlier throw anticipation window for Astra V0.5 frames 0..3
const THROW_WINDUP_AI_S := 0.24   # Earlier throw anticipation window for AI velites/slingers

# V3 Directional engagement arcs (dot = defender_fwd.dot(-attack_dir))
const ARC_FRONT_MIN_DOT := -0.05  # Front shield hemisphere (~+/-93 deg): ordinary strafing is NEVER a flank
const ARC_FLANK_MIN_DOT := -0.55  # Flank: -0.55 <= dot < -0.05; Rear: dot < -0.55

# V3 Fatigue tier thresholds
const FATIGUE_WINDED := 60.0
const FATIGUE_EXHAUSTED := 25.0

# V3 Localized morale radii & anti-cascade cooldowns
const OFFICER_SHOCK_RADIUS := 132.0
const CONTAGION_RADIUS := 80.0
const SEEN_TO_FALL := 110.0                    # R10-A: a man's death is felt by those of his band this near
const SQUAD_CONTAGION_RADIUS := 125.0
const MORALE_CONTAGION_CD_S := 4.5
const SQUAD_CONTAGION_CD_S := 6.0

enum WeaponKind {
	FALCATA,
	SPEAR,
}

enum ControlMode {
	MODE_A_TACTICAL,
	MODE_B_HYBRID,
}

const GROUP_COMBAT_SECONDS := 3.0
const WILD_HEART := 85.0   # R6A: what a band of bandits starts with, and the point at which it runs
const WILD_BREAK := 26.0
const GROUP_SUPPORT_RADIUS := 64.0

class Fighter extends RefCounted:
	var id := 0
	var idx := 0                 # his place in `fighters`
	var side := "lus"            # lus | rom
	var role := "espadeiro"      # viriato | espadeiro | lanceiro | fundeiro | legionario | velite
	var is_hero := false
	var is_officer := false
	var charge_run := 0.0
	var charge_cd := 0.0
	var charge_windup := false
	var group: Squad = null
	var slot_idx := 0

	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var goal := Vector2.ZERO
	var has_goal := false
	var heading := 0.0
	var aim_dir := Vector2.RIGHT
	var facing_left := false

	var hp := 100.0
	var max_hp := 100.0
	var stamina := 100.0
	var fatigue_tier := 0        # 0 = Fresh (>=60), 1 = Winded (25..60), 2 = Exhausted (<25)
	var experience := 1          # 0 = Levy, 1 = Regular, 2 = Veteran, 3 = Elite/Hero/Officer
	var cohesion := 0.0          # 0..1 mutual shield-wall & squadmate support factor
	var support_allies := 0      # Nearby steady allies (< 44px)
	var foes_near := 0           # Nearby steady enemies (< 56px)
	var alive := true
	var extracted := false
	var wounded := false
	var morale := 100.0
	var morale_anchor := 100.0
	var morale_cd_t := 0.0       # Anti-cascade contagion cooldown
	var wavering := false
	var panicking := false
	var has_rallied := false     # Prevents infinite flee-rally ping-pong loops
	var shield_dropped := false

	# Terrain & guerrilla stealth state
	var concealed := false
	var ambush_ready := false    # True when emerging from cover -> next strike is an Ambush Strike!
	var ambush_grace_t := 0.0
	var in_combat := false
	var on_high_ground := false
	var in_ford := false

	# Expressive combat animation & recoil state (Astra Visual V0.5 contract preserved)
	var weapon := WeaponKind.FALCATA
	var combo_step := 0          # 0, 1, 2 for Viriato's 3-hit Falcata cadence
	var combo_reset_t := 0.0
	var windup_t := 0.0          # > 0: coiled wind-up telegraph
	var windup_max := WINDUP_S
	var windup_target: Fighter = null
	var windup_dir := Vector2.RIGHT
	var windup_weapon := WeaponKind.FALCATA
	var windup_heavy := false
	var throw_windup_t := 0.0    # > 0: earlier javelin/sling anticipation BEFORE ammo decrement (Astra V0.5!)
	var throw_windup_max := THROW_WINDUP_AI_S
	var throwing := false
	var throw_dir := Vector2.RIGHT
	var throw_target: Fighter = null
	var strike_anim_t := 0.0     # > 0: blade/spear extended follow-through
	var strike_dir := Vector2.RIGHT
	var cooldown_t := 0.0
	var guard_pause_t := 0.0     # Natural defensive breath/guard exchange window
	var exchange_count := 0      # Consecutive swings before a natural breath/guard pause
	var blocking := false
	var block_hold_t := 0.0
	var block_recoil_t := 0.0
	var parry_flash_t := 0.0
	var dodge_t := 0.0
	var dodge_cd := 0.0
	var dodge_dir := Vector2.ZERO
	var hit_flash_t := 0.0
	var hit_recoil_t := 0.0
	var hit_dir := Vector2.RIGHT
	var stagger_t := 0.0
	var death_t := 0.0           # Counts down 0.30 -> 0.0 for physical collapse tumble
	var death_dir := Vector2.RIGHT
	var bleed_t := 0.0
	var order_ack_t := 0.0       # Short confirmation pulse when squad receives an order
	var lunge_off := Vector2.ZERO
	var knock_off := Vector2.ZERO
	var anim_t := 0.0
	var running := false
	var retreating := false
	var ammo := 0
	var kills := 0
	var foot_dust_t := 0.0
	var shared_support := false
	var shared_combat_s := 0.0
	var service_marks := 0
	var warrior_id := ""         # campaign warrior this fighter stands for ("" in the free skirmish)
	var roman_group_id := ""     # campaign Roman group this legionary or velite belongs to ("" in the free skirmish)
	var dmg_mult := 1.0          # campaign weapon power (1.0 in the free skirmish)
	var guard_mult := 1.0        # campaign shield power: incoming damage multiplier
	# R4: what a campaign man carries and has learnt (Company.fighting). The defaults leave the free skirmish as it was.
	var javelins := false        # throws javelins, then closes in
	var has_shield := true
	var block_bonus := 0.0
	var pierce := 0.0            # taken off the other man's guard
	var stamina_mult := 1.0
	var speed_mult := 1.0
	var throw_mult := 1.0
	var ambush_mult := 1.0
	var fought := false          # struck or was struck: nobody else learns anything from the battle
	var led := false             # Viriato stands within LEAD_RADIUS of him
	var poise_t := 0.0

	# 1-on-1 duel bookkeeping (anti-dogpile!)
	var target: Fighter = null
	var attackers_count := 0
	var strafe_sign := 1.0
	var detour_pt := Vector2.INF
	var detour_cd := 0.0
	var flee_path := PackedVector2Array()
	var flee_i := 0
	# Individually routed destinations for fortified assault orders.
	var camp_goal := Vector2.INF
	var camp_route := PackedVector2Array()
	var camp_route_i := 0
	var camp_repath := 0.0
	var combat_angle := NAN
	# R10-A, from data/doctrine.json by kind of man
	var mounted := false
	var horse_hp := 0.0
	var horse_max := 0.0
	var horse_wind := 100.0      # its own breath, apart from his
	var horse_speed := 76.0
	var horse_sure := 0.0
	var horse_lost := ""         # "killed" under him | "loose": he fell and it ran
	var horses_felled := 0
	var broken := 0.0            # how bad the ground is for a line where he stands (EaglesRoadMap.broken_at)
	var turned := false          # he fights somebody who is not in front of his band
	var order_kept := 0.0        # 0..1: how much of a formed line he is part of right now (HybridSim._order_aim)
	var drill := 0.0
	var rough := 0.5
	var pace := 54.0
	var load := 1.0
	var throw_reach := 130.0
	var throw_damage := 19.0
	var throw_pierce := 0.0
	var shun: Squad = null       # R5C: foes he found no way to, left alone for a while
	var shun_t := 0.0
	var shot_clear := true
	# V0.9a raid perception (RaidWatch): known to Romans for N s / seen by the player / being noticed (0..1).
	var rom_known_t := 0.0
	var lus_seen := true
	var exposure := 0.0
	var raid_carry: Array[String] = []   # V0.9b: equipment this warrior carries out of the camp (lost if he falls)
	# Raid only: a warrior pinned on a rock or tent corner walks a nav detour to its slot.
	var stuck_t := 0.0
	var detour := Vector2.ZERO
	var detour_t := 0.0

class Squad extends RefCounted:
	var id := 0
	var key := 0                 # 1..3 for Lusitanian squads (0 for Viriato solo in Mode A)
	var name := ""
	var side := "lus"
	var role := "espadeiro"
	var members: Array[Fighter] = []
	var specialty := "mixed"
	var training_tier := 0
	var training_cap := 0
	var service_average := 0.0
	var veterans := 0
	var selected := false
	var formation := Formation2D.FormationType.LINE
	var files := 0               # R5E: men abreast as the player drew them up; 0 = as many as is usual
	var ally := ""               # R5E: whose men they are when they are not the company's
	var order := "defend"        # follow | defend | move | attack | retreat | patrol
	var ambush_hold := false    # explicit player stance: stay quiet, defend only at melee reach
	var flank_side := 1.0
	var cavalry_engaged := false
	var cavalry_flanking := false
	var anchor := Vector2.ZERO
	var goal_anchor := Vector2.ZERO
	var camp_post := Vector2.ZERO
	var camp_march := false
	var heading := 0.0
	var target_heading := 0.0
	var path := PackedVector2Array()
	var path_i := 0
	var target_squad: Squad = null
	var stall_pos := Vector2.INF # R5C: where it last made headway, for how long it has not, and how often it has tried again
	var stall_t := 0.0
	var stall_n := 0
	var morale := 100.0
	var morale_anchor := 100.0
	var morale_cd_t := 0.0
	var quiet_t := 0.0           # seconds since anybody in it struck or was struck
	var repath_cd := 0.0
	var cohesion := 0.0
	var wavering := false
	var routed := false
	var alerted := false
	var order_pulse_t := 0.0
	# V0.9a raid (RaidWatch). `stealth` is the Lusitanian sneaking posture; the rest describe Roman watchers.
	var stealth := false
	var raid_escort := 0         # V0.9b: freed captives following this band (slower, easier to see)
	var raid_role := ""          # sentry | patrol | garrison
	var raid_tower := false
	var raid_sweep := 0.0
	var raid_base_heading := 0.0
	var raid_route := PackedVector2Array()
	var raid_route_i := 0
	var watch := 0.0
	var last_seen := Vector2.INF
	var investigate_t := 0.0
	var investigate_pos := Vector2.INF
	var investigate_arrived := false
	var shout_t := 0.0
	var lus_last_pos := Vector2.INF
	var lus_seen_at := -1.0
	var _slot_cache := PackedVector2Array()
	var _slot_anchor := Vector2.INF
	var _slot_heading := 999.0
	var _slot_form := -1
	var _slot_n := -1
	var relief_t := 0.0
	var ride := ""              # horsemen after a charge: "out" while they ride clear to form up again
	var ride_t := 0.0
	var ride_foe: Squad = null
	var turned_share := 0.0      # of its men at blows, how many fight somebody who is not in front of it
	var lost_share := 0.0        # of the men it came with, how many have been killed
	var _slot_cols := 0          # R10-A: the front and the way it faced when its men last took their places
	var _firm := 0              # of its men, how many stood in the line the last time it was looked at
	var _left := {}             # those who fell and whose place has been filled
	var _placed := 999.0
	# R10-A
	var foe_gap := 0.0                       # no foe is nearer to any man of it than this (HybridSim._find_neighbours)
	var way_out := PackedVector2Array()      # its way off the field, and where that leads (HybridSim._way_out)
	var way_to := Vector2.INF

	func alive_members() -> Array[Fighter]:
		var out: Array[Fighter] = []
		for m in members:
			if m.alive and not m.extracted:
				out.append(m)
		return out

	func alive_count() -> int:
		var n := 0
		for m in members:
			if m.alive and not m.extracted: n += 1
		return n

	func centroid() -> Vector2:
		var sx := 0.0; var sy := 0.0; var n := 0
		for m in members:
			if m.alive and not m.extracted:
				sx += m.pos.x; sy += m.pos.y; n += 1
		return Vector2(sx / float(n), sy / float(n)) if n > 0 else anchor

class Cart extends RefCounted:
	var pos := Vector2.ZERO
	var heading := 0.0
	var road_dist := 0.0
	var bundles := 3
	var moving := true
	var captured := false
	var escaped := false
	var stalled_t := 0.0
	var unload_t := 0.0          # R4: seconds of loading done in a campaign raid
	var anim_t := 0.0

class WorldObject extends RefCounted:
	var id := ""
	var kind := ""               # stakes | fire_roll | javelins | brazier | withdrawal
	var label := ""
	var pos := Vector2.ZERO
	var impact_pos := Vector2.ZERO
	var radius := 44.0
	var effect := {}
	var used := false
	var active_t := 0.0
	var contacted := {}       # fire-roll contact is limited to one hit per fighter
	var cart_contact := false

class Projectile extends RefCounted:
	var from := Vector2.ZERO
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var side := "lus"
	var kind := "javelin"        # javelin | sling
	var dmg := 48.0
	var pierce := 0.0
	var high_ground := false
	var ambush_shot := false
	var t := 0.0
	var max_t := 0.85
	var arc_h := 16.0
	var attacker: Fighter = null
	var done := false

var map: EaglesRoadMap
var nav: Nav2D
var rng := RandomNumberGenerator.new()
var seed_v := 147

signal field_won(result: Dictionary)   ## R6A.1: won, and the field stays live (`aftermath`); `battle_ended` follows once

var control_mode := ControlMode.MODE_B_HYBRID
var ended := false
var linger := 0.0        ## R6A.1: s a won field stays live, for the beaten to run and be run after. Set by the scene; 0: over at once
var aftermath := {}      ## {verdict, at} meanwhile: what was won is settled; only who lives and who gets away is not
var sim_time := 0.0
var tick_count := 0
var war_horn_cd := 0.0

var hero: Fighter = null
var hero_squad: Squad = null
var lus_squads: Array[Squad] = []
var rom_squads: Array[Squad] = []
var fighters: Array[Fighter] = []
var _side := {"lus": [] as Array[Fighter], "rom": [] as Array[Fighter]}   # the same men by side, in the order of `fighters`
var _leaders: Array[Fighter] = []
# R10-A: the men of each side by the square of the field they stand in: the first of a square, and who comes after whom.
# Made every third step; STALE_PX is more than anybody covers meanwhile, so whoever asks adds it to his reach and misses nobody.
const CELL := 48.0
# A crowd takes turns: with more people than these on the field each man and each band is stepped every second, or every third,
# step of the clock (every fourth, the very largest), by as much time as has gone by. Viriato in the player's hand, the missiles and the clock itself never wait.
const TURNS := [[130, 1], [260, 2], [400, 3], [100000, 4]]
const STALE_PX := 24.0
# R10-A.5: a man who came up to his place at full pace was pushed out of it by his neighbours and came again, several times a second.
const ARRIVE := 4.0         # he slows down over the last steps: px/s for every px he still has to go
const JOSTLE := 14.0        # px/s: standing, he does not shift his feet for less of a push than this
var _cols := 1
var _rows := 1
var _head := {"lus": PackedInt32Array(), "rom": PackedInt32Array()}
var _next := PackedInt32Array()
var _at := PackedVector2Array()     ## where each stood when the squares were made
var _push := PackedVector2Array()
var one_core := false     ## the crowd looks round one after another, as the test that compares the two asks
var hero_from := Vector2.ZERO     ## where Viriato stood a step ago: whoever draws him goes from there to where he is
var turns := 1            ## in how many turns everybody is stepped once
var beat := 0             ## how often that has happened; the same as tick_count when nobody has to wait
var _near: Array[PackedInt32Array] = []   # R5A: who stands near whom this step, so a crowd costs what it touches and not its square
var _touch: Array[PackedInt32Array] = []  # R5C: of those, the ones close enough to jostle him
var cart: Cart = null
var objects: Array[WorldObject] = []
var ambush_zones: Array[Dictionary] = []
var exits: Array[Dictionary] = []
var withdrawal_pos := Vector2.ZERO
var roman_exit := Vector2.ZERO
var wild := false   # R6A: they are no soldiers: quick on their feet, in no order, and soon gone when it goes badly
var hunt := false   # R5A: these Romans came for the company; they do not wait to be found
var objectives: Array[Dictionary] = []
var allow_extract_victory := true
var time_limit_s := 240.0
var mission_kind := ""
var mission_zone := Vector2.ZERO
var mission_radius := 72.0
var mission_required := 5
var mission_hold_s := 40.0
var mission_hold_progress := 0.0
var mission_lus_in_zone := 0
var mission_rom_in_zone := 0
var mission_outcome := ""
var raid: RaidWatch = null   ## V0.9a: camp raid rules, only for mission_kind "camp_raid"
var place: RefCounted = null ## R5B: VillageWatch ("village_defence") or FortWatch ("fort_assault"), the rules of the place fought over
var walls := false           ## R5C: something on the field that men cannot strike or push through: `built`, or a palisade
var _fence := {}             ## tile index -> what it cost to cross before the palisade stood on it
var prep_problem := ""       ## why the last place asked of `preparation_trigger` will not do
var deployment: Deployment = null  ## R5E: the company is still forming up; nothing moves until it lets go
var works := {}              ## R5E: kind -> how many of it the company brought ("stakes", "fire_roll")
var built := false           ## walls and houses all over the field: men find their way round them singly, and do not strike through them
var raid_extracted := 0  # orderly withdrawals AFTER the cart was seized
var raid_leader_extracted := false
var encounter_id := ""
var encounter_title := ""
var last_validation := {"ok": true, "errors": []}
var projectiles: Array[Projectile] = []
var fallen_horses: Array[Dictionary] = []   ## R10-A: {pos, left, side}, for whoever draws the field

var stats := {}
var campaign := false   ## a campaign battle (encounter data "campaign"): the band may break away at any time
var _road_len := 0.0
var _road_cum := PackedFloat32Array()

# Live direct-control inputs written by HybridMain each frame
var input_move := Vector2.ZERO
var input_aim_world := Vector2.ZERO
var input_sprint := false
var input_block := false
var _buf_attack_t := 0.0
var _buf_throw_t := 0.0
var _buf_dodge_t := 0.0
var _want_interact := false

## R10-A: how each kind of man is trained and equipped to fight (data/doctrine.json); "" is what nothing is said about.
static var _doctrine := {}
static func drill_of(kind: String) -> Dictionary:
	if _doctrine.is_empty(): _doctrine = JSON.parse_string(FileAccess.get_file_as_string("res://data/doctrine.json")).kinds
	return _doctrine.get(kind, _doctrine[""])

func _init(p_map: EaglesRoadMap, p_nav: Nav2D) -> void:
	map = p_map
	nav = p_nav
	_build_road_lut()

func _build_road_lut() -> void:
	_road_cum.clear()
	_road_len = 0.0
	_road_cum.append(0.0)
	for i in range(1, map.road_waypoints.size()):
		_road_len += map.road_waypoints[i - 1].distance_to(map.road_waypoints[i])
		_road_cum.append(_road_len)

func sample_road(dist: float) -> Dictionary:
	var d := clampf(dist, 0.0, _road_len)
	for i in range(1, _road_cum.size()):
		if d <= _road_cum[i] or i == _road_cum.size() - 1:
			var seg := maxf(_road_cum[i] - _road_cum[i - 1], 0.001)
			var u := clampf((d - _road_cum[i - 1]) / seg, 0.0, 1.0)
			var a := map.road_waypoints[i - 1]
			var b := map.road_waypoints[i]
			var dir := (b - a).normalized()
			return {"pos": a.lerp(b, u), "heading": atan2(dir.y, dir.x)}
	return {"pos": map.road_waypoints[0], "heading": 0.0}

func dispose() -> void:
	_drop_fence()
	if deployment != null:
		deployment.sim = null
	deployment = null
	for f in fighters:
		f.group = null
		f.target = null
		f.windup_target = null
		f.throw_target = null
	for sq in lus_squads:
		sq.members.clear()
		sq.target_squad = null
	for sq in rom_squads:
		sq.members.clear()
		sq.target_squad = null
	if hero_squad != null:
		hero_squad.members.clear()
		hero_squad.target_squad = null
	for p in projectiles:
		p.attacker = null
	if raid != null:
		raid.sim = null   # break the sim <-> raid reference cycle
	raid = null
	if place != null:
		place.sim = null
	place = null
	hero = null
	hero_squad = null
	lus_squads.clear()
	rom_squads.clear()
	fighters.clear()
	_side.lus.clear()
	_side.rom.clear()
	_leaders.clear()
	fallen_horses.clear()
	turns = 1
	beat = 0
	_near.clear()
	_next.clear()
	_touch.clear()
	objects.clear()
	ambush_zones.clear()
	exits.clear()
	objectives.clear()
	projectiles.clear()
	cart = null

## Backwards-compatible entry point for the original O Vau regression demonstration.
func start_skirmish(p_mode: int, p_seed := 147) -> Dictionary:
	return start_encounter(HybridEncounterAdapter.o_vau_encounter(map), p_mode, p_seed)

## Reusable multi-scenario entry point. Validates every deployment/interaction/exit position strictly
## without silently relocating invalid coordinates. Returns `{ok, errors}`.
func start_encounter(data: Dictionary, p_mode := ControlMode.MODE_B_HYBRID, p_seed := 147) -> Dictionary:
	dispose()
	_build_road_lut()
	last_validation = HybridEncounterAdapter.validate_encounter(data, map, nav)
	if not bool(last_validation.get("ok", false)):
		for err in last_validation.get("errors", []):
			push_error("HybridSim.start_encounter validation failed: %s" % str(err))
		ended = true
		return last_validation

	control_mode = p_mode
	seed_v = p_seed
	rng.seed = p_seed
	ended = false
	aftermath = {}
	sim_time = 0.0
	tick_count = 0
	war_horn_cd = 0.0
	_buf_attack_t = 0.0
	_buf_throw_t = 0.0
	_buf_dodge_t = 0.0
	_want_interact = false

	encounter_id = str(data.get("id", "encounter"))
	encounter_title = str(data.get("title", "Skirmish"))
	allow_extract_victory = bool(data.get("allow_extract_victory", true))
	campaign = bool(data.get("campaign", false))
	time_limit_s = float(data.get("time_limit_s", 240.0))
	# Mission rules are selected by the encounter adapter, never inferred from the map.
	mission_kind = str(data.get("mission_kind", ""))
	mission_zone = data.get("mission_zone", Vector2.ZERO)
	mission_radius = float(data.get("mission_radius", 72.0))
	mission_required = int(data.get("mission_required", 5))
	mission_hold_s = float(data.get("mission_hold_s", 40.0))
	mission_hold_progress = 0.0
	mission_lus_in_zone = 0
	mission_rom_in_zone = 0
	mission_outcome = ""
	raid_extracted = 0
	raid_leader_extracted = false

	exits.clear()
	for ex in data.get("exits", []):
		exits.append((ex as Dictionary).duplicate(true))
	withdrawal_pos = exits[0]["center"] if not exits.is_empty() else Vector2(160, 260)
	roman_exit = data.get("roman_exit", HybridEncounterAdapter._resolve_roman_exit(map))
	hunt = bool(data.get("hunt", false))
	wild = bool(data.get("wild", false))
	works = data.get("works", {"stakes": 1, "fire_roll": 1}).duplicate()
	objectives.clear()
	for obj in data.get("objectives", []):
		objectives.append((obj as Dictionary).duplicate(true))

	_spawn_from_encounter(data)
	raid = RaidWatch.new(self, data.get("raid", {})) if mission_kind == "camp_raid" else null
	built = mission_kind in ["camp_assault", "village_defence", "fort_assault"]
	walls = built
	match mission_kind:
		"village_defence": place = VillageWatch.new(self, data.village)
		"fort_assault": place = FortWatch.new(self, data.fort)
	# Applied once per encounter initialization. No damage or forced rout.
	var shock := float(data.get("shock", 0))
	if shock > 0:
		for squad in rom_squads:
			squad.morale = maxf(0, squad.morale - shock)
		for fighter in fighters:
			if fighter.side == "rom":
				fighter.morale = maxf(0, fighter.morale - shock)

	var lus_tot := 0
	var rom_tot := 0
	for f in fighters:
		if f.side == "lus": lus_tot += 1
		else: rom_tot += 1

	stats = {
		"encounter_id": encounter_id,
		"mode": "Mode A" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B",
		"lus_total": lus_tot,
		"lus_alive": lus_tot,
		"lus_dead": 0,
		"lus_extracted": 0,
		"lus_routed": 0,
		"rom_total": rom_tot,
		"rom_alive": rom_tot,
		"rom_dead": 0,
		"rom_routed": 0,
		"rom_panicked": 0,
		"hero_name": hero_squad.name,
		"hero_kills": 0,
		"hero_parries": 0,
		"hero_throws_hit": 0,
		"war_horns": 0,
		"cavalry_charges": 0,
		"cavalry_charge_started": 0,
		"cavalry_charge_disrupted": 0,
		"cavalry_repulsed": 0,
		"horn_allies_inspired": 0,
		"fire_roll_sprung": false,
		"ambush_strikes": 0,
		"cart_captured": false,
		"trap_sprung": false,
		"rock_trap_sprung": false,
		"brazier_lit": false,
		"verdict": "",
		"duration_s": 0.0,
	}

	_update_terrain_flags()
	return last_validation

func set_control_mode(p_mode: int) -> void:
	# Never carry a buffered direct-control action through a mode change.
	if p_mode != control_mode:
		_buf_attack_t = 0.0
		_buf_throw_t = 0.0
		_buf_dodge_t = 0.0
		_want_interact = false
	control_mode = p_mode
	stats["mode"] = "Mode A" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B"
	if hero != null and hero.alive:
		hero.blocking = false
		hero.vel = Vector2.ZERO
		hero_squad.selected = false
		hero_squad.path = PackedVector2Array()
		hero_squad.path_i = 0
		hero_squad.target_squad = null
		_reset_order_members(hero_squad)
		hero_squad.anchor = hero.pos
		hero_squad.goal_anchor = hero.pos
		hero_squad.order = "defend"

## R5C: the ground was laid out for the company. Allies form up beside it, on open ground away from the Romans.
func _seat_allies(data: Dictionary) -> void:
	# A small band takes five pixels a man; a large one stands in ranks and takes no more than half its diagonal.
	var room := func(n: int) -> float:
		var files := files_of(n, Formation2D.FormationType.LINE)
		return minf(n * 5.0, Vector2(files - 1, ceilf(n / float(files)) - 1.0).length() * 14.0)
	var foes: Array = data.get("romans", []).map(func(r): return [r.pos, 170.0 + room.call(r.roles.size())])
	var taken: Array = [[data.hero.pos, 26.0]]
	var middle: Vector2 = data.hero.pos
	for d in data.get("squads", []):
		if not d.has("ally"):
			taken.append([d.pos, 40.0 + room.call(d.roles.size())])
			middle = middle.lerp(d.pos, 1.0 / taken.size())
	var back: Vector2 = (middle - foes.reduce(func(sum, r): return sum + r[0], Vector2.ZERO) / maxf(foes.size(), 1.0)).normalized()
	for d in data.get("squads", []):
		if not d.has("ally"): continue
		var own: float = 24.0 + room.call(d.roles.size())
		var best := INF
		for ring in range(3, 60 if d.roles.size() > 20 else 26):
			for k in 16:
				var p := middle + back.rotated(k * TAU / 16.0) * ring * 16.0
				var cost := ring * 16.0 + absf(back.angle_to(p - middle)) * 24.0
				if cost >= best or not map.passable(p) or not map.reachable(p): continue
				if taken.any(func(t): return p.distance_to(t[0]) < own + t[1]) or foes.any(func(t): return p.distance_to(t[0]) < own + t[1]): continue
				if not nav.clear_line(p, p - back * 30.0) or nav.find_path(p, data.hero.pos).is_empty(): continue
				best = cost
				d.pos = p
		taken.append([d.pos, own])

func _spawn_from_encounter(data: Dictionary) -> void:
	var hdata: Dictionary = data["hero"]
	var hpos: Vector2 = hdata["pos"]
	var hhead := float(hdata.get("heading", 0.0))

	hero_squad = Squad.new()
	hero_squad.id = 0; hero_squad.key = 0; hero_squad.name = str(hdata.get("name", "Viriato")); hero_squad.side = "lus"; hero_squad.role = "viriato"
	hero_squad.anchor = hpos
	hero_squad.goal_anchor = hpos
	hero_squad.heading = hhead; hero_squad.target_heading = hhead

	var hrole := _norm_role(str(hdata.get("role", "viriato")))
	hero = _make_fighter(1, "lus", hrole, true, false, hero_squad, 0, hpos, hhead)
	if hrole == "viriato":
		hero.max_hp = float(hdata.get("max_hp", 165.0)); hero.hp = hero.max_hp
		hero.weapon = int(hdata.get("weapon", WeaponKind.FALCATA))
		hero.ammo = int(hdata.get("ammo", 5))
	hero.experience = clampi(int(hdata.get("experience", hero.experience)), 0, 3)
	_apply_campaign_warrior(hero, hdata)
	hero_squad.members.append(hero)
	hero_squad.morale = hero.morale
	hero_squad.morale_anchor = hero.morale
	fighters.append(hero)

	_seat_allies(data)
	var uid := 2
	for d: Dictionary in data.get("squads", []):
		var roles: Array = d.get("roles", [])
		var members: Array = d.get("members", [])   # campaign: one entry per real warrior, same order as roles
		if roles.is_empty(): continue
		var sq := Squad.new()
		sq.id = int(d.get("id", lus_squads.size() + 1))
		sq.key = int(d.get("key", lus_squads.size() + 1))
		sq.name = str(d.get("name", "Squad %d" % sq.key))
		var profile: Dictionary = d.get("profile", {})
		sq.specialty = str(profile.get("specialty", "mixed"))
		sq.training_tier = int(profile.get("tier", 0))
		sq.training_cap = sq.training_tier
		sq.service_average = float(profile.get("service", 0.0))
		sq.veterans = int(profile.get("veterans", 0))
		sq.side = "lus"
		sq.ally = str(d.get("ally", "village" if d.get("militia", false) else ""))
		sq.role = _norm_role(str(roles[0]))
		sq.anchor = d["pos"]
		sq.goal_anchor = sq.anchor
		sq.heading = float(d.get("heading", 0.0)); sq.target_heading = sq.heading
		sq.formation = int(d.get("formation", Formation2D.FormationType.LINE))
		sq.order = str(d.get("order", "defend"))
		sq.selected = (sq.key == 1)
		sq.files = int(d.get("files", 0))
		var slots := _compute_spaced_slots(roles.size(), sq.anchor, sq.heading, sq.formation, false, sq.files, sq.role)
		var exp_arr: Array = d.get("exp_levels", [])
		var sq_exp := int(d.get("experience", -1))
		for i in roles.size():
			var r_role := _norm_role(str(roles[i]))
			var f := _make_fighter(uid, "lus", r_role, false, false, sq, i, slots[i], sq.heading)
			if i < exp_arr.size():
				f.experience = clampi(int(exp_arr[i]), 0, 3)
			elif sq_exp >= 0:
				f.experience = clampi(sq_exp, 0, 3)
			elif i <= 1 and r_role in ["espadeiro", "lanceiro"]:
				f.experience = 2  # Mountain veteran front-rank fighters
			if i < members.size():
				_apply_campaign_warrior(f, members[i])
			sq.members.append(f)
			fighters.append(f)
			uid += 1
		if campaign and not sq.members.is_empty():
			var total_morale := 0.0
			for member in sq.members: total_morale += member.morale
			sq.morale = total_morale / float(sq.members.size())
			sq.morale_anchor = sq.morale
		lus_squads.append(sq)

	# If Wolves have no fit warriors, choose the first surviving band by default.
	if campaign and not lus_squads.is_empty() and not lus_squads.any(func(q): return q.selected):
		lus_squads[0].selected = true

	var cdata: Dictionary = data.get("cart", {})
	if not cdata.is_empty() and _road_len > 10.0:
		cart = Cart.new()
		cart.road_dist = float(cdata.get("road_dist", 475.0))
		cart.bundles = int(cdata.get("bundles", 3))
		var csr := sample_road(cart.road_dist)
		cart.pos = csr["pos"]; cart.heading = float(csr["heading"])

	var ruid := maxi(100, uid)     # R10-A: from 100 up as ever, but never a number one of a hundred companions already has
	for rd: Dictionary in data.get("romans", []):
		var roles: Array = rd.get("roles", [])
		if roles.is_empty(): continue
		var sq := Squad.new()
		sq.id = int(rd.get("id", 101 + rom_squads.size()))
		sq.name = str(rd.get("name", "Cohort"))
		sq.side = "rom"
		sq.role = _norm_role(str(roles[0]))
		sq.anchor = rd["pos"]
		sq.goal_anchor = sq.anchor
		sq.camp_post = sq.anchor
		sq.heading = float(rd.get("heading", PI)); sq.target_heading = sq.heading
		sq.formation = int(rd.get("formation", Formation2D.FormationType.LINE))
		sq.order = str(rd.get("order", "patrol"))
		sq.flank_side = float(rd.get("flank_side", 1.0))
		sq.raid_role = str(rd.get("raid_role", ""))
		sq.raid_tower = bool(rd.get("tower", false))
		sq.raid_sweep = float(rd.get("sweep", 0.0))
		for wp: Vector2 in rd.get("route", []): sq.raid_route.append(wp)
		sq.files = int(rd.get("files", 0))
		var slots := _compute_spaced_slots(roles.size(), sq.anchor, sq.heading, sq.formation, false, sq.files, sq.role)
		var has_off := bool(rd.get("officer", false))
		var exp_arr: Array = rd.get("exp_levels", [])
		var sq_exp := int(rd.get("experience", -1))
		var member_groups: Array = rd.get("member_groups", [])   # campaign: the request group of each man, in order
		for i in roles.size():
			var is_off := has_off and i == 0
			var r_role := _norm_role(str(roles[i]))
			var f := _make_fighter(ruid, "rom", r_role, false, is_off, sq, i, slots[i], sq.heading)
			if i < member_groups.size():
				f.roman_group_id = str(member_groups[i])
			if is_off:
				f.max_hp = 152.0; f.hp = 152.0
				f.experience = 3
			elif i < exp_arr.size():
				f.experience = clampi(int(exp_arr[i]), 0, 3)
			elif sq_exp >= 0:
				f.experience = clampi(sq_exp, 0, 3)
			elif r_role == "legionario":
				f.experience = 2 if i <= 2 else 1
			sq.members.append(f)
			fighters.append(f)
			ruid += 1
		if wild:
			sq.morale = WILD_HEART
			sq.morale_anchor = WILD_HEART
		rom_squads.append(sq)
	for t: Array in TURNS:
		if fighters.size() <= t[0]:
			turns = t[1]
			break
	_near.resize(fighters.size())
	_touch.resize(fighters.size())
	_push.resize(fighters.size())
	for i in fighters.size():
		var f := fighters[i]
		f.idx = i
		_side[f.side].append(f)
		if f.is_hero or f.is_officer: _leaders.append(f)

	var stood := PackedVector2Array()     # R6A.1: two bands posted side by side never begin on each other's feet
	for f in fighters:
		f.pos = _free_place(f.pos, f.pos, stood, stood.size())
		stood.append(f.pos)

	for z: Dictionary in data.get("ambush_zones", []):
		ambush_zones.append({"id": str(z.get("id", "")), "pos": z["pos"], "r": float(z.get("r", 54.0))})

	for od: Dictionary in data.get("objects", []):
		# Retired traps from older scenario payloads are not playable.
		if str(od.get("kind", "")) in ["log_trap", "rock_trap"]: continue
		var o := WorldObject.new()
		o.id = str(od.get("id", ""))
		o.kind = str(od.get("kind", ""))
		o.label = str(od.get("label", o.kind.to_upper()))
		o.pos = od["pos"]
		o.impact_pos = od.get("impact_pos", o.pos)
		o.radius = float(od.get("radius", 44.0))
		o.effect = (od.get("effect", {}) as Dictionary).duplicate(true)
		objects.append(o)

## A campaign warrior's own id, health, experience and kit on the fighter that stands for him. Kit power comes from
## world_rules.items through HybridCampaignAdapter: weapon -> damage dealt x(1+p), shield -> damage taken x(1-p),
## armour -> max hp x(1+p). A dictionary without "warrior_id" (the free skirmish) changes nothing.
func _apply_campaign_warrior(f: Fighter, w: Dictionary) -> void:
	if not w.has("warrior_id"):
		return
	f.warrior_id = str(w.warrior_id)
	# A bounded conversion retains the campaign's morale differences without
	# turning a recently hungry band into an automatic rout at deployment.
	f.morale = lerpf(75.0, 100.0, clampf(float(w.get("morale", 100.0)) / 100.0, 0.0, 1.0))
	f.morale_anchor = f.morale
	f.service_marks = Company.group_service(w)
	f.max_hp *= 1.0 + float(w.get("armor", 0.0))
	f.hp = maxf(1.0, f.max_hp * clampf(float(w.get("health", 100.0)) / 100.0, 0.0, 1.0))
	f.wounded = f.hp < f.max_hp * 0.42
	f.dmg_mult = (1.0 + float(w.get("weapon_power", 0.0))) * float(w.get("damage", 1.0))
	f.guard_mult = (1.0 - float(w.get("shield", 0.0))) * float(w.get("taken", 1.0))
	f.has_shield = bool(w.get("has_shield", true))
	f.block_bonus = float(w.get("block", 0.0))
	f.pierce = float(w.get("pierce", 0.0))
	f.stamina_mult = float(w.get("stamina", 1.0))
	f.speed_mult = float(w.get("speed", 1.0))
	f.throw_mult = float(w.get("throw", 1.0))
	f.ambush_mult = float(w.get("ambush", 1.0))
	f.javelins = bool(w.get("javelins", false))
	if f.javelins:
		f.ammo = int(w.get("ammo", 4))
	if w.has("experience"):
		f.experience = clampi(int(w.experience), 0, 3)

func _norm_role(r: String) -> String:
	if r == "fundibulario": return "fundeiro"
	return r

func _make_fighter(uid: int, side: String, role: String, is_h: bool, is_off: bool, sq: Squad, sidx: int, pos: Vector2, h: float) -> Fighter:
	var f := Fighter.new()
	f.id = uid; f.side = side; f.role = role; f.is_hero = is_h; f.is_officer = is_off
	f.group = sq; f.slot_idx = sidx
	f.pos = pos; f.heading = h; f.aim_dir = Vector2(cos(h), sin(h)); f.facing_left = cos(h) < 0.0
	f.strafe_sign = 1.0 if (uid % 2 == 0) else -1.0
	match role:
		"viriato":
			f.max_hp = 165.0; f.weapon = WeaponKind.FALCATA; f.ammo = 5; f.experience = 3
		"espadeiro":
			f.max_hp = 108.0; f.weapon = WeaponKind.FALCATA; f.experience = 1
		"lanceiro":
			f.max_hp = 118.0; f.weapon = WeaponKind.SPEAR; f.experience = 1
		"fundeiro":
			f.max_hp = 80.0; f.ammo = 20; f.experience = 1
		"legionario":
			f.max_hp = 110.0; f.weapon = WeaponKind.FALCATA; f.experience = 1
		"velite":
			f.max_hp = 76.0; f.ammo = 4; f.weapon = WeaponKind.SPEAR; f.experience = 1
		"equites", "ginete":
			f.max_hp = 108.0; f.weapon = WeaponKind.SPEAR; f.experience = 2
	if is_off:
		f.experience = 3
	_equip(f, role)
	f.hp = f.max_hp
	f.anim_t = float(uid % 7) * 0.25
	return f

## R10-A: what his kind is trained and equipped for.
func _equip(f: Fighter, kind: String) -> void:
	var d := drill_of(kind)
	f.drill = d.drill
	f.rough = d.rough
	f.pace = d.pace
	f.load = d.load
	if d.has("throws"):
		f.javelins = true
		f.ammo = int(d.throws.ammo)
		f.throw_reach = d.throws.reach
		f.throw_damage = d.throws.damage
		f.throw_pierce = d.throws.pierce
	if d.has("horse"):
		f.mounted = true
		f.horse_max = d.horse.strength
		f.horse_hp = f.horse_max
		f.horse_speed = d.horse.speed
		f.horse_sure = d.horse.sure

## The kind of foot soldier a horseman fights and looks like once his horse is dead.
static func afoot(f: Fighter) -> String:
	return f.role if f.mounted or f.role not in HORSE else str(drill_of(f.role).horse.afoot)

## A band of horse, for as long as most of it still rides.
func is_horse(sq: Squad) -> bool:
	if sq.role not in HORSE: return false
	var up := sq.alive_members()
	return up.filter(func(m: Fighter): return m.mounted).size() * 2 > up.size()

# ─────────────────────────── Direct Hero Actions (Mode B) ───────────────────────────

func queue_hero_attack() -> void:
	_buf_attack_t = 0.16

func queue_hero_throw() -> void:
	if hero == null or not hero.alive or hero.extracted: return
	if hero.ammo <= 0 or hero.stamina < HERO_JAVELIN_STAMINA:
		sfx_requested.emit("invalid", hero.pos)
		return
	_buf_throw_t = 0.16

func queue_hero_dodge() -> void:
	_buf_dodge_t = 0.16

## What the company brought (`works`) can be put out before the battle. R5E: as many of a kind as there are; one more moves the
## last. A place that will not do spends nothing.
## R5C: the stakes are a palisade. Nobody walks or strikes through it, missiles fly over it, and whoever is right beside it
## is slowed by the points. It stands at the angle it was given: the tiles under it are closed, to men and to the paths.
const STAKE_HALF_LENGTH := 48.0
const STAKE_ZONE_RADIUS := 20.0
const STAKE_SPEED_FACTOR := 0.65
const FIRE_PUSH_PX := 92.0

func prepare_rockfall(impact: Vector2) -> bool:
	return prepare_guerrilla("rock_trap", impact)

## `angle`: the way a palisade runs, in radians; left out, across the nearest road. `moving`: the work this one was until now.
func prepare_guerrilla(kind: String, impact: Vector2, angle := NAN, moving: WorldObject = null) -> bool:
	if moving == null: moving = _spare_work(kind)
	var trigger := preparation_trigger(kind, impact, angle, moving)
	if trigger == Vector2.INF:
		return false
	if moving != null: remove_preparation(moving)
	var trap := WorldObject.new()
	trap.id = "prepared_%s_%d" % [kind, tick_serial]
	tick_serial += 1
	trap.kind = kind
	trap.label = "Palisade" if kind == "stakes" else "Burning straw"
	trap.pos = trigger
	trap.impact_pos = impact
	trap.radius = 44.0
	trap.effect = {"prepared": true, "stall_s": 6.0}
	if kind == "stakes":
		trap.radius = STAKE_ZONE_RADIUS
		trap.effect["axis"] = stake_axis(impact, angle)
	objects.append(trap)
	_lay_fence()
	return true

## Pure placement query, shared by hover preview and commit.
## A refusal leaves its reason in `prep_problem` (English tr() key).
func preparation_trigger(kind: String, impact: Vector2, angle := NAN, moving: WorldObject = null) -> Vector2:
	if int(works.get(kind, 0)) <= 0:
		prep_problem = "You carry none of those."
		return Vector2.INF
	if moving == null: moving = _spare_work(kind)
	_lay_fence(moving)
	var at := _preparation_point(kind, impact, angle)
	if at != Vector2.INF and deployment != null:
		prep_problem = deployment.work_problem(kind, impact, at)
		if prep_problem != "": at = Vector2.INF
	_lay_fence()
	return at

var tick_serial := 0     ## names the works apart, so the screen knows a new one from the one that stood there

## With every work of a kind already out, the last of them is the one another placing moves.
func _spare_work(kind: String) -> WorldObject:
	var out := prepared_works(kind)
	return out.back() if out.size() >= int(works.get(kind, 0)) and not out.is_empty() else null

## The palisades that stand close the tiles under them; `without` one, as if it were not there.
func _lay_fence(without: WorldObject = null) -> void:
	_drop_fence()
	for o in prepared_works("stakes"):
		if o == without or o.used: continue
		for t in palisade_tiles(o.pos, o.effect.axis):
			if _fence.has(t): continue
			_fence[t] = map.cost[t]
			map.cost[t] = 0.0
	nav.ground_changed()
	walls = built or not _fence.is_empty()

func _preparation_point(kind: String, impact: Vector2, angle: float) -> Vector2:
	prep_problem = ""
	if ended or tick_count != 0 or hero == null or not hero.alive or hero.extracted:
		prep_problem = "Too late for that."
		return Vector2.INF
	if kind not in ["stakes", "fire_roll"]:
		return Vector2.INF
	if kind == "stakes":
		prep_problem = _palisade_problem(impact, stake_axis(impact, angle))
		return impact if prep_problem == "" else Vector2.INF
	if not map.reachable(impact):
		prep_problem = "Nobody can get there."
		return Vector2.INF
	if map.elevation_at(impact) >= 2:
		prep_problem = "That is the top of a ridge. Aim at the low ground beside it."
		return Vector2.INF
	# Find a reachable raised trigger beside the chosen low area. The road in
	# O Vau and Mountain Pass can be 140–200px from the nearest raised ledge.
	var trigger := Vector2.INF
	var candidates: Array[Dictionary] = []
	var lo := map.world_to_tile(impact - Vector2(220, 220))
	var hi := map.world_to_tile(impact + Vector2(220, 220))
	for ty in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			var point := map.tile_to_world(tx, ty)
			var distance := point.distance_to(impact)
			if distance < 48.0 or distance > 220.0 or not map.reachable(point) or map.elevation_at(point) < 2:
				continue
			if kind == "fire_roll" and not nav.clear_line(point, impact):
				continue
			var occupied := false
			for o in objects:
				if not bool(o.effect.get("prepared", false)) and point.distance_to(o.pos) < o.radius + 12.0:
					occupied = true
					break
			if occupied:
				continue
			candidates.append({"point": point, "score": hero.pos.distance_to(point) + 0.75 * distance})
	candidates.sort_custom(func(a, b): return a.score < b.score)
	for candidate in candidates:
		var point: Vector2 = candidate.point
		if not nav.find_path(hero.pos, point).is_empty():
			trigger = point
			break
	if trigger == Vector2.INF: trigger = _push_start(impact)
	if trigger == Vector2.INF: prep_problem = "No clear run to that spot."
	return trigger

## R5C: with no ridge to roll it from, the men push the ball by hand: a short run over level ground, from our side.
func _push_start(impact: Vector2) -> Vector2:
	var back := impact.direction_to(hero.pos)
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6]:
		var p := impact + back.rotated(turn) * FIRE_PUSH_PX
		if map.reachable(p) and map.elevation_at(p) >= map.elevation_at(impact) and nav.clear_line(p, impact) and not nav.find_path(hero.pos, p).is_empty():
			return p
	return Vector2.INF

## The tiles a palisade standing at `at` along `axis` closes, by index.
func palisade_tiles(at: Vector2, axis: Vector2) -> PackedInt32Array:
	var out := PackedInt32Array()
	var side := axis.orthogonal() * 3.0
	for i in range(-int(STAKE_HALF_LENGTH / 2.0), int(STAKE_HALF_LENGTH / 2.0) + 1):
		for off: Vector2 in [-side, side]:
			var t := map.world_to_tile(at + axis * i * 2.0 + off)
			var n := map.idx(t.x, t.y)
			if not out.has(n): out.append(n)
	return out

func _palisade_problem(at: Vector2, axis: Vector2) -> String:
	for i in range(-4, 5):
		var p := at + axis * i * (STAKE_HALF_LENGTH / 4.0)
		if not map.reachable(p): return "The whole length needs clear ground."
		if map.elevation_at(p) != map.elevation_at(at): return "The whole length needs level ground."
		for o in objects:
			if not bool(o.effect.get("prepared", false)) and p.distance_to(o.pos) < o.radius + 10.0:
				return "Something is in the way there."
	var tip := axis * STAKE_HALF_LENGTH
	for f in fighters:
		if f.alive and f.pos.distance_to(Geometry2D.get_closest_point_to_segment(f.pos, at - tip, at + tip)) < 16.0:
			return "Men are standing there."
	# Closed on both sides by rock or water it would end the battle before it began.
	var shut := palisade_tiles(at, axis)
	var open := nav.region_from(hero.pos, shut)
	var needed := PackedVector2Array([roman_exit])
	for f in fighters: needed.append(f.pos)
	for ex in exits: needed.append(ex.center)
	for p in needed:
		var t := map.world_to_tile(p)
		var n := map.idx(t.x, t.y)
		if map.cost[n] > 0.0 and open[n] == 0:
			return "That would close the only way through."
	return ""

func _drop_fence() -> void:
	for t: int in _fence: map.cost[t] = _fence[t]
	if not _fence.is_empty(): nav.ground_changed()
	_fence.clear()
	walls = built

## The way a palisade runs: as it was turned, or across the nearest road.
func stake_axis(p: Vector2, angle := NAN) -> Vector2:
	if not is_nan(angle): return Vector2.from_angle(angle)
	var axis := Vector2.DOWN
	var best := INF
	for i in range(1, map.road_waypoints.size()):
		var a: Vector2 = map.road_waypoints[i - 1]
		var b: Vector2 = map.road_waypoints[i]
		if a.is_equal_approx(b): continue
		var d := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if d < best:
			best = d
			axis = a.direction_to(b).orthogonal()
	return axis

## Beside the palisade everybody is slowed, ours and theirs. No damage.
func stake_speed_factor(p: Vector2) -> float:
	for o in objects:
		if o.kind != "stakes" or o.used: continue
		var axis: Vector2 = o.effect.get("axis", Vector2.DOWN)
		var offset := axis * STAKE_HALF_LENGTH
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, o.pos - offset, o.pos + offset)) <= STAKE_ZONE_RADIUS * STAKE_ZONE_RADIUS:
			return STAKE_SPEED_FACTOR
	return 1.0

## Takes a work back, the last one if none is named. False when there was none to take, or the battle has begun.
func remove_preparation(o: WorldObject = null) -> bool:
	if o == null: o = prepared_trap()
	if ended or tick_count != 0 or o == null or o.used: return false
	objects.erase(o)
	_lay_fence()
	return true

## What was put out before the battle, all of it or of one kind, in the order it was.
func prepared_works(kind := "") -> Array:
	return objects.filter(func(o): return bool(o.effect.get("prepared", false)) and (kind == "" or o.kind == kind))

func prepared_trap() -> WorldObject:
	var out := prepared_works()
	return null if out.is_empty() else out.back()

func horn_nearby_count() -> int:
	if hero == null or not hero.alive or hero.extracted:
		return 0
	var count := 0
	for f in fighters:
		if f.side == "lus" and not f.is_hero and f.alive and not f.extracted and f.pos.distance_squared_to(hero.pos) <= WAR_HORN_RADIUS * WAR_HORN_RADIUS:
			count += 1
	return count

func can_use_war_horn() -> bool:
	if ended or tick_count == 0 or hero == null or not hero.alive or hero.extracted or war_horn_cd > 0.0:
		return false
	if hero.stamina < WAR_HORN_STAMINA or hero.stagger_t > 0.0 or hero.windup_t > 0.0 or hero.throw_windup_t > 0.0 or hero.dodge_t > 0.0:
		return false
	return horn_nearby_count() > 0

## Leadership action: morale and stamina, never healing or extra attack damage.
## Rally uses the existing safe rejoin rules (one recovery per fighter).
func try_war_horn() -> bool:
	if not can_use_war_horn():
		return false
	war_horn_cd = WAR_HORN_COOLDOWN
	_consume_stamina(hero, WAR_HORN_STAMINA)
	hero.cooldown_t = maxf(hero.cooldown_t, 0.5)
	var affected := 0
	for sq in lus_squads:
		var eligible: Array[Fighter] = []
		for f in sq.alive_members():
			if f.pos.distance_squared_to(hero.pos) <= WAR_HORN_RADIUS * WAR_HORN_RADIUS:
				eligible.append(f)
		if eligible.is_empty():
			continue
		sq.morale = minf(100.0, sq.morale + 14.0 * float(eligible.size()) / float(sq.alive_count()))
		sq.wavering = sq.morale < 42.0
		for f in eligible:
			var bonus := 2.0 * float(sq.training_tier) if campaign and _has_steady_groupmate(f) else 0.0
			f.morale = minf(100.0, f.morale + 22.0 + bonus)
			_recover_stamina(f, 18.0)
			# Check current threats; a rally is not an instant get-out-of-combat button.
			f.foes_near = _count_side_near(f.pos, 56.0, "rom")
			_try_rally_fighter(f)
			_evaluate_fighter_composure(f)
			f.order_ack_t = 0.48
			fx_requested.emit({"kind": "horn_inspired", "pos": f.pos, "dir": Vector2.UP, "scale": 1.0})
			affected += 1
	stats["war_horns"] += 1
	stats["horn_allies_inspired"] += affected
	sfx_requested.emit("rally", hero.pos)
	fx_requested.emit({"kind": "horn_inspired", "pos": hero.pos, "dir": Vector2.UP, "scale": 1.5})
	return true

func queue_hero_interact() -> void:
	_want_interact = true

func toggle_hero_weapon() -> int:
	if hero == null or not hero.alive: return WeaponKind.FALCATA
	hero.weapon = WeaponKind.SPEAR if hero.weapon == WeaponKind.FALCATA else WeaponKind.FALCATA
	hero.combo_step = 0
	sfx_requested.emit("order", hero.pos)
	return hero.weapon

func nearest_interactable_for_hero() -> Dictionary:
	if hero == null or not hero.alive or hero.extracted: return {}
	for o in objects:
		if o.kind in ["stakes", "rock_trap", "log_trap"]: continue
		if o.kind == "withdrawal":
			var can_extract := bool(stats.get("cart_captured", false)) or (int(stats.get("rom_dead", 0)) + int(stats.get("rom_routed", 0)) >= (4 if cart == null else 8))
			if mission_kind == "raid_extract": can_extract = cart != null and cart.captured
			if not hero.panicking and hero.pos.distance_to(o.pos) <= o.radius and (can_extract or campaign):   # a campaign band may always break away
				return {"kind": o.kind, "label": o.label, "pos": o.pos, "obj": o}
			continue
		if not o.used and hero.pos.distance_to(o.pos) <= o.radius:
			return {"kind": o.kind, "label": o.label, "pos": o.pos, "obj": o}
	if cart != null and not cart.captured and not cart.escaped and not cart_by_hand() and hero.pos.distance_to(cart.pos) <= 44.0:
		if _count_side_near(cart.pos, 52.0, "rom") < 2:
			return {"kind": "cart", "label": "CART", "pos": cart.pos, "obj": null}
	return {}

## Allows Mode A players to press [E] to trigger a trap/object right beside any selected Lusitanian squad!
func try_squad_interact(squads: Array) -> bool:
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		var sc := sq.centroid()
		for o in objects:
			if o.used or o.kind in ["withdrawal", "stakes", "rock_trap", "log_trap"]: continue
			if sc.distance_to(o.pos) <= o.radius + 16.0:
				_activate_world_object(o, sq.alive_members()[0])
				return true
	return false

# ─────────────────────────── Tactical Commands (Both Modes A & B!) ───────────────────────────

func selected_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.selected and hero_squad.alive_count() > 0:
		out.append(hero_squad)
	for sq in lus_squads:
		if sq.selected and sq.alive_count() > 0:
			out.append(sq)
	return out

func select_all() -> void:
	for sq in lus_squads:
		if sq.alive_count() > 0: sq.selected = true
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.alive_count() > 0:
		hero_squad.selected = true

func select_squad_key(k: int, additive: bool) -> void:
	if k < 0:
		select_all()
		return
	var candidate: Squad = null
	if k == 0 and control_mode == ControlMode.MODE_A_TACTICAL:
		candidate = hero_squad
	else:
		for sq in lus_squads:
			if sq.key == k:
				candidate = sq
				break
	# Invalid/empty keys must not erase the current command selection.
	if candidate == null or candidate.alive_count() == 0:
		return
	if not additive:
		for sq in lus_squads: sq.selected = false
		if hero_squad != null: hero_squad.selected = false
	candidate.selected = not candidate.selected if additive else true

## R5C: the bands that mostly throw, or those that mostly fight hand to hand.
func select_kind(ranged: bool) -> void:
	var chosen := lus_squads.filter(func(q: Squad): return q.alive_count() > 0 and is_ranged(q) == ranged)
	if chosen.is_empty():
		_refuse(Vector2.ZERO, "No band of that kind is left.")
		return
	for sq in lus_squads: sq.selected = chosen.has(sq)
	if hero_squad != null: hero_squad.selected = false

func is_ranged(sq: Squad) -> bool:
	return sq.alive_members().filter(func(m: Fighter): return m.role in ["fundeiro", "velite"]).size() * 2 > sq.alive_count()

## Nothing was ordered: the men keep what they were doing, and the player hears why.
func _refuse(at: Vector2, reason: String) -> bool:
	sfx_requested.emit("invalid", at)
	order_refused.emit(reason, "")
	return false

func _ack_squads(squads: Array) -> Dictionary:
	var ids: Array[int] = []
	var origins: Array[Vector2] = []
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.order_pulse_t = 0.65
		ids.append(sq.id)
		origins.append(sq.centroid())
		for m in sq.alive_members():
			m.order_ack_t = 0.48
	return {"ids": ids, "origins": origins}

# A new deliberate order supersedes old pursuit and retreat paths.
func _reset_order_members(sq: Squad) -> void:
	sq.camp_march = false
	sq.stall_pos = Vector2.INF
	sq.stall_t = 0.0
	sq.stall_n = 0
	sq.ride = ""
	sq.ride_t = 0.0
	for m in sq.alive_members():
		m.shun = null
		if m.panicking:
			continue
		if m.target != null:
			m.target.attackers_count = maxi(0, m.target.attackers_count - 1)
		m.target = null
		m.detour_pt = Vector2.INF
		m.detour_cd = 0.0
		m.camp_goal = Vector2.INF
		m.camp_route.clear()
		m.camp_route_i = 0
		m.camp_repath = 0.0
		m.combat_angle = NAN
		m.flee_path = PackedVector2Array()
		m.flee_i = 0
		m.retreating = false
		m.has_goal = false
		m.windup_t = 0.0
		m.throw_windup_t = 0.0
		m.throwing = false
		m.guard_pause_t = 0.0

## Ambush hold is an explicit stance on player squads, not magical concealment.
## Enable on the selection as a group; an explicit attack/follow/retreat releases it.
func cmd_toggle_ambush(squads: Array) -> bool:
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq.side == "lus" and sq != hero_squad and sq.alive_count() > 0:
			active.append(sq)
	if active.is_empty(): return false
	var enable := active.any(func(q: Squad): return not q.ambush_hold)
	for sq in active:
		sq.ambush_hold = enable
		if enable:
			# Stop stale pursuit, cancel unreleased attacks and retain the current heading.
			sq.order = "defend"
			sq.anchor = sq.centroid()
			sq.goal_anchor = sq.anchor
			sq.target_heading = sq.heading
			sq.target_squad = null
			sq.path = PackedVector2Array()
			sq.path_i = 0
			sq.repath_cd = 0.0
			_reset_order_members(sq)
		var pos := sq.centroid()
		var ack := _ack_squads([sq])
		order_issued.emit({"kind": "ambush_hold" if enable else "ambush_release", "pos": pos, "heading": sq.heading, "squad_ids": ack["ids"], "origins": ack["origins"]})
	sfx_requested.emit("order_done" if enable else "order", active[0].centroid())
	return true

## V0.9a raid posture: sneak (slower, harder to see, self-defence only). Toggles the selected bands and Viriato's
## own; a band locked in melee cannot slip into stealth. Only meaningful in a raid, where perception exists.
func cmd_toggle_stealth(squads: Array) -> bool:
	if raid == null: return false
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq.side == "lus" and sq.alive_count() > 0 and not active.has(sq): active.append(sq)
	if hero_squad != null and hero_squad.alive_count() > 0 and not active.has(hero_squad): active.append(hero_squad)
	if active.is_empty(): return false
	var enable := active.any(func(q: Squad): return not q.stealth)
	var changed := false
	for sq in active:
		if enable and in_melee(sq): continue
		sq.stealth = enable
		changed = true
		var ack := _ack_squads([sq])
		order_issued.emit({"kind": "stealth_on" if enable else "stealth_off", "pos": sq.centroid(), "heading": sq.heading, "squad_ids": ack["ids"], "origins": ack["origins"]})
	sfx_requested.emit(("order_done" if enable else "order") if changed else "invalid", active[0].centroid())
	return changed

## Any member trading blows at arm's length (a stealthy band cannot stay hidden there).
func in_melee(sq: Squad) -> bool:
	for m in sq.alive_members():
		if m.hit_flash_t > 0.0: return true
		if m.target != null and m.target.alive and m.pos.distance_to(m.target.pos) < 40.0 and (m.windup_t > 0.0 or m.strike_anim_t > 0.0):
			return true
	if sq == hero_squad and hero != null and hero.alive and (hero.strike_anim_t > 0.0 or hero.hit_flash_t > 0.0):
		return true
	return false

func cmd_follow_hero(squads: Array) -> void:
	if hero == null or not hero.alive: return
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq == hero_squad or sq.alive_count() == 0: continue
		sq.ambush_hold = false
		sq.order = "follow"
		sq.target_squad = null
		sq.anchor = sq.centroid()
		sq.goal_anchor = sq.anchor
		sq.path = PackedVector2Array()
		sq.path_i = 0
		sq.repath_cd = 0.0
		_reset_order_members(sq)
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("order", hero.pos)
		order_feedback.emit(hero.pos, "follow")
		order_issued.emit({
			"kind": "follow",
			"pos": hero.pos,
			"heading": hero.heading,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})

# In a built camp a legal squad offset can land in a tent or stockpile.
# Search the nearby walkable ground instead of silently abandoning that squad.
# Real off-map clicks still fail, and the preview uses precisely this resolver.
func _check_order_destination(from: Vector2, desired: Vector2, center: Vector2) -> Dictionary:
	var chk := nav.validate_destination(from, desired)
	if chk.valid: return chk
	if built and map.in_bounds(map.world_to_tile(center).x, map.world_to_tile(center).y) and center.x >= 10 and center.y >= 10 and center.x <= map.width_px - 10 and center.y <= map.height_px - 10:
		for r: float in [10.0, 20.0, 30.0, 42.0]:
			for k in 12:
				var p := desired + Vector2.from_angle(k * TAU / 12.0) * r
				if not map.passable(p) or not map.reachable(p): continue
				chk = nav.validate_destination(from, p)
				if chk.valid: return chk
	return nav.validate_destination(from, center)

## Go there and hold: on the way the men fight only whoever bars it.
func cmd_move(squads: Array, dest: Vector2, heading := NAN) -> bool:
	return cmd_move_or_defend(squads, dest, heading, false)

## Stop, close ranks and hold this ground.
func cmd_hold(squads: Array) -> bool:
	var active: Array[Squad] = []
	var origins: Array[Vector2] = []
	var reserved: Array[Vector2] = []
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		var c := sq.centroid()
		if not (map.passable(c) and map.reachable(c)):      # scattered round a rock: they close on the man nearest the middle
			var near: Fighter = null
			for m in sq.alive_members():
				if near == null or m.pos.distance_squared_to(c) < near.pos.distance_squared_to(c): near = m
			c = near.pos
		var foe: Fighter = null
		for o: Fighter in _side.rom:
			if o.alive and not o.extracted and not o.panicking and o.lus_seen and o.pos.distance_to(c) < (260.0 if foe == null else foe.pos.distance_to(c)): foe = o
		sq.ambush_hold = false
		_reset_order_members(sq)
		_settle(sq, c)
		if foe != null: sq.target_heading = (foe.pos - c).angle()
		if built: _assign_camp_routes(sq, reserved, sq.target_heading)
		active.append(sq)
		origins.append(c)
	if active.is_empty(): return _refuse(Vector2.ZERO, "No band selected.")
	_ack_squads(active)
	sfx_requested.emit("order_done", origins[0])
	order_feedback.emit(origins[0], "defend")
	for i in active.size():
		order_issued.emit({"kind": "defend", "pos": origins[i], "heading": active[i].target_heading, "squad_ids": [active[i].id], "origins": [origins[i]]})
	return true

func _settle(sq: Squad, at: Vector2, heading := NAN) -> void:
	sq.order = "defend"
	sq.camp_march = false
	sq.target_squad = null
	sq.anchor = at
	sq.goal_anchor = at
	sq.target_heading = sq.heading if is_nan(heading) else heading
	sq.path = PackedVector2Array()
	sq.path_i = 0
	sq.stall_pos = Vector2.INF
	sq.stall_t = 0.0

const NO_WAY := {"Outside valley bounds": "That is off the field.", "Deep mountain stream": "Deep water: nobody can stand there.", "Sheer granite cliff": "Sheer rock: nobody can stand there.",
	"Granite crag": "Sheer rock: nobody can stand there.", "Blocked obstacle": "Something stands there already."}

func cmd_move_or_defend(squads: Array, dest: Vector2, heading := NAN, is_defend := true) -> bool:
	if squads.is_empty(): return _refuse(dest, "No band selected.")
	var why := ""
	var h := heading
	if is_nan(h):
		var c := Vector2.ZERO
		for sq: Squad in squads: c += sq.centroid()
		c /= float(squads.size())
		var dv := dest - c
		h = atan2(dv.y, dv.x) if dv.length() > 6.0 else squads[0].heading
	var right := Vector2(-sin(h), cos(h))
	var ok_squads: Array[Squad] = []
	var dest_pts: Array[Vector2] = []
	var reserved: Array[Vector2] = []
	var lats := _abreast(squads, right)
	for idx in squads.size():
		var sq: Squad = squads[idx]
		if sq.alive_count() == 0: continue
		var pt := dest + right * lats[idx]
		var chk := _check_order_destination(sq.centroid(), pt, dest)
		if not chk["valid"]:
			why = str(chk["reason"])
			continue
		sq.anchor = chk["point"] if chk["path"].is_empty() else sq.centroid()
		sq.goal_anchor = chk["point"]
		sq.target_heading = h
		sq.path = chk["path"]
		sq.path_i = 0
		sq.target_squad = null
		sq.order = "defend" if is_defend else "move"
		_reset_order_members(sq)
		if built:
			_assign_camp_routes(sq, reserved, h)
		ok_squads.append(sq)
		dest_pts.append(chk["point"])
	if not ok_squads.is_empty():
		var ack := _ack_squads(ok_squads)
		var kind := "defend" if is_defend else "move"
		sfx_requested.emit("order_done" if is_defend else "order", dest)
		order_feedback.emit(dest, kind)
		order_issued.emit({
			"kind": kind,
			"pos": dest,
			"heading": h,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
			"dests": dest_pts,
		})
		return true
	return _refuse(dest, str(NO_WAY.get(why, "No way to get there.")))

## R5C: attack always means attack. The Romans pointed at, or the nearest to each band when nobody stands near the pointer.
func cmd_attack_area(squads: Array, at_pos: Vector2) -> bool:
	return _cmd_attack(squads, roman_squad_at(at_pos), at_pos)

## The same from the button, where there is no pointer.
func cmd_attack_nearest(squads: Array) -> bool:
	return _cmd_attack(squads, null, Vector2.ZERO)

## The Roman group with a man (or its middle) nearest to a point of the ground, within `r`.
func roman_squad_at(p: Vector2, r := POINT_R) -> Squad:
	var best: Squad = null
	for rsq in _standing_romans():
		var d := rsq.centroid().distance_to(p)
		for m in rsq.alive_members(): d = minf(d, m.pos.distance_to(p))
		if d < r:
			r = d
			best = rsq
	return best

## Romans still fighting that the company knows of.
func _standing_romans() -> Array[Squad]:
	var out: Array[Squad] = []
	for rsq in rom_squads:
		if (not rsq.routed or not aftermath.is_empty()) and rsq.alive_members().any(func(m: Fighter): return m.lus_seen and (not m.panicking or not aftermath.is_empty())): out.append(rsq)
	return out

func _cmd_attack(squads: Array, pointed: Squad, at: Vector2) -> bool:
	if squads.is_empty(): return _refuse(at, "No band selected.")
	if _standing_romans().is_empty(): return _refuse(at, "No enemy in sight.")
	var by_target := {}
	var before := squads.map(func(q: Squad): return q.target_squad)
	var middle := Vector2.ZERO
	for sq: Squad in squads:
		sq.target_squad = null
		middle += sq.centroid() / float(squads.size())
	for i in squads.size():
		var sq: Squad = squads[i]
		if sq.alive_count() == 0: continue
		var found := _way_to_fight(sq, middle, pointed, squads)
		if found.is_empty():
			sq.target_squad = before[i]
			continue
		sq.ambush_hold = false
		sq.stealth = false
		_reset_order_members(sq)
		_set_on(sq, found)
		by_target.get_or_add(found.target, []).append(sq)
	if by_target.is_empty(): return _refuse(at, "No way to reach them.")
	for tgt: Squad in by_target:
		var ack := _ack_squads(by_target[tgt])
		var tc := tgt.centroid()
		order_feedback.emit(tc, "attack")
		order_issued.emit({"kind": "attack", "pos": tc, "heading": (tc - ack["origins"][0]).angle(), "squad_ids": ack["ids"], "origins": ack["origins"]})
	sfx_requested.emit("horn", (by_target.keys()[0] as Squad).centroid())
	return true

func _set_on(sq: Squad, found: Dictionary) -> void:
	sq.order = "attack"
	sq.target_squad = found.target
	sq.anchor = sq.centroid()
	sq.goal_anchor = found.point
	sq.path = found.route
	sq.path_i = 0
	sq.repath_cd = 0.75

## Whom a band goes for: `wanted` if there is a way to them, else the Romans nearest to `from` that it can walk to. It would
## rather help the bands in `with` with their Romans than open a fight of its own, until those are outnumbered two to one:
## bands spread one to each Roman group are beaten one by one. {} when there is nobody.
func _way_to_fight(sq: Squad, from: Vector2, wanted: Squad = null, with: Array = lus_squads, max_r := INF) -> Dictionary:
	var c := sq.centroid()
	var pick := _standing_romans().filter(func(q: Squad): return q == wanted or q.centroid().distance_to(from) <= max_r)
	var cost := {}
	for q: Squad in pick:
		var sent := 0
		var help := false
		for other in lus_squads:
			if other == sq or other.target_squad != q: continue
			sent += other.alive_count()
			help = help or other in with
		cost[q] = -INF if q == wanted else q.centroid().distance_to(from) + (160.0 if sent >= 2 * q.alive_count() else (-110.0 if help else 0.0))
	pick.sort_custom(func(a, b): return cost[a] < cost[b])
	for q: Squad in pick:
		var point := _attack_destination(q, c)
		var route := nav.find_path(c, point)
		if not route.is_empty(): return {"target": q, "point": point, "route": route}
	return {}

func _attack_destination(tgt: Squad, from: Vector2) -> Vector2:
	# A centroid can lie in an obstacle when its members straddle it.
	var center := tgt.centroid()
	if map.passable(center) and map.reachable(center):
		return center
	var best := center
	var best_d := INF
	for m in tgt.alive_members():
		var d := from.distance_squared_to(m.pos)
		if map.passable(m.pos) and map.reachable(m.pos) and d < best_d:
			best = m.pos
			best_d = d
	return best

func _nearest_exit_for(p: Vector2) -> Vector2:
	if exits.is_empty(): return withdrawal_pos
	var best: Vector2 = exits[0]["center"]
	var bd2 := p.distance_squared_to(best)
	for ex in exits:
		var c: Vector2 = ex["center"]
		var d2 := p.distance_squared_to(c)
		if d2 < bd2:
			bd2 = d2; best = c
	return best

func _inside_any_exit(p: Vector2) -> bool:
	for ex in exits:
		var r: Rect2 = ex.get("rect", Rect2())
		if r.size.x > 0.0 and r.has_point(p):
			return true
		if p.distance_to(ex["center"]) < 44.0:
			return true
	return p.distance_to(withdrawal_pos) < 44.0

func cmd_retreat(squads: Array) -> void:
	if squads.is_empty(): return
	var active: Array[Squad] = []
	var lead_exit := withdrawal_pos
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		var sc := sq.centroid()
		var ex_pt := _nearest_exit_for(sc)
		if active.is_empty(): lead_exit = ex_pt
		sq.ambush_hold = false
		sq.order = "retreat"
		sq.target_squad = null
		sq.goal_anchor = ex_pt
		sq.anchor = sc
		sq.path = nav.find_path(sc, ex_pt)
		sq.path_i = 0
		_reset_order_members(sq)
		for m in sq.alive_members():
			if m.panicking: continue
			m.retreating = true
			m.flee_path = PackedVector2Array()
			m.flee_i = 0
			anim_event.emit({"type": "disengage", "id": m.id, "side": m.side, "pos": m.pos, "dir": (ex_pt - m.pos).normalized()})
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("disengage", active[0].centroid())
		order_feedback.emit(lead_exit, "retreat")
		order_issued.emit({
			"kind": "retreat",
			"pos": lead_exit,
			"heading": atan2(lead_exit.y - active[0].centroid().y, lead_exit.x - active[0].centroid().x),
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})

func cycle_formation(squads: Array) -> int:
	if squads.is_empty(): return Formation2D.FormationType.LINE
	var nxt := (int(squads[0].formation) + 1) % 3
	var all_slots := PackedVector2Array()
	var active: Array[Squad] = []
	var reserved: Array[Vector2] = []
	if built:
		for f in fighters:
			if f.alive and not f.extracted and f.camp_goal != Vector2.INF and not squads.has(f.group):
				reserved.append(f.camp_goal)
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.formation = nxt
		sq.files = 0
		if built and sq.order in ["move", "defend"] and sq.alive_members().any(func(f): return f.camp_goal != Vector2.INF):
			# A formation change must replace the reserved slots as well.
			# Keep the original travel destination while marching.
			if not sq.camp_march:
				sq.goal_anchor = sq.centroid()
				sq.target_heading = sq.heading
			_assign_camp_routes(sq, reserved, sq.target_heading)
			for f in sq.alive_members(): all_slots.append(f.camp_goal)
		else:
			var sl := _compute_spaced_slots(sq.alive_count(), sq.centroid(), sq.heading, nxt, false, 0, sq.role)
			for p in sl: all_slots.append(p)
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("order_done", active[0].centroid())
		order_feedback.emit(active[0].centroid(), "form")
		order_issued.emit({
			"kind": "form",
			"pos": active[0].centroid(),
			"heading": active[0].heading,
			"form": nxt,
			"slots": all_slots,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})
	return nxt

func preview_formation(squads: Array, dest: Vector2, heading: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var right := Vector2(-sin(heading), cos(heading))
	var lats := _abreast(squads, right)
	for idx in squads.size():
		var sq: Squad = squads[idx]
		var lat := lats[idx]
		var chk := _check_order_destination(sq.centroid(), dest + right * lat, dest)
		var pt: Vector2 = chk["point"] if chk["valid"] else (dest + right * lat)
		out.append({
			"valid": chk["valid"],
			"anchor": pt,
			"heading": heading,
			"origin": sq.centroid(),
			"path": chk["path"],
			"slots": _compute_spaced_slots(maxi(sq.alive_count(), 1), pt, heading, sq.formation, false, sq.files, sq.role),
		})
	return out

## How far to the side of one point each of several bands goes: side by side, each as wide as it is, in the order they already
## stand in from left to right.
func _abreast(squads: Array, right: Vector2) -> PackedFloat32Array:
	var order := range(squads.size())
	if squads.all(func(q): return q.alive_count() <= SMALL_BAND):     # as they are numbered, and close: a pass is narrow
		return PackedFloat32Array(order.map(func(i): return (i - (squads.size() - 1) * 0.5) * 66.0))
	order.sort_custom(func(a, b): return squads[a].centroid().dot(right) < squads[b].centroid().dot(right))
	var wide := func(sq: Squad) -> float: return maxf(66.0, front_of(sq) + BAND_GAP)
	var x: float = squads.reduce(func(sum, q): return sum + wide.call(q), 0.0) * -0.5
	var out := PackedFloat32Array()
	out.resize(squads.size())
	for i in order:
		out[i] = x + wide.call(squads[i]) * 0.5
		x += wide.call(squads[i])
	return out

## How wide the front of a band is, in px.
func front_of(sq: Squad) -> float:
	return (files_of(sq.alive_count(), sq.formation, sq.files) - 1) * gap_of(sq.formation, sq.role, sq.alive_count()).y

## R10-A: the chosen bands drawn up along a line from `a` to `b`, which they face with `a` on their left: [{squad, at, heading,
## form, files, slots}]. Each gets a part of the front by its numbers, from two ranks deep down to eight; what does not fit goes
## into a line behind. Throwers stand ahead of the others, horsemen on the two wings, Viriato before the middle.
func line_up(squads: Array, a: Vector2, b: Vector2) -> Array:
	var right := (b - a).normalized()
	var heading := right.angle() - PI * 0.5
	var fwd := Vector2.from_angle(heading)
	var up := squads.filter(func(q): return q.alive_count() > 0)
	up.sort_custom(func(p, q): return p.centroid().dot(right) < q.centroid().dot(right))
	var horse := up.filter(func(q): return is_horse(q))
	var thrown := up.filter(func(q): return q != hero_squad and q not in horse and is_ranged(q))
	var hand := up.filter(func(q): return q != hero_squad and q not in horse and q not in thrown)
	if hand.is_empty():
		hand = thrown if not thrown.is_empty() else horse
		if thrown.is_empty(): horse = []
		thrown = []
	var out := []
	var middle := (a + b) * 0.5
	var long := a.distance_to(b)
	var ends := long * 0.5
	for rows: Array in [[hand, 0.0, -1.0], [thrown, 74.0, 1.0]]:
		if rows[0].is_empty(): continue
		var least: float = rows[0].reduce(func(sum, q): return sum + ceili(q.alive_count() / 8.0) * gap_of(q.formation, q.role, q.alive_count()).y + BAND_GAP, -BAND_GAP)
		var lines := clampi(ceili(least / maxf(long, 1.0)), 1, rows[0].size())
		var ahead: float = rows[1]
		for line in lines:
			var row: Array = []
			for i in rows[0].size():
				if i % lines == line: row.append(rows[0][i])
			var men: int = row.reduce(func(sum, q): return sum + q.alive_count(), 0)
			var free := long - BAND_GAP * (row.size() - 1)
			var x := 0.0
			var deep := 0.0
			var placed := []
			for q in row:
				var n: int = q.alive_count()
				var gap := gap_of(q.formation, q.role, q.alive_count())
				var files := clampi(roundi(free * n / men / gap.y) + 1, ceili(n / 8.0), maxi(1, ceili(n / 2.0)))
				var wide := (files - 1) * gap.y
				placed.append([q, x + wide * 0.5, files])
				x += wide + BAND_GAP
				deep = maxf(deep, ceili(n / float(files)) * gap.x)
			var total := x - BAND_GAP
			ends = maxf(ends, total * 0.5)
			for p in placed: out.append({"squad": p[0], "at": middle + right * (p[1] - total * 0.5) + fwd * (ahead - deep * 0.5 if rows[2] < 0.0 else ahead + deep * 0.5), "heading": heading, "form": p[0].formation, "files": p[2]})
			ahead += rows[2] * (deep + 60.0)
	var reach := {-1.0: ends, 1.0: ends}
	for i in horse.size():
		var q: Squad = horse[i]
		var side := -1.0 if i < horse.size() / 2.0 else 1.0
		var files := q.files if q.files > 0 else maxi(4, ceili(q.alive_count() / 3.0))     # horse stands three deep
		var half := (files - 1) * gap_of(q.formation, q.role, q.alive_count()).y * 0.5
		var out_by: float = reach[side] + half + BAND_GAP * 1.5
		reach[side] = out_by + half
		out.append({"squad": q, "at": middle + right * side * out_by, "heading": heading, "form": q.formation, "files": files})
	if hero_squad in up: out.append({"squad": hero_squad, "at": middle + fwd * 40.0, "heading": heading, "form": hero_squad.formation, "files": 0})
	for m in out: m["slots"] = _compute_spaced_slots(m.squad.alive_count(), m.at, heading, m.form, false, m.files, m.squad.role)
	return out

## They go and stand like that (`line_up`), and hold. False when none of them can.
func cmd_line_up(moves: Array) -> bool:
	var gone: Array = []
	for m: Dictionary in moves:
		var sq: Squad = m.squad
		if sq.alive_count() == 0: continue
		var chk := _check_order_destination(sq.centroid(), m.at, m.at)
		if not chk.valid: continue
		sq.formation = m.form
		sq.files = m.files
		sq.ambush_hold = false
		sq.anchor = chk.point if chk.path.is_empty() else sq.centroid()
		sq.goal_anchor = chk.point
		sq.target_heading = m.heading
		sq.path = chk.path
		sq.path_i = 0
		sq.target_squad = null
		sq.order = "move"
		_reset_order_members(sq)
		gone.append(sq)
	if gone.is_empty(): return _refuse(Vector2.ZERO if moves.is_empty() else moves[0].at, "No way to get there.")
	_ack_squads(gone)
	sfx_requested.emit("order", gone[0].goal_anchor)
	order_feedback.emit(gone[0].goal_anchor, "move")
	return true

## So many men more, or fewer, in the front rank, where they stand or on their way.
func cmd_widen(squads: Array, by: int) -> void:
	for sq: Squad in squads:
		var n := sq.alive_count()
		if n > 1: sq.files = clampi(files_of(n, sq.formation, sq.files) + by, 1, n)

## They turn where they stand.
func cmd_face(squads: Array, to: Vector2) -> void:
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		_reset_order_members(sq)
		_settle(sq, sq.centroid(), (to - sq.centroid()).angle())
	_ack_squads(squads)

# ─────────────────────────── Fixed-Step Update ───────────────────────────

func step(dt := FIXED_DT) -> void:
	if ended or deployment != null: return
	sim_time += dt
	tick_count += 1
	nav.look_for_changes()
	war_horn_cd = maxf(0.0, war_horn_cd - dt)

	for o in objects:
		if o.active_t > 0.0:
			var before := o.active_t
			o.active_t = maxf(0.0, o.active_t - dt)
			if o.kind == "fire_roll":
				_step_fire_roll(o, before)

	if hero != null: hero_from = hero.pos
	if control_mode == ControlMode.MODE_B_HYBRID and hero != null and hero.alive and not hero.extracted:
		_step_hero_direct(dt)

	# Every man and band thinks once in nine steps (0.15 s). R5C: not all on the same step, which a crowd made three times as
	# long as the others; the ground under them, the men by thirds and the orders each have their own.
	match tick_count % AI_STEPS:
		0:
			if raid != null and aftermath.is_empty(): raid.tick(AI_DT)
			if place != null and aftermath.is_empty(): place.tick(AI_DT)
			_squad_tick()
		2: _update_terrain_flags(0, 2)
		3: _men_tick(0)
		4: _update_terrain_flags(1, 2)
		5: _men_tick(1)
		7: _men_tick(2)

	_step_cart(dt)
	beat = tick_count / turns
	_step_bands(dt)
	_step_fighters(dt)
	_step_projectiles(dt)
	if place != null: place.step(dt)
	_update_mission(dt)
	if tick_count % turns == 0: _check_end()

## The bands whose turn it is.
func _step_bands(dt: float) -> void:
	var turn := tick_count % turns
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and turn == 0:
		_step_squad(hero_squad, dt * turns, true)
	for i in lus_squads.size():
		if i % turns == turn: _step_squad(lus_squads[i], dt * turns, true)
	for i in rom_squads.size():
		if (i + 1) % turns == turn: _step_squad(rom_squads[i], dt * turns, true)

func fire_roll_progress(o: WorldObject, active: float) -> float:
	return clampf((FIRE_ROLL_TRAVEL_S + FIRE_ROLL_BURN_S - active) / FIRE_ROLL_TRAVEL_S, 0.0, 1.0)

func fire_roll_pos(o: WorldObject) -> Vector2:
	return o.pos.lerp(o.impact_pos, fire_roll_progress(o, o.active_t)) if o.used else o.pos

## Only immediate, flammable neighbours of the resting ball may catch fire.
## This deterministic footprint is also used after burnout for scorch marks.
## No chain propagation; the existing fire-roll contact damage is unchanged.
func fire_roll_burn_tiles(o: WorldObject) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if o.kind != "fire_roll" or not o.used or fire_roll_progress(o, o.active_t) < 1.0:
		return result
	var center := map.world_to_tile(o.impact_pos)
	var heading := o.pos.direction_to(o.impact_pos)
	var neighbours: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
	neighbours.sort_custom(func(a, b): return Vector2(a).dot(heading) > Vector2(b).dot(heading))
	for offset in neighbours:
		var tile := center + offset
		if not map.in_bounds(tile.x, tile.y) or not map.passable_tile(tile.x, tile.y):
			continue
		if map.tile_kind(tile.x, tile.y) not in [EaglesRoadMap.TileKind.GRASS, EaglesRoadMap.TileKind.MEADOW, EaglesRoadMap.TileKind.HEATHER, EaglesRoadMap.TileKind.FOREST_FLOOR, EaglesRoadMap.TileKind.HIGH_GRASS]:
			continue
		if map.tile_to_world(tile.x, tile.y).distance_to(o.impact_pos) > FIRE_ROLL_CONTACT_R - 5.0:
			continue
		result.append(tile)
		if result.size() == 2:
			break
	return result

func rockfall_elapsed(o: WorldObject) -> float:
	return ROCKFALL_TRAVEL_S + ROCKFALL_SETTLE_S - o.active_t if o.used else 0.0

func _impact_rockfall(obj: WorldObject) -> void:
	var impact_pt := obj.impact_pos
	fx_requested.emit({"kind": "rock_avalanche", "pos": impact_pt, "dir": Vector2.DOWN, "scale": 1.75})
	sfx_requested.emit("trap_snap", impact_pt)
	if cart != null and cart.pos.distance_to(impact_pt) < 92.0:
		cart.stalled_t = maxf(cart.stalled_t, float(obj.effect.get("stall_s", 16.0)))
	for f in fighters:
		if not f.alive or f.extracted or f.pos.distance_to(impact_pt) > 88.0:
			continue
		if f.side != "rom" and not bool(obj.effect.get("prepared", false)):
			continue
		var push := (f.pos - impact_pt).normalized()
		f.knock_off += push * 20.0
		f.stagger_t = 1.80
		f.windup_t = 0.0
		f.cohesion = 0.0
		_shock_morale(f, 22.0)
		_damage_fighter(f, 24.0 if bool(obj.effect.get("prepared", false)) else 34.0, null, push)

func _step_fire_roll(o: WorldObject, before: float) -> void:
	var a := o.pos.lerp(o.impact_pos, fire_roll_progress(o, before))
	var b := fire_roll_pos(o)
	# Swept contact for the moving hazard; after the roll stops, the end patch
	# remains dangerous for a few seconds. Allies and enemies obey the same rule.
	for f in fighters:
		if not f.alive or f.extracted or o.contacted.has(f.id):
			continue
		var closest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(f.pos, a, b)
		if f.pos.distance_to(closest) > FIRE_ROLL_CONTACT_R:
			continue
		o.contacted[f.id] = true
		var dir := (f.pos - closest).normalized()
		f.knock_off += dir * 8.0
		f.stagger_t = maxf(f.stagger_t, 0.8)
		f.windup_t = 0.0
		f.throw_windup_t = 0.0
		f.throwing = false
		_shock_morale(f, 14.0)
		# Environmental damage is not a weapon strike or a kill for the hero.
		_damage_fighter(f, 17.0, null, dir)
		fx_requested.emit({"kind": "trap_trigger", "pos": f.pos, "dir": dir, "scale": 0.65})
	if cart != null and not o.cart_contact and not cart.escaped and not cart.captured:
		var closest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(cart.pos, a, b)
		if cart.pos.distance_to(closest) <= FIRE_ROLL_CONTACT_R + 14.0:
			o.cart_contact = true
			cart.stalled_t = maxf(cart.stalled_t, float(o.effect.get("stall_s", 6.0)))

## Everybody, or only every second man: a step of a large battle has no time for all of them.
func _update_terrain_flags(from := 0, every := 1) -> void:
	for i in range(from, fighters.size(), every):
		var f := fighters[i]
		if not f.alive or f.extracted: continue
		var t := map.world_to_tile(f.pos)
		var tk := map.tile_kind(t.x, t.y)
		f.in_ford = (tk == EaglesRoadMap.TileKind.FORD)
		f.on_high_ground = (map.elevation_at(f.pos) >= 2)

		# Ambush concealment for Lusitanians in groves / high forest cover
		if f.side == "lus":
			var in_grove := map.cover_at(f.pos) >= 0.45
			if not in_grove:
				for z in ambush_zones:
					if f.pos.distance_squared_to(z["pos"]) <= float(z["r"]) * float(z["r"]):
						in_grove = true; break
			var quiet := not f.running and f.strike_anim_t <= 0.0 and f.windup_t <= 0.0 and f.cooldown_t <= 0.25
			var rom_too_close := in_grove and quiet and f.group.foe_gap <= 56.0 and _count_steady("rom", f.pos, 56.0, 1) > 0
			var was_hidden := f.concealed
			f.concealed = in_grove and quiet and not rom_too_close
			if f.concealed:
				f.ambush_ready = true
				f.ambush_grace_t = 2.4
			elif was_hidden:
				f.ambush_grace_t = maxf(f.ambush_grace_t, 2.2)
		else:
			f.concealed = false

		# Coiled combat ready stance when enemy is within 108px
		f.in_combat = not f.panicking and f.group.foe_gap <= 108.0 and (f.foes_near > 0 or _count_steady("rom" if f.side == "lus" else "lus", f.pos, 108.0, 1) > 0)

# ─────────────────────────── Viriato Direct Action Feel (Mode B) ───────────────────────────

func _step_hero_direct(dt: float) -> void:
	var h := hero
	h.cooldown_t = maxf(0.0, h.cooldown_t - dt)
	h.strike_anim_t = maxf(0.0, h.strike_anim_t - dt)
	h.hit_flash_t = maxf(0.0, h.hit_flash_t - dt)
	h.hit_recoil_t = maxf(0.0, h.hit_recoil_t - dt)
	h.block_recoil_t = maxf(0.0, h.block_recoil_t - dt)
	h.parry_flash_t = maxf(0.0, h.parry_flash_t - dt)
	h.stagger_t = maxf(0.0, h.stagger_t - dt)
	h.dodge_t = maxf(0.0, h.dodge_t - dt)
	h.dodge_cd = maxf(0.0, h.dodge_cd - dt)
	h.order_ack_t = maxf(0.0, h.order_ack_t - dt)
	h.combo_reset_t = maxf(0.0, h.combo_reset_t - dt)
	h.morale_cd_t = maxf(0.0, h.morale_cd_t - dt)
	if h.ambush_grace_t > 0.0:
		h.ambush_grace_t = maxf(0.0, h.ambush_grace_t - dt)
		if h.ambush_grace_t <= 0.0 and not h.concealed:
			h.ambush_ready = false
	if h.combo_reset_t <= 0.0:
		h.combo_step = 0
	h.lunge_off = h.lunge_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 18.0))
	h.knock_off = h.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 12.0))

	var to_aim := input_aim_world - h.pos
	if to_aim.length_squared() > 4.0:
		h.aim_dir = to_aim.normalized()
		h.heading = atan2(h.aim_dir.y, h.aim_dir.x)
		h.facing_left = h.aim_dir.x < 0.0

	if _want_interact:
		_want_interact = false
		_try_hero_interact()
		if h.extracted: return

	_buf_attack_t = maxf(0.0, _buf_attack_t - dt)
	_buf_throw_t = maxf(0.0, _buf_throw_t - dt)
	_buf_dodge_t = maxf(0.0, _buf_dodge_t - dt)

	if _buf_dodge_t > 0.0 and h.dodge_cd <= 0.0 and h.stamina >= 16.0 and h.stagger_t <= 0.0:
		_buf_dodge_t = 0.0
		h.dodge_t = 0.21
		h.dodge_cd = 0.62
		# Dodge cancels both release animations; it cannot land a free melee hit.
		h.windup_t = 0.0
		h.throw_windup_t = 0.0
		h.throwing = false
		_consume_stamina(h, 16.0)
		h.dodge_dir = input_move.normalized() if input_move.length_squared() > 0.05 else -h.aim_dir
		fx_requested.emit({"kind": "dust", "pos": h.pos, "dir": -h.dodge_dir, "scale": 1.25})
		sfx_requested.emit("disengage", h.pos)
		anim_event.emit({"type": "disengage", "id": h.id, "side": h.side, "pos": h.pos, "dir": h.dodge_dir})

	var can_block := input_block and h.stagger_t <= 0.0 and h.dodge_t <= 0.0 and h.windup_t <= 0.0 and h.throw_windup_t <= 0.0 and h.stamina >= 4.0
	if can_block:
		if not h.blocking:
			h.blocking = true
			h.block_hold_t = 0.0
		else:
			h.block_hold_t += dt
	else:
		h.blocking = false
		h.block_hold_t = 0.0

	if _buf_attack_t > 0.0 and h.cooldown_t <= 0.0 and h.windup_t <= 0.0 and h.throw_windup_t <= 0.0 and h.stagger_t <= 0.0 and h.dodge_t <= 0.0:
		_buf_attack_t = 0.0
		h.blocking = false
		h.windup_weapon = h.weapon
		h.windup_dir = h.aim_dir
		var f_mult := 1.20 if h.fatigue_tier == 2 else (1.08 if h.fatigue_tier == 1 else 1.0)
		if h.weapon == WeaponKind.FALCATA:
			h.windup_heavy = (h.combo_step == 2)
			h.windup_max = (0.13 if h.windup_heavy else 0.08) * f_mult
			h.windup_t = h.windup_max
			_consume_stamina(h, 14.0 if h.windup_heavy else 8.0)
		else:
			h.windup_heavy = false
			h.windup_max = 0.11 * f_mult
			h.windup_t = h.windup_max
			_consume_stamina(h, 10.0)
		anim_event.emit({"type": "attack_windup", "id": h.id, "side": h.side, "role": h.role, "weapon": h.windup_weapon, "heavy": h.windup_heavy, "pos": h.pos, "dir": h.windup_dir, "dur": h.windup_max})

	if h.windup_t > 0.0:
		if h.stagger_t > 0.0:
			h.windup_t = 0.0
		else:
			h.windup_t -= dt
			if h.windup_t <= 0.0:
				_execute_hero_melee()

	# Earlier throw anticipation window (Astra V0.5 frames 0..3 before ammo decrement on release!)
	if _buf_throw_t > 0.0 and h.ammo > 0 and h.stamina >= HERO_JAVELIN_STAMINA and h.cooldown_t <= 0.0 and h.windup_t <= 0.0 and h.throw_windup_t <= 0.0 and h.stagger_t <= 0.0 and h.dodge_t <= 0.0:
		_buf_throw_t = 0.0
		h.blocking = false
		h.throw_dir = h.aim_dir
		h.throw_windup_max = THROW_WINDUP_HERO_S
		h.throw_windup_t = h.throw_windup_max
		h.throwing = true
		_consume_stamina(h, HERO_JAVELIN_STAMINA)
		anim_event.emit({"type": "throw_windup", "id": h.id, "side": h.side, "role": h.role, "kind": "javelin", "pos": h.pos, "dir": h.throw_dir, "dur": h.throw_windup_max, "ammo": h.ammo})

	if h.throw_windup_t > 0.0:
		if h.stagger_t > 0.0:
			h.throw_windup_t = 0.0
			h.throwing = false
		else:
			h.throw_dir = h.aim_dir
			h.throw_windup_t -= dt
			if h.throw_windup_t <= 0.0:
				_release_hero_throw()

	# R4: he used to win his breath back faster than he spent it, sword arm still going. Like everybody else, he now
	# recovers between blows, and more slowly with a Roman in his face.
	var breath := 0.0 if h.cooldown_t > 0.0 or h.windup_t > 0.0 or h.throw_windup_t > 0.0 else (0.5 if h.foes_near > 0 else 1.0)
	var desired_v := Vector2.ZERO
	if h.dodge_t > 0.0:
		desired_v = h.dodge_dir * 260.0
		h.running = true
	elif h.stagger_t <= 0.0:
		var mv := input_move
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var sprinting := input_sprint and not h.blocking and h.stamina > 8.0
			var sp := 165.0 if sprinting else (64.0 if h.blocking else 114.0)
			if h.wounded: sp *= 0.88
			if h.fatigue_tier == 2: sp *= 0.82
			elif h.fatigue_tier == 1: sp *= 0.93
			sp *= map.speed_factor_at(h.pos)
			if h.in_ford: sp *= 0.84
			desired_v = mv * sp
			h.running = sprinting
			if sprinting:
				_consume_stamina(h, 16.0 * dt)
			else:
				_recover_stamina(h, 13.0 * breath * dt)
		else:
			h.running = false
			_recover_stamina(h, (10.0 if h.blocking else 22.0) * breath * dt)

	if raid != null and hero_squad != null and hero_squad.stealth:
		desired_v *= float(raid.t.stealth_speed)
		h.running = false
	if raid != null and hero_squad != null and hero_squad.raid_escort > 0:
		desired_v *= float(raid.t.escort_speed)
	h.vel =h.vel.lerp(desired_v * stake_speed_factor(h.pos), 1.0 - exp(-dt * 20.0))
	var np := _slide_passable(h.pos, h.pos + h.vel * dt)
	var displacement := np - h.pos
	var moved := displacement.length()
	h.vel = displacement / dt
	h.pos = np
	if moved > 0.08:
		h.anim_t += moved / (16.8 if h.running else 17.3)
		if h.vel.length_squared() > 144.0:
			h.foot_dust_t += dt
			if h.foot_dust_t >= (0.18 if h.running else 0.40):
				h.foot_dust_t = 0.0
				fx_requested.emit({"kind": "splash" if h.in_ford else "dust", "pos": h.pos, "dir": -h.vel.normalized(), "scale": 0.72 if h.running else 0.55})

func _release_hero_throw() -> void:
	var h := hero
	if h == null: return
	h.throwing = false
	if not h.alive or h.extracted or h.ammo <= 0: return
	var dir := h.throw_dir
	h.ammo -= 1
	h.cooldown_t = HERO_JAVELIN_COOLDOWN * (1.22 if h.fatigue_tier == 2 else 1.0)
	h.strike_anim_t = 0.24
	h.strike_dir = dir
	h.lunge_off = dir * 6.0
	var is_ambush := h.ambush_ready
	h.ambush_ready = false
	var p := Projectile.new()
	p.from = h.pos
	p.pos = h.pos + dir * 8.0
	p.vel = dir * (HERO_JAVELIN_HIGH_SPEED if h.on_high_ground else HERO_JAVELIN_SPEED)
	p.side = "lus"
	p.kind = "javelin"
	p.dmg = (HERO_JAVELIN_HIGH_DAMAGE if h.on_high_ground else HERO_JAVELIN_DAMAGE) * (1.30 if is_ambush else 1.0)
	# Fatigue already weakens melee; a tired arm now also weakens a throw.
	if h.fatigue_tier == 2: p.dmg *= 0.80
	elif h.fatigue_tier == 1: p.dmg *= 0.90
	p.high_ground = h.on_high_ground
	p.ambush_shot = is_ambush
	p.max_t = HERO_JAVELIN_HIGH_FLIGHT_S if h.on_high_ground else HERO_JAVELIN_FLIGHT_S
	p.arc_h = 12.0
	p.attacker = h
	projectiles.append(p)
	sfx_requested.emit("sling", h.pos)
	fx_requested.emit({"kind": "thrust", "pos": h.pos + dir * 12.0, "dir": dir, "scale": 1.25})
	anim_event.emit({"type": "throw_release", "id": h.id, "side": h.side, "role": h.role, "kind": "javelin", "pos": h.pos, "dir": dir, "ammo": h.ammo})

func _execute_hero_melee() -> void:
	var h := hero
	var dir := h.windup_dir
	var is_spear := (h.windup_weapon == WeaponKind.SPEAR)
	var reach := 52.0 if is_spear else (40.0 if h.windup_heavy else 35.0)
	var half_cone := 0.50 if is_spear else (1.14 if h.windup_heavy else 0.96)
	var base_dmg: float = HERO_SPEAR_DAMAGE if is_spear else (HERO_BLOWS[2] if h.windup_heavy else HERO_BLOWS[mini(h.combo_step, 1)])
	if h.fatigue_tier == 2: base_dmg *= 0.70
	elif h.fatigue_tier == 1: base_dmg *= 0.90
	if h.on_high_ground: base_dmg *= 1.15
	var is_ambush := h.ambush_ready
	if is_ambush:
		base_dmg *= 1.35
		h.ambush_ready = false

	h.strike_anim_t = 0.26
	h.strike_dir = dir
	var cd_f := 1.28 if h.fatigue_tier == 2 else (1.10 if h.fatigue_tier == 1 else 1.0)
	h.cooldown_t = (0.34 if is_spear else (0.38 if h.windup_heavy else 0.24)) * cd_f
	h.lunge_off = dir * (13.0 if is_spear else (15.0 if h.windup_heavy else 9.0))
	h.pos = _slide_passable(h.pos, h.pos + dir * (8.0 if h.windup_heavy else 5.0))
	anim_event.emit({"type": "attack_release", "id": h.id, "side": h.side, "role": h.role, "weapon": h.windup_weapon, "heavy": h.windup_heavy, "pos": h.pos, "dir": dir})

	if not is_spear:
		h.combo_step = (h.combo_step + 1) % 3
		h.combo_reset_t = 0.95

	var fx_kind := "hero_spear" if is_spear else ("hero_heavy" if h.windup_heavy else "hero_slash")
	fx_requested.emit({"kind": fx_kind, "pos": h.pos + dir * (reach * 0.45), "dir": dir, "scale": 1.38 if h.windup_heavy else 1.12, "flip": h.combo_step == 2, "ambush": is_ambush})

	# The blow belongs to the man nearest the aim. The rest of the arc catches what is left of it and keeps its feet.
	var struck := []
	for f in fighters:
		if f.side == "lus" or not f.alive or f.extracted: continue
		var to_f := f.pos - h.pos
		var d := to_f.length()
		if d > reach or d < 0.1: continue
		var ang := absf(angle_difference(atan2(dir.y, dir.x), atan2(to_f.y, to_f.x)))
		if ang > half_cone and d > 16.0: continue
		struck.append([d * (1.0 + ang), f.id, f, to_f / d])
	struck.sort_custom(func(a, b): return a[1] < b[1] if a[0] == b[0] else a[0] < b[0])
	for i in mini(struck.size(), 1 if is_spear else HERO_CLEAVE.size()):
		var f: Fighter = struck[i][2]
		var atk_dir: Vector2 = struck[i][3]
		var arc := _classify_arc(f, atk_dir)
		var blocked := false
		if arc == "front" and f.role in ["legionario", "lanceiro", "espadeiro"] and f.stagger_t <= 0.0 and not f.panicking and not h.windup_heavy and f.stamina >= 6.0:
			var bch := _compute_block_chance(f, h, arc, is_spear)
			blocked = rng.randf() < bch * 0.85
		var dmg: float = base_dmg * HERO_CLEAVE[i]
		if blocked:
			dmg *= 0.16
		elif arc == "rear":
			dmg *= 1.42
		elif arc == "flank":
			dmg *= 1.22
		elif is_spear:
			dmg *= 0.92
		if f.cohesion > 0.0 and arc == "front":
			dmg *= (1.0 - f.cohesion * 0.16)
		if f.support_allies == 0 and f.foes_near >= 2:
			dmg *= 1.22
		if f.stagger_t > 0.0:
			dmg *= 1.38
		if f.in_ford:
			dmg *= 1.12

		var kb := 16.0 if h.windup_heavy else (13.0 if is_spear else 9.0)
		if blocked:
			f.knock_off += dir * 4.5
			f.block_recoil_t = 0.20
			_consume_stamina(f, 8.5 * (1.0 - f.cohesion * 0.25))
			fx_requested.emit({"kind": "shield_block", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.15})
			sfx_requested.emit("shield_block", f.pos)
			anim_event.emit({"type": "block_impact", "id": f.id, "attacker_id": h.id, "side": f.side, "pos": f.pos, "dir": dir, "chip_dmg": dmg, "cohesive": f.cohesion >= 0.45})
		else:
			f.knock_off += dir * kb * HERO_CLEAVE[i]
			f.pos = _slide_passable(f.pos, f.pos + dir * (kb * 0.45 * HERO_CLEAVE[i]))
			var stg := 0.48 if (h.windup_heavy or arc == "rear") else 0.26
			if i == 0 and (f.poise_t <= 0.0 or h.windup_heavy or arc == "rear"):   # never a chain of cuts nobody can answer
				f.stagger_t = maxf(f.stagger_t, stg)
				f.poise_t = HERO_POISE_S
				f.windup_t = 0.0
				f.throw_windup_t = 0.0
				f.throwing = false
				anim_event.emit({"type": "stagger", "id": f.id, "pos": f.pos, "dir": dir, "dur": stg})
			var mor_hit := 14.0 if is_ambush else (12.0 if arc == "rear" else (8.0 if arc == "flank" or h.windup_heavy else 4.5))
			_shock_morale(f, mor_hit * HERO_CLEAVE[i])
			if is_ambush:
				stats["ambush_strikes"] += 1
			fx_requested.emit({"kind": "flank_crit" if (h.windup_heavy or is_ambush or arc != "front") else "slash", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.3 if h.windup_heavy else 1.05})
			sfx_requested.emit("crit_cleave" if (h.windup_heavy or is_ambush or arc == "rear") else "clash", f.pos)
		_damage_fighter(f, dmg, h, dir)

	if struck.is_empty():
		sfx_requested.emit("sling", h.pos)

func _try_hero_interact() -> void:
	var hit := nearest_interactable_for_hero()
	if hit.is_empty(): return
	var k := str(hit["kind"])
	if k == "cart":
		_take_cart()
		order_issued.emit({"kind": "interact", "subkind": "cart", "pos": cart.pos, "heading": 0.0, "squad_ids": [], "origins": [hero.pos]})
		return
	var obj: WorldObject = hit["obj"]
	if obj != null:
		_activate_world_object(obj, hero)

func _take_cart() -> void:
	cart.captured = true
	cart.moving = false
	stats["cart_captured"] = true
	fx_requested.emit({"kind": "rally_wave", "pos": cart.pos, "dir": Vector2.UP, "scale": 1.3})
	sfx_requested.emit("loot", cart.pos)

## R4: in a campaign raid the sacks have to come off the cart. A band that ran at it, touched it and ran home used to win in
## eight seconds without a fight; now somebody must keep the escort off while the others load up. More hands, less time.
func cart_by_hand() -> bool:
	return campaign and mission_kind == "raid_extract" and cart != null and not cart.captured and not cart.escaped

func _unload_cart(dt: float) -> void:
	if not cart_by_hand() or _count_side_near(cart.pos, 52.0, "rom") >= 2: return
	if int(stats.get("rom_alive", 1)) == 0 and int(stats.get("lus_alive", 0)) > 0:     # R5C: with nobody left to guard it the drivers run; it used to roll off a field we had won
		_take_cart()
		return
	var hands := _count_side_near(cart.pos, 60.0, "lus")
	if hands == 0: return
	cart.unload_t += dt * clampf(hands / 4.0, 0.34, 1.25)
	if cart.unload_t >= CART_UNLOAD_S:
		_take_cart()

func _activate_world_object(obj: WorldObject, actor: Fighter) -> void:
	if obj.kind in ["log_trap", "rock_trap", "stakes"]: return
	if obj.kind == "withdrawal":
		if actor != null and actor.is_hero:
			_extract_orderly(actor)
			if (campaign or mission_kind in ["raid_extract", "camp_raid"]) and control_mode == ControlMode.MODE_B_HYBRID:
				set_control_mode(ControlMode.MODE_A_TACTICAL)
			sfx_requested.emit("disengage", obj.pos)
			order_issued.emit({"kind": "interact", "subkind": "withdrawal", "pos": obj.pos, "heading": PI, "squad_ids": [], "origins": [actor.pos]})
		return
	if obj.used: return
	obj.used = true
	obj.active_t = 2.0
	order_issued.emit({"kind": "interact", "subkind": obj.kind, "pos": obj.pos, "heading": 0.0, "squad_ids": [], "origins": [actor.pos if actor != null else obj.pos]})

	if obj.kind == "javelins":
		if hero != null and hero.alive:
			hero.ammo = mini(8, hero.ammo + 4)
			hero.stamina = 100.0
			hero.hp = minf(hero.max_hp, hero.hp + 22.0)
		fx_requested.emit({"kind": "order_complete", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.15})
		sfx_requested.emit("loot", obj.pos)
	elif obj.kind == "fire_roll":
		stats["fire_roll_sprung"] = true
		obj.active_t = FIRE_ROLL_TRAVEL_S + FIRE_ROLL_BURN_S
		obj.contacted.clear()
		obj.cart_contact = false
		sfx_requested.emit("trap_snap", obj.pos)
		fx_requested.emit({"kind": "trap_trigger", "pos": obj.pos, "dir": (obj.impact_pos - obj.pos).normalized(), "scale": 1.1})
	elif obj.kind == "brazier":
		stats["brazier_lit"] = true
		fx_requested.emit({"kind": "rally_wave", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.65})
		sfx_requested.emit("rally", obj.pos)
		for sq in lus_squads:
			sq.morale = 100.0
			sq.wavering = false
			sq.routed = false
			for m in sq.alive_members():
				m.morale = 100.0
				m.wavering = false
				m.panicking = false
				m.stamina = 100.0
				m.hp = minf(m.max_hp, m.hp + 18.0)
		for rsq in rom_squads:
			if not rsq.routed:
				rsq.morale = maxf(0.0, rsq.morale - 12.0)

# ─────────────────────────── V3 Stamina, Fatigue, Experience & Cohesion Helpers ───────────────────────────

func _exp_block_bonus(exp_lvl: int) -> float:
	match exp_lvl:
		0: return -0.06
		1: return 0.04
		2: return 0.12
		_: return 0.20

func _exp_stamina_mult(exp_lvl: int) -> float:
	match exp_lvl:
		0: return 1.24
		1: return 1.00
		2: return 0.85
		_: return 0.72

func _exp_morale_mult(exp_lvl: int) -> float:
	match exp_lvl:
		0: return 1.28
		1: return 1.00
		2: return 0.78
		_: return 0.62

func _exp_dmg_mult(exp_lvl: int) -> float:
	match exp_lvl:
		0: return 0.86
		1: return 1.00
		2: return 1.08
		_: return 1.16

func _consume_stamina(f: Fighter, base_cost: float) -> void:
	if f == null or not f.alive: return
	var gear_m := f.load * (1.0 + 0.35 * f.rough * f.broken)     # heavy kit wears a man out sooner among roots and rocks
	var cost := base_cost * _exp_stamina_mult(f.experience) * gear_m * f.stamina_mult
	f.stamina = maxf(0.0, f.stamina - cost)
	_update_fatigue_tier(f)

func _recover_stamina(f: Fighter, amount: float) -> void:
	if f == null or not f.alive: return
	f.stamina = minf(100.0, f.stamina + amount)
	_update_fatigue_tier(f)

func _update_fatigue_tier(f: Fighter) -> void:
	var nxt := 0
	if f.stamina < FATIGUE_EXHAUSTED:
		nxt = 2
	elif f.stamina < FATIGUE_WINDED:
		nxt = 1
	if nxt != f.fatigue_tier:
		f.fatigue_tier = nxt
		anim_event.emit({"type": "fatigue_changed", "id": f.id, "tier": nxt, "stamina": snappedf(f.stamina, 0.5)})

func _classify_arc(defender: Fighter, attack_dir: Vector2) -> String:
	var fwd := Vector2(cos(defender.heading), sin(defender.heading))
	var dot := fwd.dot(-attack_dir)
	if dot >= ARC_FRONT_MIN_DOT:
		return "front"
	elif dot >= ARC_FLANK_MIN_DOT:
		return "flank"
	return "rear"

## Familiarity is local: neither an isolated fighter nor a routed/withdrawing
## member gets group advantages. The underlying rank and damage stay unchanged.
## Quiet recovery does not erase poor campaign morale on the march to contact.
## Leadership near the fighter raises the ceiling. Deliberate rally actions can
## exceed it, and passive recovery never drains morale that was earned.
func _recover_passive_morale(f: Fighter, amount: float, leader_near: bool) -> void:
	var ceiling := 100.0
	if campaign and f.side == "lus":
		ceiling = minf(100.0, f.morale_anchor + (14.0 if leader_near else 6.0))
	if f.morale < ceiling:
		f.morale = minf(ceiling, f.morale + amount)

func _has_steady_groupmate(f: Fighter) -> bool:
	if f == null or f.group == null or f.is_hero or f.panicking or f.extracted: return false
	var radius2 := GROUP_SUPPORT_RADIUS * GROUP_SUPPORT_RADIUS
	for mate in f.group.members:
		if mate != f and mate.alive and not mate.extracted and not mate.panicking and not mate.wavering and mate.pos.distance_squared_to(f.pos) <= radius2:
			return true
	return false

func _group_skill_active(f: Fighter) -> bool:
	return campaign and f.alive and not f.extracted and not f.panicking and not f.wavering and f.group != null and f.group.training_tier > 0 and f.group.order != "retreat" and _has_steady_groupmate(f)

func _specialist_stamina_factor(f: Fighter, action: String) -> float:
	if not _group_skill_active(f): return 1.0
	if action == "melee" and f.role == "espadeiro" and f.group.specialty == "raiders" and f.group.formation == Formation2D.FormationType.WEDGE and f.group.order == "attack":
		return 1.0 - 0.05 * float(f.group.training_tier)
	if action == "throw" and f.role == "fundeiro" and f.group.specialty == "slingers" and f.on_high_ground and not f.running:
		return 1.0 - 0.06 * float(f.group.training_tier)
	return 1.0

func _spear_wall_bonus(f: Fighter, arc: String) -> float:
	if arc == "front" and f.role == "lanceiro" and _group_skill_active(f) and not f.running and f.group.specialty == "spears" and f.group.formation == Formation2D.FormationType.LINE and f.group.order == "defend":
		return 0.025 * float(f.group.training_tier)
	return 0.0

func _refresh_group_training(sq: Squad) -> void:
	var total := 0
	var n := 0
	var veterans := 0
	for f in sq.members:
		if not f.alive or f.extracted or f.panicking: continue
		total += f.service_marks
		n += 1
		if f.experience >= 2: veterans += 1
	sq.service_average = float(total) / maxf(1.0, float(n))
	sq.training_tier = mini(sq.training_cap, Company.training_tier(n, sq.service_average))
	sq.veterans = veterans

func _compute_block_chance(defender: Fighter, attacker: Fighter, arc: String, is_spear: bool) -> float:
	if defender.panicking or defender.stagger_t > 0.0 or defender.shield_dropped or defender.stamina < 5.0:
		return 0.0
	if arc == "rear":
		return 0.0
	if not defender.has_shield:   # R4: a blade can turn a blow from the front, once in a while
		return 0.08 if arc == "front" and defender.role != "fundeiro" else 0.0
	var base := 0.0
	match defender.role:
		"legionario": base = 0.48
		"lanceiro": base = 0.43
		"espadeiro": base = 0.40
		"viriato": base = 0.45
		"velite": base = 0.16
		"equites", "ginete": base = 0.24
		_: base = 0.0
	if base <= 0.0:
		return 0.0
	var ch := base + _exp_block_bonus(defender.experience) + defender.cohesion * 0.28 + (_wall(defender) * ORDER_BLOCK if arc == "front" else 0.0) + _spear_wall_bonus(defender, arc) + defender.block_bonus
	if defender.led: ch += LEAD_BLOCK
	if attacker != null: ch -= attacker.pierce
	if defender.guard_pause_t > 0.0 or defender.blocking:
		ch += 0.10
	if defender.block_recoil_t > 0.0 and defender.cohesion >= 0.30 and arc == "front":
		ch += 0.25  # Locked shield wall deflects crowded simultaneous frontal blows!
	if defender.fatigue_tier == 1:
		ch -= 0.10
	elif defender.fatigue_tier == 2:
		ch -= 0.26
	if defender.wavering:
		ch -= 0.12
	if defender.support_allies == 0 and defender.foes_near >= 2:
		ch -= 0.28  # Isolated & surrounded: shield defense collapses fast
	if arc == "flank":
		ch -= 0.34
	if is_spear:
		ch -= 0.10  # Spears probe shield gaps without invalidating disciplined lines
	elif attacker != null and attacker.role == "espadeiro":
		ch -= 0.06  # Curved Falcata hooks around shield rims
	if attacker != null and attacker.group != null and attacker.group.formation == Formation2D.FormationType.WEDGE:
		ch -= 0.16  # Wedge formation punches into shield walls
	return clampf(ch, 0.04, 0.82)

# ─────────────────────────── Systemic Morale, Localized Shocks & Rally Recovery ───────────────────────────

## R10-A: what one man means to the nerve of his band. Every blow and every death used to weigh the same on a band of fifty as
## on one of eight, and came once more from each of his companions: the first man to fall broke a century.
func _share(sq: Squad) -> float:
	return minf(1.0, BAND_OF_OLD / maxf(1.0, sq.members.size()))

## How much of a wall of shields he stands in: half a line is not half as good as a whole one.
func _wall(f: Fighter) -> float:
	return clampf((f.order_kept - WALL_FROM) / (WALL_FULL - WALL_FROM), 0.0, 1.0)

## `himself`: what he saw is his own affair; the band has been charged for it once already.
func _shock_morale(f: Fighter, amount: float, respect_cd := false, himself := false) -> void:
	if f == null or not f.alive or f.extracted or f.is_hero: return
	if respect_cd and f.morale_cd_t > 0.0:
		return
	var mit := _exp_morale_mult(f.experience) * (1.0 - f.cohesion * 0.35) * (1.0 - _wall(f) * ORDER_NERVE)
	var eff_amt := amount * mit
	f.morale = clampf(f.morale - eff_amt, 0.0, 100.0)
	if f.group != null and not himself:
		f.group.morale = clampf(f.group.morale - eff_amt * 0.34 * _share(f.group), 0.0, 100.0)
	if respect_cd:
		f.morale_cd_t = MORALE_CONTAGION_CD_S
	_evaluate_fighter_composure(f)

func _evaluate_fighter_composure(f: Fighter) -> void:
	if f.is_hero or not f.alive or f.extracted or f.panicking: return
	var eff_m := f.morale * 0.68 + (f.group.morale * 0.32 if f.group != null else f.morale * 0.32)
	if f.group != null: eff_m -= LOST_NERVE * f.group.lost_share * (1.0 - 0.35 * f.order_kept) + TURNED_NERVE * f.group.turned_share
	var was_wav := f.wavering
	f.wavering = eff_m < 44.0
	if f.wavering != was_wav:
		anim_event.emit({"type": "morale_changed", "id": f.id, "side": f.side, "state": "wavering" if f.wavering else "steady", "morale": snappedf(eff_m, 0.5)})
	if eff_m < 17.5:
		_trigger_fighter_panic(f)

func _trigger_fighter_panic(f: Fighter) -> void:
	if f.panicking or f.is_hero: return
	f.panicking = true
	f.wavering = true
	f.target = null
	f.windup_t = 0.0
	f.throw_windup_t = 0.0
	f.throwing = false
	f.blocking = false
	f.guard_pause_t = 0.0
	var exit_pt := roman_exit if f.side == "rom" else _nearest_exit_for(f.pos)
	f.flee_path = PackedVector2Array()     # R10-A: found on his turn (`_flee`), not with everybody else's at once
	f.flee_i = 0
	var flee_dir := (exit_pt - f.pos).normalized()
	if not f.shield_dropped:
		f.shield_dropped = true
		fx_requested.emit({"kind": "shield_drop", "pos": f.pos, "dir": flee_dir, "side": f.side})
		anim_event.emit({"type": "shield_drop", "id": f.id, "side": f.side, "pos": f.pos, "dir": flee_dir})
	fx_requested.emit({"kind": "morale_break", "pos": f.pos, "dir": flee_dir, "scale": 0.95})
	anim_event.emit({"type": "morale_changed", "id": f.id, "side": f.side, "state": "panicking", "morale": snappedf(f.morale, 0.5)})
	if f.side == "rom":
		stats["rom_panicked"] += 1
	if f.group != null: f.group.morale = maxf(0.0, f.group.morale - 8.8 * (1.0 - f.group.cohesion * 0.35) * _share(f.group))
	# Bounded localized contagion with per-fighter cooldown (prevents instantaneous cascades!)
	for j in _men_within(f.side, f.pos, CONTAGION_RADIUS):
		var o := fighters[j]
		if o != f and not o.panicking and not o.is_hero and o.morale_cd_t <= 0.0:
			_shock_morale(o, 6.5, true, true)
	sfx_requested.emit("rout", f.pos)

func _try_rally_fighter(f: Fighter) -> void:
	if not f.panicking or f.has_rallied or f.is_hero or not f.alive or f.extracted: return
	if f.side == "rom" and not aftermath.is_empty(): return     # what was won stays won
	if f.foes_near > 0 or f.morale < 42.0: return
	# V3.1: a man of a squad routed for good does not rally (he froze near the edge, neither leaving nor fighting)
	if f.group != null and f.group.routed and f.group.morale < 38.0: return
	# Rally if squad is still fighting or steady allies are nearby
	var can_rejoin := (f.group != null and not f.group.routed and f.group.alive_count() >= 2) or f.support_allies >= 1
	if not can_rejoin: return
	f.panicking = false
	f.has_rallied = true
	f.retreating = false
	f.wavering = true
	f.flee_path = PackedVector2Array()
	f.flee_i = 0
	anim_event.emit({"type": "morale_changed", "id": f.id, "side": f.side, "state": "rallied", "morale": snappedf(f.morale, 0.5)})
	if f.group != null and f.group.routed and f.group.morale >= 38.0:
		f.group.routed = false
		f.group.order = "attack" if f.side == "rom" else "defend"
		f.group.alerted = true

# ─────────────────────────── Anti-Blob Squad, Cohesion & Duel AI ───────────────────────────

## One third of the men: cohesion, mutual shield support, isolation pressure, morale recovery and rally.
func _men_tick(third: int) -> void:
	for i in range(third, fighters.size(), 3):
		var f := fighters[i]
		if not f.alive or f.extracted: continue
		var foes_close := f.foes_near
		f.shared_support = campaign and f.side == "lus" and _has_steady_groupmate(f)
		f.led = f.side == "lus" and not f.is_hero and not f.panicking and hero != null and hero.alive and not hero.extracted and not hero.panicking \
			and f.pos.distance_squared_to(hero.pos) <= LEAD_RADIUS * LEAD_RADIUS
		if f.shared_support and f.group.order != "retreat" and (foes_close > 0 or f.windup_t > 0.0 or f.throw_windup_t > 0.0 or f.strike_anim_t > 0.0):
			f.shared_combat_s += AI_DT

		f.broken = map.broken_at(f.pos)
		f.turned = f.foes_near > 0 and f.target != null and f.group.order != "attack" and f.group.formation != Formation2D.FormationType.COLUMN and Vector2.from_angle(f.group.heading).dot(f.pos.direction_to(f.target.pos)) < 0.25
		# Formation cohesion (0..1): disciplined LINE + mutual support vs isolated/running/wavering
		if f.panicking or f.wavering or f.support_allies == 0:
			f.cohesion = 0.0
		else:
			var footing := (1.0 - f.rough * f.broken) * (0.3 if f.turned else 1.0)     # R10-A: a wall of shields needs ground to stand on, and the enemy in front of it
			# R10-A.5: and so does the help of the men beside him. It used to count in full among trees, and in a band of twenty everybody has somebody beside him.
			var coh := clampf(float(f.support_allies) / 2.5, 0.0, 0.60) * (1.0 if f.group == null or f.group.members.size() <= SMALL_BAND else 1.0 - f.rough * f.broken)
			if f.group != null:
				if f.group.formation == Formation2D.FormationType.LINE:
					coh += 0.30 * footing
				elif f.group.formation == Formation2D.FormationType.WEDGE:
					coh += 0.10
				if f.group.order == "defend":
					coh += 0.15 * footing
				if f.shared_support and not f.running and f.group.order != "retreat":
					coh += 0.04 * float(f.group.training_tier)
			if f.running or f.in_ford:
				coh -= 0.24
			if f.fatigue_tier == 2:
				coh -= 0.18
			f.cohesion = clampf(coh, 0.0, 1.0)

		var keeps := _order_aim(f)
		f.order_kept = move_toward(f.order_kept, keeps, AI_DT * (0.4 if keeps > f.order_kept else 1.2))

		if f.is_hero: continue

		# Morale pressure & recovery
		if f.panicking:
			if foes_close == 0:
				var rec := 4.8 * AI_DT
				var leader_near := _has_leader_near(f.pos, f.side, 105.0)
				if leader_near: rec += 3.2 * AI_DT
				_recover_passive_morale(f, rec, leader_near)
				_try_rally_fighter(f)
			continue

		if foes_close >= 2 and f.support_allies == 0:
			# Truly isolated & surrounded: acute morale pressure
			f.morale = maxf(0.0, f.morale - (4.2 if f.side == "rom" else 3.2) * _exp_morale_mult(f.experience))
		elif f.wounded and foes_close >= 1 and f.cohesion < 0.35:
			f.morale = maxf(0.0, f.morale - 1.1 * _exp_morale_mult(f.experience))
		elif foes_close == 0:
			var rec := 4.2 * AI_DT
			var leader_near := _has_leader_near(f.pos, f.side, 98.0)
			if leader_near: rec += 2.6 * AI_DT
			if f.cohesion >= 0.45:
				rec += 1.6 * AI_DT
			_recover_passive_morale(f, rec, leader_near)
		elif f.cohesion >= 0.45 and _has_leader_near(f.pos, f.side, 105.0):
			# Disciplined shield wall under leader holds steady under pressure
			_recover_passive_morale(f, 1.8 * AI_DT, true)
		_evaluate_fighter_composure(f)

## R10-A: how much order this man can keep where he stands: his drill, if he is in a formed line with others beside him, less
## what the ground takes, less again when he runs, is worn out, or the enemy has come from where the band does not face.
func _order_aim(f: Fighter) -> float:
	if f.drill <= 0.0 or f.panicking or f.group == null or f.group.formation == Formation2D.FormationType.COLUMN: return 0.0
	var aim := f.drill * minf(f.support_allies / 3.0, 1.0)
	aim *= 1.0 - f.rough * f.broken
	if f.running or f.in_ford: aim *= 0.5
	if f.wavering: aim *= 0.6
	if f.fatigue_tier == 2: aim *= 0.7
	if f.turned: aim *= 0.3
	return aim

## R10-A: in a band that is taught to, and for as long as it keeps its order, the worn or wounded man of the front steps back
## and the fresh one behind him takes his place.
func _relieve(sq: Squad) -> void:
	var up := sq.alive_members()
	var cols := files_of(up.size(), sq.formation, sq.files)
	for i in up.size() - cols:
		var f := up[i]
		var behind := up[i + cols]
		if f.foes_near == 0 or f.panicking or f.order_kept < 0.45 or (f.stamina > 45.0 and not f.wounded) or f.windup_t > 0.0: continue
		if behind.panicking or behind.wounded or behind.stamina < 65.0 or behind.foes_near > 1: continue
		var a := sq.members.find(f)
		var b := sq.members.find(behind)
		sq.members[a] = behind
		sq.members[b] = f
		up[i] = behind
		up[i + cols] = f
		stats["relieved"] = int(stats.get("relieved", 0)) + 1

## The whole round at once (tests); `step` spreads it.
func _ai_tick() -> void:     # all at once, outside a step: whoever calls it may have moved men by hand
	_find_neighbours()
	for i in fighters.size(): _look_if_up(i)
	_squad_tick()
	for third in 3: _men_tick(third)

func _squad_tick() -> void:
	for f in fighters:
		f.attackers_count = 0
		if f.morale_cd_t > 0.0:
			f.morale_cd_t = maxf(0.0, f.morale_cd_t - AI_DT)
	for sq in lus_squads:
		if sq.morale_cd_t > 0.0: sq.morale_cd_t = maxf(0.0, sq.morale_cd_t - AI_DT)
		if sq.repath_cd > 0.0: sq.repath_cd = maxf(0.0, sq.repath_cd - AI_DT)
	if hero_squad != null and hero_squad.repath_cd > 0.0:
		hero_squad.repath_cd = maxf(0.0, hero_squad.repath_cd - AI_DT)
	for rsq in rom_squads:
		if rsq.morale_cd_t > 0.0: rsq.morale_cd_t = maxf(0.0, rsq.morale_cd_t - AI_DT)
		if rsq.repath_cd > 0.0: rsq.repath_cd = maxf(0.0, rsq.repath_cd - AI_DT)

	for f in fighters:
		if f.alive and not f.extracted and not f.is_hero and f.target != null and f.target.alive and not f.target.extracted:
			f.target.attackers_count += 1

	# Veteran losses and routed/withdrawn members can reduce current training.
	if campaign:
		for sq in lus_squads: _refresh_group_training(sq)
	# Update squad cohesion & morale recovery
	for sq in lus_squads:
		_update_squad_cohesion_and_morale(sq, AI_DT)
	for rsq in rom_squads:
		_update_squad_cohesion_and_morale(rsq, AI_DT)

	for sq in lus_squads + rom_squads:
		if not sq.routed and sq.formation == Formation2D.FormationType.LINE and drill_of(sq.role).get("relief", false):
			sq.relief_t += AI_DT
			if sq.relief_t >= RELIEF_S:
				sq.relief_t = 0.0
				_relieve(sq)

	# Roman squad awareness, morale, wavering & rout (localized, non-cascading)
	for rsq in rom_squads:
		var n := rsq.alive_count()
		if n == 0 or rsq.routed: continue
		var panicked_in_sq := 0
		var shaken := rsq.members.size() - n
		for m in rsq.alive_members():
			if m.panicking: panicked_in_sq += 1
			if m.panicking or m.wavering: shaken += 1
		if n <= 2 and rsq.morale < 52.0:
			rsq.morale = maxf(0.0, rsq.morale - 0.8)
		rsq.wavering = rsq.morale < 42.0
		var majority_panicked := panicked_in_sq * 5 >= n * 3  # >= 60% panicked
		# R10-A.5: a band breaks when its men do. Its nerve is worn down by every blow any of them takes, and whole bands of steady
		# men in good order used to run after one or two of them had fallen.
		var broken := (rsq.morale <= (WILD_BREAK if wild else 16.0) and (wild or rsq.members.size() <= SMALL_BAND or shaken * 3 >= rsq.members.size())) or majority_panicked or (n == 1 and rsq.morale < 30.0)
		if broken:
			rsq.routed = true
			rsq.wavering = true
			rsq.order = "retreat"
			stats["rom_routed"] += (n - panicked_in_sq)
			var ex := roman_exit
			rsq.goal_anchor = ex   # V3.1: a routed squad's goal is the exit, not where it stood
			rsq.path = nav.find_path(rsq.centroid(), ex)
			rsq.path_i = 0
			for m in rsq.alive_members():
				_trigger_fighter_panic(m)
			for other in rom_squads:
				if other != rsq and not other.routed and other.morale_cd_t <= 0.0 and other.centroid().distance_to(rsq.centroid()) < SQUAD_CONTAGION_RADIUS:
					other.morale = maxf(0.0, other.morale - 8.5 * (1.0 - other.cohesion * 0.40))
					other.morale_cd_t = SQUAD_CONTAGION_CD_S
			continue

		if raid != null:
			raid.orders(rsq)
			continue
		if place != null:
			place.orders(rsq)
			continue
		if mission_kind == "camp_assault":
			_camp_defense_orders(rsq)
			continue
		if mission_kind == "hold_zone":
			_mission_assault_orders(rsq)
			continue
		if is_horse(rsq):
			if _ride(rsq): continue
			_roman_cavalry_orders(rsq)
			continue
		if rsq.role == "legionario":
			_roman_line_orders(rsq)
			continue
		var rc := rsq.centroid()
		var near_lus := _nearest_visible_lus_fighter(rc, 165.0)
		if near_lus != null:
			rsq.alerted = true
			rsq.order = "attack"
			rsq.anchor = near_lus.pos
			# Alert adjacent Roman maniples in the column so cohorts support each other instead of dying piecemeal!
			for other in rom_squads:
				if other != rsq and not other.routed and not other.alerted and other.alive_count() > 0:
					if other.centroid().distance_to(rc) <= 215.0:
						other.alerted = true
						other.order = "attack"
						other.anchor = near_lus.pos
			if rsq.repath_cd <= 0.0 and (rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(near_lus.pos) > 42.0):
				rsq.path = nav.find_path(rc, near_lus.pos)
				rsq.path_i = 0
				rsq.repath_cd = 0.90
		elif hunt:
			if rsq.repath_cd <= 0.0: _hunt(rsq, rc)
		elif rsq.alerted and rsq.order == "attack":
			var far_lus := _nearest_visible_lus_fighter(rc, 380.0)
			if far_lus != null:
				rsq.anchor = far_lus.pos
				if rsq.repath_cd <= 0.0 and (rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(far_lus.pos) > 52.0):
					rsq.path = nav.find_path(rc, far_lus.pos)
					rsq.path_i = 0
					rsq.repath_cd = 1.05

	# Explicit attack orders follow the moving enemy formation, rather than its old spawn.
	var commanded: Array[Squad] = lus_squads.duplicate()
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null:
		commanded.append(hero_squad)
	for sq in commanded:
		if sq.role in HORSE and sq.alive_count() > 0 and (sq.ride != "" or is_horse(sq)) and _ride(sq): continue
		if sq.order != "attack" or sq.target_squad == null or sq.alive_count() == 0:
			continue
		if sq.target_squad.alive_count() == 0 or sq.target_squad.routed and aftermath.is_empty():
			_attack_on(sq)
		elif sq.repath_cd <= 0.0:
			var point := _attack_destination(sq.target_squad, sq.centroid())
			sq.repath_cd = 0.75
			if point.distance_to(sq.goal_anchor) > 24.0 or sq.path_i >= sq.path.size():
				var route := nav.find_path(sq.centroid(), point)
				if route.is_empty():
					if not in_melee(sq): _attack_on(sq)
				else:
					sq.goal_anchor = point
					sq.path = route
					sq.path_i = 0

	# Lusitanian squad follow-hero updates
	if hero != null and hero.alive and not hero.extracted:
		var f_idx := 0
		for sq in lus_squads:
			if sq.alive_count() == 0 or sq.order != "follow": continue
			var forward := hero.vel.normalized() if hero.vel.length_squared() > 25.0 else hero.aim_dir
			var side_off := Vector2(-forward.y, forward.x) * (46.0 if f_idx % 2 == 0 else -46.0)
			var back_off := -forward * (38.0 + float(f_idx / 2) * 32.0)
			var point := nav.project_passable(hero.pos + side_off + back_off, hero.pos)
			if sq.repath_cd <= 0.0 and (point.distance_to(sq.goal_anchor) > 16.0 or sq.path_i >= sq.path.size()):
				var route := nav.find_path(sq.centroid(), point)
				if not route.is_empty():
					sq.goal_anchor = point
					sq.path = route
					sq.path_i = 0
				sq.repath_cd = 0.45
			sq.target_heading = forward.angle()
			f_idx += 1

	_unload_cart(AI_DT)
	# Squad cart capture & automatic withdrawal extraction at authored exits
	for sq in lus_squads:
		if sq.alive_count() == 0: continue
		sq.wavering = sq.morale < 42.0
		var sc := sq.centroid()
		if cart != null and not cart.captured and not cart.escaped and not cart_by_hand() and sc.distance_to(cart.pos) < 42.0:
			if _count_side_near(cart.pos, 52.0, "rom") < 2 and _count_side_near(cart.pos, 60.0, "lus") > 0:
				_take_cart()
		if sq.order == "retreat":
			var any_ext := false
			for m in sq.alive_members():
				if not m.panicking and _inside_any_exit(m.pos):
					_extract_orderly(m)
					any_ext = true
			if any_ext:
				sfx_requested.emit("order_done", sc)
	if hero_squad != null and hero != null and hero.alive and not hero.extracted:
		# A lone campaign leader can take a cart in Mode A too.
		if mission_kind == "raid_extract" and not cart_by_hand() and control_mode == ControlMode.MODE_A_TACTICAL and not hero.panicking and cart != null and not cart.captured and not cart.escaped and hero.pos.distance_to(cart.pos) < 42.0 and _count_side_near(cart.pos, 52.0, "rom") < 2:
			_take_cart()
		if hero_squad.order == "retreat" and not hero.panicking and _inside_any_exit(hero.pos) and (campaign or mission_kind != "raid_extract" or (cart != null and cart.captured)):
			_extract_orderly(hero)
			sfx_requested.emit("order_done", hero.pos)

## R5C: the Romans it was sent at are beaten, or cannot be reached any more. It goes for the nearest still standing; with none
## left it holds where it stands.
func _attack_on(sq: Squad) -> void:
	var found := _way_to_fight(sq, sq.centroid(), null, lus_squads, INF if raid == null else RAID_RETARGET_R)
	if found.is_empty():
		_reset_order_members(sq)
		_settle(sq, sq.centroid())
		if not _standing_romans().is_empty(): order_refused.emit("nobody left to fight here. Holding.", sq.name)
	else:
		_set_on(sq, found)

## In the defense trial the Roman column is an assault force, not an idle patrol.
# Garrison defends its own post, not the road. It sorties only against a nearby
# intruder, and returns to the post if the player withdraws. Once HQ falls, regroup on it.
func _camp_defense_orders(sq: Squad) -> void:
	var center := sq.centroid()
	var secured := mission_hold_progress >= mission_hold_s
	var threat := _nearest_visible_lus_fighter(center, 155.0)
	var goal := mission_zone if secured else sq.camp_post
	if threat != null and (secured or threat.pos.distance_to(sq.camp_post) < 138.0):
		sq.alerted = true
		if sq.role == "legionario":
			_roman_line_orders(sq)
		else:
			sq.order = "attack"
			sq.anchor = threat.pos
			sq.target_heading = (threat.pos - center).angle()
		return
	if center.distance_to(goal) <= 23.0:
		sq.order = "defend"
		sq.anchor = goal
		sq.goal_anchor = goal
		sq.path.clear()
		sq.path_i = 0
		return
	if sq.repath_cd <= 0.0:
		sq.order = "move"
		sq.goal_anchor = goal
		sq.path = nav.find_path(center, goal)
		sq.path_i = 0
		sq.repath_cd = 0.9

func _mission_assault_orders(sq: Squad) -> void:
	var center := sq.centroid()
	var offset := Vector2(0, (float(rom_squads.find(sq)) - 1.5) * 18.0)
	var goal := nav.project_passable(mission_zone + offset, center)
	sq.alerted = true
	if center.distance_to(goal) <= 48.0:
		sq.order = "defend" if sq.role == "legionario" else "attack"
		sq.anchor = goal
		sq.goal_anchor = goal
		sq.path = PackedVector2Array()
		sq.path_i = 0
		return
	if sq.repath_cd <= 0.0 and (sq.path_i >= sq.path.size() or sq.goal_anchor.distance_to(goal) > 24.0):
		var route := nav.find_path(center, goal)
		if not route.is_empty():
			sq.order = "move"
			sq.goal_anchor = goal
			sq.path = route
			sq.path_i = 0
		sq.repath_cd = 0.9

## Mounted flank patrols use existing navigable terrain and approach a
## lateral waypoint before engaging. They never teleport or cross blocked tiles.
func _roman_cavalry_orders(sq: Squad) -> void:
	var center := sq.centroid()
	var threat := _nearest_visible_lus_fighter(center, 245.0)
	if threat == null:
		sq.cavalry_engaged = false
		sq.cavalry_flanking = false
		sq.alerted = false
		if cart != null and not cart.captured and not cart.escaped and sq.repath_cd <= 0.0:
			var road := sample_road(cart.road_dist)
			var h := float(road.heading)
			var flank := Vector2(-sin(h), cos(h)) * sq.flank_side * 78.0
			var p := nav.project_passable(road.pos + flank, center)
			var route := nav.find_path(center, p)
			if not route.is_empty():
				sq.order = "move"
				sq.goal_anchor = p
				sq.path = route
				sq.path_i = 0
			sq.repath_cd = 1.2
		elif hunt:
			if sq.repath_cd <= 0.0: _hunt(sq, center)
		elif cart == null or cart.captured or cart.escaped:
			# Threats out of scouting range: preserve the last position, do not chase blindly.
			sq.order = "defend"
			sq.anchor = center
			sq.path = PackedVector2Array()
			sq.path_i = 0
		return
	sq.alerted = true
	if sq.cavalry_engaged or center.distance_to(threat.pos) <= 75.0 or (sq.cavalry_flanking and sq.path_i >= sq.path.size()):
		sq.cavalry_engaged = true
		sq.cavalry_flanking = false
		sq.order = "attack"
		sq.anchor = threat.pos
		sq.goal_anchor = threat.pos
		sq.path = PackedVector2Array()
		sq.path_i = 0
		return
	if sq.cavalry_flanking and sq.path_i < sq.path.size():
		return
	var approach := center.direction_to(threat.pos)
	var flank_goal := threat.pos - approach * 46.0 + approach.orthogonal() * sq.flank_side * 78.0
	var p := nav.project_passable(flank_goal, center)
	var route := nav.find_path(center, p)
	if route.is_empty() or center.distance_to(p) < 28.0:
		sq.cavalry_engaged = true
		sq.order = "attack"
		sq.anchor = threat.pos
		sq.path = PackedVector2Array()
		sq.path_i = 0
	else:
		sq.cavalry_flanking = true
		sq.order = "move"
		sq.anchor = center
		sq.goal_anchor = p
		sq.path = route
		sq.path_i = 0

## Infantry reacts as a unit rather than pursuing individual skirmishers.
func _roman_line_orders(sq: Squad) -> void:
	var center := sq.centroid()
	var threat := Vector2.ZERO
	var count := 0
	for enemy in fighters:
		if enemy.side != "lus" or not enemy.alive or enemy.extracted or enemy.panicking:
			continue
		if center.distance_to(enemy.pos) > 165.0 or not nav.clear_line(center, enemy.pos):
			continue
		threat += enemy.pos
		count += 1
	var escort := cart != null and not cart.captured and not cart.escaped
	var escort_pos := center
	if escort:
		var index := rom_squads.find(sq)
		var offset := 52.0 if index % 2 == 0 else -52.0
		offset += float(index / 2) * (24.0 if offset > 0.0 else -24.0)
		var road := sample_road(cart.road_dist + offset)
		escort_pos = nav.project_passable(road["pos"], center)
	if count > 0:
		sq.alerted = true
		sq.formation = Formation2D.FormationType.LINE
		sq.order = "defend"
		var direction := threat / float(count) - center
		if direction.length_squared() > 64.0:
			sq.target_heading = direction.angle()
		if sq.repath_cd <= 0.0:
			sq.path = PackedVector2Array()
			sq.path_i = 0
			sq.anchor = center
			if direction.length() > 40.0 and sq.cohesion >= 0.35:
				var next := nav.project_passable(center + direction.normalized() * 18.0, center)
				if nav.clear_line(center, next) and (not escort or next.distance_to(cart.pos) <= 120.0):
					sq.anchor = next
			sq.repath_cd = 0.9
	elif escort:
		sq.alerted = false
		sq.formation = Formation2D.FormationType.COLUMN
		if sq.repath_cd <= 0.0:
			sq.order = "move"
			sq.goal_anchor = escort_pos
			sq.path = nav.find_path(center, escort_pos)
			sq.path_i = 0
			sq.repath_cd = 1.0
	elif hunt and sq.repath_cd <= 0.0:
		_hunt(sq, center)
	elif sq.alerted and sq.repath_cd <= 0.0:
		# R4: with nothing left to guard and nobody in front, a rank that knows we are there comes looking for us. It used to
		# stand where it was until the time ran out.
		var far := _nearest_visible_lus_fighter(center, 420.0) if sq.quiet_t > 8.0 else null
		var route := nav.find_path(center, far.pos) if far != null else PackedVector2Array()
		sq.order = "defend" if route.is_empty() else "move"
		sq.path = route
		sq.path_i = 0
		sq.repath_cd = 0.9 if route.is_empty() else 1.5
		if route.is_empty():
			sq.anchor = center
		else:
			sq.goal_anchor = far.pos

## R5A: a rank that came for the company walks at the nearest of it that it can see, and on to where it last saw anybody
## when they have gone to ground. The light men keep to the front of the line instead of running ahead to die alone.
func _hunt(sq: Squad, center: Vector2) -> void:
	var far := _nearest_visible_lus_fighter(center, 1200.0)
	sq.repath_cd = 1.2
	if far == null:
		if sq.path_i >= sq.path.size():
			sq.order = "defend"
			sq.anchor = center
		return
	if sq.role != "legionario" and rom_squads.any(func(o: Squad) -> bool: return o.role == "legionario" and not o.routed and o.alive_count() > 0) \
			and not rom_squads.any(func(o: Squad) -> bool: return o.role == "legionario" and not o.routed and o.alive_count() > 0 and o.centroid().distance_to(far.pos) < center.distance_to(far.pos) + 60.0):
		sq.order = "defend"
		sq.anchor = center
		sq.path = PackedVector2Array()
		sq.path_i = 0
		return
	var route := nav.find_path(center, far.pos)
	if route.is_empty():
		return
	sq.order = "move"
	sq.goal_anchor = far.pos
	sq.path = route
	sq.path_i = 0

func _update_squad_cohesion_and_morale(sq: Squad, ai_dt: float) -> void:
	var al := sq.alive_members()
	if al.is_empty():
		sq.cohesion = 0.0
		return
	var sum_c := 0.0
	var engaged := false
	var at_blows := 0
	var turned := 0.0
	for m in al:
		sum_c += m.cohesion
		if m.foes_near > 0:
			engaged = true
			at_blows += 1
			if m.turned: turned += 1
	sq.turned_share = turned / maxf(at_blows, 4.0)
	sq.cohesion = sum_c / float(al.size())
	if not engaged and not sq.routed:
		var ceiling := minf(100.0, sq.morale_anchor + 10.0) if campaign and sq.side == "lus" else 100.0
		if sq.morale < ceiling:
			sq.morale = minf(ceiling, sq.morale + (3.2 + sq.cohesion * 2.0) * ai_dt)

func _has_leader_near(p: Vector2, side: String, r: float) -> bool:
	var r2 := r * r
	for f in _leaders:
		if f.side == side and f.alive and not f.extracted and not f.panicking and f.pos.distance_squared_to(p) <= r2:
			return true
	return false

func _step_cart(dt: float) -> void:
	if cart == null or cart.captured or cart.escaped or not aftermath.is_empty(): return
	if cart.stalled_t > 0.0:
		cart.stalled_t = maxf(0.0, cart.stalled_t - dt)
		cart.moving = false
		return
	for o in objects:     # the drivers stop at a palisade across the road and pull it down
		if o.kind == "stakes" and not o.used and stake_speed_factor(cart.pos) < 1.0:
			o.used = true
			cart.stalled_t = float(o.effect.stall_s)
			_lay_fence()
			fx_requested.emit({"kind": "trap_trigger", "pos": o.pos, "dir": Vector2.DOWN, "scale": 1.0})
			return
	var lus_near := _count_side_near(cart.pos, 48.0, "lus")
	var rom_fighting := false
	for rsq in rom_squads:
		if rsq.alerted and not rsq.routed and rsq.alive_count() > 0 and rsq.centroid().distance_to(cart.pos) < 95.0:
			rom_fighting = true; break
	cart.moving = (lus_near == 0 and not rom_fighting)
	if cart.moving:
		var factor := stake_speed_factor(cart.pos)
		cart.road_dist += 9.0 * dt * factor
		cart.anim_t += dt * 2.5 * factor
		var sr := sample_road(cart.road_dist)
		cart.pos = sr["pos"]; cart.heading = float(sr["heading"])
		if cart.road_dist >= _road_len - 16.0:
			cart.escaped = true

# The grid owns navigation, not physics nodes. Reserve real, unique final
# positions and use each warrior's own path through entrances. Do not finish
# the movement order simply because the squad centroid has passed the gate.
func _assign_camp_routes(sq: Squad, reserved: Array[Vector2], heading: float) -> void:
	var members := sq.alive_members()
	var slots := _compute_spaced_slots(members.size(), sq.goal_anchor, heading, sq.formation, false, sq.files, sq.role)
	for i in members.size():
		var f := members[i]
		var point := slots[i]
		var route := PackedVector2Array()
		for r: float in [0.0, 14.0, 28.0, 42.0, 56.0, 80.0, 112.0]:
			for k in (1 if r == 0.0 else 16):
				var cand := point + Vector2.from_angle(heading + k * TAU / 16.0) * r
				if not map.passable(cand) or not map.reachable(cand) or not nav.clear_line(sq.goal_anchor, cand): continue
				if reserved.any(func(q: Vector2): return q.distance_squared_to(cand) < 21.0 * 21.0): continue
				route = nav.find_path(f.pos, cand)
				if route.is_empty(): continue
				point = cand
				break
			if not route.is_empty(): break
		if route.is_empty():
			point = nav.project_passable(slots[i], sq.goal_anchor)
			route = nav.find_path(f.pos, point)
		f.camp_goal = point
		f.camp_route = route
		f.camp_route_i = 0
		f.camp_repath = 0.0
		reserved.append(point)
	sq.camp_march = true

func _camp_step_route(f: Fighter, dt: float) -> void:
	var dist := f.pos.distance_to(f.camp_goal)
	if dist <= 7.0:
		f.has_goal = false
		f.running = false
		return
	f.camp_repath = maxf(0.0, f.camp_repath - dt)
	if f.camp_repath <= 0.0:
		# Reacquire from the real position if crowd separation moved the
		# warrior away from the segment. Stagger repaths across the squad.
		if nav.clear_line(f.pos, f.camp_goal):
			f.camp_route = PackedVector2Array([f.camp_goal])
			f.camp_route_i = 0
		elif f.camp_route_i >= f.camp_route.size() or not nav.clear_line(f.pos, f.camp_route[f.camp_route_i]):
			f.camp_route = nav.find_path(f.pos, f.camp_goal)
			f.camp_route_i = 0
		f.camp_repath = 0.45 + float(f.id % 7) * 0.035
	while f.camp_route_i + 1 < f.camp_route.size() and f.pos.distance_to(f.camp_route[f.camp_route_i]) <= 12.0 and nav.clear_line(f.pos, f.camp_route[f.camp_route_i + 1]):
		f.camp_route_i += 1
	f.goal = f.camp_route[f.camp_route_i] if f.camp_route_i < f.camp_route.size() else f.camp_goal
	f.has_goal = true
	f.running = dist > 42.0 and f.fatigue_tier < 2

## R10-A: a band turns no faster than the man at the end of its front rank can walk round: a wide line is slow to face about.
func _wheel(sq: Squad, to: float, dt: float) -> float:
	var n := sq.alive_count()
	var arm := files_of(n, sq.formation, sq.files) * gap_of(sq.formation, sq.role, sq.alive_count()).y * 0.5
	var eased := lerp_angle(sq.heading, to, 1.0 - exp(-dt * 5.0))
	return eased if n <= SMALL_BAND else rotate_toward(sq.heading, eased, WHEEL_PACE / maxf(arm, 12.0) * dt)

## `looked`: the step has just put everybody in his square. Whoever calls this outside a step may have moved men by hand.
func _step_squad(sq: Squad, dt: float, looked := false) -> void:
	if not looked: _find_neighbours()
	sq.quiet_t += dt
	if sq.order_pulse_t > 0.0:
		sq.order_pulse_t = maxf(0.0, sq.order_pulse_t - dt)
	var al := sq.alive_members()
	if al.is_empty(): return

	if sq.camp_march:
		var arrived := true
		for f in al:
			if not f.panicking and f.camp_goal != Vector2.INF and f.pos.distance_to(f.camp_goal) > 10.0:
				arrived = false
				break
		if arrived:
			sq.camp_march = false
			sq.path_i = sq.path.size()
			sq.anchor = sq.goal_anchor
			if sq.order == "move": sq.order = "defend"
	elif sq.order in ["move", "defend", "attack", "follow", "retreat"] and sq.path_i < sq.path.size():
		var c := sq.centroid()
		# Advance waypoints from the actual formation, not from a phantom anchor.
		while sq.path_i < sq.path.size() and c.distance_to(sq.path[sq.path_i]) < 20.0:
			sq.path_i += 1
		if sq.path_i >= sq.path.size():
			sq.anchor = sq.path[sq.path.size() - 1]
			if sq.order == "move":
				sq.order = "defend"
		else:
			var tgt := sq.path[sq.path_i]
			var step_v := tgt - c
			# A per-frame 2–3 px lookahead was below the fighter's 5 px
			# slot tolerance, leaving whole formations stationary.
			var lead := minf(38.0, step_v.length())
			sq.anchor = nav.project_passable(c + step_v.normalized() * lead, c)
			sq.heading = _wheel(sq, step_v.angle(), dt)
	elif sq.order == "defend" or sq.order == "follow":
		sq.heading = _wheel(sq, sq.target_heading, dt)
	if sq.side == "lus" and (sq.camp_march or (sq.order in ["move", "defend", "attack", "follow"] and sq.path_i < sq.path.size())):
		_watch_headway(sq, al, dt)

	var firm := 0
	for f in al:
		if not f.panicking: firm += 1
	if firm < sq._firm and sq._slot_cols > 1 and not sq.camp_march:
		_close_ranks(sq, sq._slot_cols)
		al = sq.alive_members()
	sq._firm = firm
	var slots := sq._slot_cache
	if sq._slot_n != al.size() or (al.size() > 1 and files_of(al.size(), sq.formation, sq.files) != sq._slot_cols) or sq._slot_form != sq.formation or sq._slot_anchor.distance_squared_to(sq.anchor) > 4.0 or absf(angle_difference(sq._slot_heading, sq.heading)) > 0.06:
		var cols := files_of(al.size(), sq.formation, sq.files)
		if al.size() > SMALL_BAND and not sq.camp_march and (cols != sq._slot_cols or absf(angle_difference(sq._placed, sq.heading)) > 0.7):
			_take_places(sq, sq.heading, cols)
			sq._placed = sq.heading
			al = sq.alive_members()
		sq._slot_cols = cols
		slots = _compute_spaced_slots(al.size(), sq.anchor, sq.heading, sq.formation, sq.side == "rom", sq.files, sq.role)
		sq._slot_cache = slots
		sq._slot_anchor = sq.anchor
		sq._slot_heading = sq.heading
		sq._slot_form = sq.formation
		sq._slot_n = al.size()
	var engage_r := 115.0 if sq.order == "defend" else (140.0 if sq.order == "follow" else (240.0 if sq.order == "attack" else 0.0))
	if sq.side == "lus": engage_r = float(ENGAGE_R[sq.formation].get(sq.order, 0.0))
	# Beside Viriato they fight whoever is near; when he goes they break off and come along.
	var marching := sq.order == "move" or (sq.order == "defend" and sq.path_i < sq.path.size()) \
		or (sq.order == "follow" and (hero == null or sq.path_i < sq.path.size() and sq.centroid().distance_squared_to(hero.pos) > FOLLOW_LEASH * FOLLOW_LEASH))

	for k in al.size():
		var f := al[k]
		if f.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
			continue
		# Panicking individuals break formation & follow navigable mountain path to exit (NOT intentional extraction!)
		if f.panicking:
			f.target = null
			var exit_pt := roman_exit if f.side == "rom" else _nearest_exit_for(f.pos)
			_flee(f, exit_pt)
			f.has_goal = true
			f.running = true
			f.retreating = true
			if (f.side == "lus" and _inside_any_exit(f.pos)) or f.pos.distance_to(exit_pt) < 34.0:
				f.extracted = true
				if f.side == "lus": stats["lus_routed"] = int(stats.get("lus_routed", 0)) + 1
			continue
		if sq.order == "retreat":
			f.target = null
			var ex_pt := roman_exit if sq.side == "rom" else sq.goal_anchor
			_flee(f, ex_pt)
			f.has_goal = true
			f.running = true
			f.retreating = true
			if sq.side == "rom" and f.pos.distance_to(ex_pt) < 38.0:
				f.extracted = true   # V3.1: a fleeing Roman who reached the exit has left the field
			continue
		f.retreating = false
		if sq.camp_march and f.camp_goal != Vector2.INF:
			# Do not leave an attacker helpless when a guard actually blocks
			# the gate. Fight only within melee reach, then resume the order.
			_aim_at(f, _in_the_way(f, f.camp_route[f.camp_route_i] if f.camp_route_i < f.camp_route.size() else f.camp_goal))
			if f.target != null:
				f.has_goal = false
				f.running = false
			else:
				_camp_step_route(f, dt)
			continue
		# After arrival keep the reserved formation, rather than snapping
		# back to another projected slot on the far side of the palisade.
		var assigned_slot := f.camp_goal if sq.order == "defend" and f.camp_goal != Vector2.INF else slots[k]

		# Moving to an ordered hold position takes priority over opportunistic duels.
		if marching:
			_aim_at(f, _in_the_way(f, assigned_slot) if not f.mounted else null)     # horsemen ride on past
			f.goal = assigned_slot
			f.has_goal = f.target == null and f.pos.distance_to(f.goal) > 5.0
			f.running = f.pos.distance_to(f.goal) > 42.0 and f.fatigue_tier < 2
			continue

		if sq.ambush_hold or sq.stealth:
			# Close self-defence only: do not chase or break cover for enemy missiles.
			var reach := 40.0 if f.weapon == WeaponKind.SPEAR else 29.0
			var threat := _pick_duel_target(f, reach, null)
			if threat != null and not nav.clear_line(f.pos, threat.pos):
				threat = null
			if sq.stealth and threat != null and threat.target != f:
				threat = null   # sneaking: strike only at a foe who has turned on us
			_aim_at(f, threat)
			f.goal = assigned_slot
			f.has_goal = threat == null and f.pos.distance_to(f.goal) > 5.0
			f.running = false
			continue

		var ranged := _throws(f) and not f.javelins   # a warrior with javelins throws on his way in, he does not hang back
		var search_r := (225.0 if f.on_high_ground else 200.0) if ranged else engage_r
		var foe := f.target
		var keep := foe != null and foe.alive and not foe.extracted and not foe.panicking and f.pos.distance_to(foe.pos) <= search_r * 1.15
		# A man at blows looks round for a better foe half as often as one still closing in.
		# R10-A: one with nobody in reach, or only a back to run after, looks up once in four steps, each on his own.
		if (not keep and (foe != null and not foe.panicking or ((beat + f.idx) & 3) == 0)) or keep and ((beat + f.id) & (15 if f.pos.distance_squared_to(foe.pos) < 45.0 * 45.0 else 7)) == 0:
			foe = _pick_duel_target(f, search_r, sq.target_squad)
			_aim_at(f, foe)

		# Disciplined infantry can strike nearby foes without leaving its rank.
		if sq.side == "rom" and sq.role == "legionario" and sq.alerted and sq.order == "defend":
			var slot := assigned_slot
			# R4: Viriato, under the player's hand, used to stand just beyond their swords and cut the rank down. It now answers
			# him with one pace forward, and any other foe once nobody in the rank has struck or been struck for a while (two
			# lines could stand staring at each other until the time ran out).
			var gap := f.pos.distance_to(foe.pos) if foe != null else INF
			if gap > 27.0 and gap < 50.0 and f.guard_pause_t <= 0.0 and slot.distance_to(foe.pos) < 54.0 \
					and (sq.quiet_t > 3.0 or (foe.is_hero and control_mode == ControlMode.MODE_B_HYBRID)):
				slot = foe.pos + (f.pos - foe.pos).normalized() * 23.0
			f.goal = nav.project_passable(slot, f.pos)
			f.has_goal = f.pos.distance_to(f.goal) > 5.0
			f.running = false
			continue
		if foe != null and sq.order != "move":
			var d := f.pos.distance_to(foe.pos)
			# R10-A.5: he fights the man in front of him. He used to walk between two Romans to a less busy one behind them, and
			# two lines went through each other until they were one heap.
			if d > 40.0 and not ranged and not f.mounted:
				var front := _in_the_way(f, foe.pos)
				if front != null and front != foe:
					foe = front
					_aim_at(f, foe)
					d = f.pos.distance_to(foe.pos)
			if ranged:
				var ideal_r := (190.0 if f.on_high_ground else 165.0) if f.role == "fundeiro" else 115.0
				if d > ideal_r or not _clear_shot(f, foe):
					f.goal = _approach(f, foe, foe.pos); f.has_goal = true; f.running = false
				elif d < 52.0:
					f.goal = nav.project_passable(f.pos + (f.pos - foe.pos).normalized() * 44.0, f.pos)
					f.has_goal = true; f.running = true
				else:
					f.has_goal = false
			else:
				# R10-A: with javelins left he stops within a throw of them, and goes in when they are gone.
				if f.javelins and f.ammo > 0 and d > 56.0 and d < f.throw_reach * 0.92 and f.foes_near == 0 and _clear_shot(f, foe):
					f.has_goal = false
					f.running = false
					continue
				var ideal_d := 34.0 if f.weapon == WeaponKind.SPEAR else 23.0
				var dir_from_foe := (f.pos - foe.pos).normalized() if d > 0.5 else Vector2.RIGHT
				var lat := Vector2(-dir_from_foe.y, dir_from_foe.x) * f.strafe_sign * 7.5
				# Natural defensive guard/breath spacing & mild wavering caution (never outside melee reach!)
				if f.guard_pause_t > 0.0:
					ideal_d += 4.5
				if f.wavering:
					ideal_d += 1.5
				if sq.order == "defend" and sq.formation == Formation2D.FormationType.LINE and d > 76.0:
					# Disciplined defensive LINE holds its ground until foes close in!
					f.goal = assigned_slot
					f.has_goal = f.pos.distance_to(f.goal) > 5.0
					f.running = false
				elif d > ideal_d + 4.0:
					f.goal = _approach(f, foe, _combat_slot(f, foe, ideal_d) if not f.mounted else foe.pos + dir_from_foe * ideal_d + lat)
					f.has_goal = true
					f.running = (d > 62.0 or sq.order == "attack") and not f.wavering and f.guard_pause_t <= 0.0 and f.fatigue_tier < 2
				elif d < ideal_d - 4.0:
					f.goal = f.pos + dir_from_foe * 12.0 + lat
					f.has_goal = true; f.running = false
				else:
					f.has_goal = false
		else:
			f.goal = assigned_slot
			var dist_slot := f.pos.distance_to(f.goal)
			f.has_goal = dist_slot > 5.0
			f.running = (dist_slot > 42.0 or sq.order == "attack") and f.fatigue_tier < 2

## R10-A: his next step off the field. An army that runs does not look for its ways all on one step: each man on his own one
## of eight, and until then he simply makes off in the right direction.
func _flee(f: Fighter, to: Vector2) -> void:
	if f.flee_path.is_empty():
		if (beat + f.idx) % maxi(2, 8 / turns) != 0:
			f.goal = to
			return
		f.flee_path = _way_out(f, to)
		f.flee_i = 0
	while f.flee_i < f.flee_path.size() and f.pos.distance_to(f.flee_path[f.flee_i]) < 24.0:
		f.flee_i += 1
	f.goal = f.flee_path[f.flee_i] if f.flee_i < f.flee_path.size() else to

## The way is looked for once for the whole band; each man joins it at the furthest corner he can see, and only one who sees
## none of it looks for a way of his own.
func _way_out(f: Fighter, to: Vector2) -> PackedVector2Array:
	if nav.clear_line(f.pos, to): return PackedVector2Array([to])
	var sq := f.group
	if sq.way_out.is_empty() or sq.way_to != to:
		sq.way_out = nav.find_path(sq.centroid(), to)
		sq.way_to = to
	for i in range(sq.way_out.size() - 1, -1, -1):
		if nav.clear_line(f.pos, sq.way_out[i]): return sq.way_out.slice(i)
	return nav.find_path(f.pos, to)

func _aim_at(f: Fighter, foe: Fighter) -> void:
	if f.target == foe: return
	f.combat_angle = NAN
	if f.target != null: f.target.attackers_count = maxi(0, f.target.attackers_count - 1)
	f.target = foe
	if foe != null: foe.attackers_count += 1

## The foe a man on the march has to fight: one at arm's length, between him and where he is going. Those beside or behind
## him he leaves, or no order could ever take a band out of a fight.
func _in_the_way(f: Fighter, goal: Vector2) -> Fighter:
	var reach := 38.0 if f.weapon == WeaponKind.SPEAR else 28.0
	var way := (goal - f.pos).normalized()
	var best: Fighter = null
	for j in _near[f.idx]:
		var o := fighters[j]
		if o.side == f.side or not o.alive or o.extracted or o.panicking: continue
		if raid != null and f.side == "rom" and o.target != f and (raid.alert < RaidWatch.Alert.ALARM or o.rom_known_t <= 0.0): continue
		if f.group != null and f.group.stealth and o.target != f: continue     # sneaking past: strike only at a foe who has turned on us
		var to := o.pos - f.pos
		var d := to.length()
		if d > reach or (way != Vector2.ZERO and d > 0.5 and way.dot(to / d) < 0.2) or not nav.clear_line(f.pos, o.pos): continue
		if best == null or d < best.pos.distance_to(f.pos): best = o
	return best

## His next steps towards a foe: `point` when the way is open, else round what lies between (V3.1). A foe with no way to him
## is left alone for a while, with all his group.
func _approach(f: Fighter, foe: Fighter, point: Vector2) -> Vector2:
	if f.detour_cd <= 0.0:
		f.detour_pt = Vector2.INF
		f.detour_cd = 0.45
		if not nav.clear_line(f.pos, foe.pos):
			f.detour_cd = 0.90
			var route := nav.find_path(f.pos, foe.pos)
			if route.is_empty():
				f.shun = foe.group
				f.shun_t = 6.0
				_aim_at(f, null)
				return f.pos
			for wp in route:
				f.detour_pt = wp
				if f.pos.distance_to(wp) >= 18.0: break
	return f.detour_pt if f.detour_pt != Vector2.INF else point

## Whether a stone or javelin gets there: sheer rock stops it. Asked again every few steps.
func _clear_shot(f: Fighter, foe: Fighter) -> bool:
	if ((beat + f.id) & 7) == 0:
		f.shot_clear = true
		var n := int(f.pos.distance_to(foe.pos) / 12.0)
		for i in range(1, n):
			if _projectile_blocked(f.pos.lerp(foe.pos, float(i) / n)):
				f.shot_clear = false
				break
	return f.shot_clear

## A march that gets nowhere looks for another way. Close to its end, or when there is no other way, it stops and holds.
func _watch_headway(sq: Squad, al: Array[Fighter], dt: float) -> void:
	var c := sq.centroid()
	if sq.stall_pos == Vector2.INF or c.distance_squared_to(sq.stall_pos) > 14.0 * 14.0 or al.any(func(m: Fighter): return m.target != null):
		sq.stall_pos = c
		sq.stall_t = 0.0
		sq.stall_n = 0
		return
	sq.stall_t += dt
	if sq.stall_t < STALL_S: return
	sq.stall_t = 0.0
	sq.stall_n += 1
	var route := nav.find_path(c, sq.goal_anchor)
	if sq.order == "attack":
		if route.is_empty() or sq.stall_n > 2: _attack_on(sq)
	elif sq.order == "follow":
		sq.path = route
		sq.path_i = 0
	elif c.distance_to(sq.goal_anchor) < 36.0 + 6.0 * al.size():
		var was := sq.goal_anchor
		_settle(sq, c if not sq.camp_march else was, sq.target_heading)
	elif route.is_empty() or sq.stall_n > 2:
		_reset_order_members(sq)
		_settle(sq, c, sq.target_heading)
		order_refused.emit("the way is blocked. Holding here.", sq.name)
	else:
		sq.path = route
		sq.path_i = 0
		if sq.camp_march: _assign_camp_routes(sq, [], sq.target_heading)

# Stable approach angles are selected by distance and occupancy, not random
# jitter. Adjacent fighters cannot reserve the same angular position.
func _combat_slot(f: Fighter, foe: Fighter, radius: float) -> Vector2:
	if not is_nan(f.combat_angle):
		var current := foe.pos + Vector2.from_angle(f.combat_angle) * radius
		if map.passable(current) and nav.clear_line(current, foe.pos):
			return current
	var best := f.pos
	var score := INF
	var angle := NAN
	var taken := PackedFloat32Array()
	for ally: Fighter in _side[f.side]:
		if ally != f and ally.target == foe and ally.alive and not ally.extracted and not is_nan(ally.combat_angle): taken.append(ally.combat_angle)
	for k in 12:
		var a := k * TAU / 12.0
		var candidate := foe.pos + Vector2.from_angle(a) * radius
		if not map.passable(candidate) or not nav.clear_line(candidate, foe.pos): continue
		var value := f.pos.distance_squared_to(candidate)
		for other in taken:
			if absf(angle_difference(other, a)) < 0.54: value += 100000.0
		if not nav.clear_line(f.pos, candidate): value += 15000.0
		if value < score:
			score = value
			best = candidate
			angle = a
	f.combat_angle = angle
	return best

## R10-A: looked for outwards, square by square, until nobody further off could be a better choice: the same man as weighing
## the whole enemy army would find (tools/test_scale.gd), for what the nearest few cost.
func _pick_duel_target(f: Fighter, max_r: float, pref_sq: Squad) -> Fighter:
	if _next.size() != fighters.size(): _find_neighbours()
	if f.group != null and f.group.foe_gap > max_r: return null
	var best: Fighter = null
	var best_score := 1e9
	var roman := f.side == "rom"
	var at := f.pos
	var head: PackedInt32Array = _head["lus" if roman else "rom"]
	var men := fighters
	var next := _next
	var stood := _at
	var cx := clampi(int(at.x / CELL), 0, _cols - 1)
	var cy := clampi(int(at.y / CELL), 0, _rows - 1)
	for ring in int((max_r + STALE_PX) / CELL) + 2:
		# The least anybody from here on can score: his distance, less all there is to be taken off it.
		if (ring - 1) * CELL - STALE_PX - 34.0 > best_score: break
		for y in range(maxi(0, cy - ring), mini(_rows, cy + ring + 1)):
			var pace := 1 if ring == 0 or absi(y - cy) == ring else 2 * ring
			for x in range(cx - ring, cx + ring + 1, pace):
				if x < 0 or x >= _cols: continue
				var j := head[y * _cols + x]
				while j >= 0:
					var k := j
					j = next[j]
					# The same bound for him alone, from where he was when the squares were made.
					if at.distance_to(stood[k]) - STALE_PX > minf(max_r, best_score + 34.0): continue
					var o := men[k]
					var d := at.distance_to(o.pos)
					if d > max_r or not o.alive or o.extracted or (o.group == f.shun and f.shun_t > 0.0): continue
					if roman and o.concealed and d > 58.0: continue
					# Raid: before the alarm a Roman fights only a raider who turned on him; after it, only raiders he has seen.
					if raid != null and roman and o.target != f and (raid.alert < RaidWatch.Alert.ALARM or o.rom_known_t <= 0.0): continue
					var score := d
					if o.panicking: score += 65.0
					var load := o.attackers_count - (1 if f.target == o else 0)
					if load >= 1: score += float(load) * 46.0
					if load >= 2: score += 120.0
					if pref_sq != null and o.group == pref_sq: score -= 24.0
					if o == f.target: score -= 10.0
					if score > best_score or (score == best_score and o.idx > best.idx): continue
					# V3.1: prefer a foe on our side of a river or cliff before one across it
					if d > 26.0 and not nav.clear_line(f.pos, o.pos):
						score += 140.0
					if score < best_score or (score == best_score and o.idx < best.idx):
						best_score = score; best = o
	return best

## Puts everybody on the field in the squares he stands in.
func _find_neighbours() -> void:
	_cols = int(map.width_px / CELL) + 1
	_rows = int(map.height_px / CELL) + 1
	var lus := PackedInt32Array()
	lus.resize(_cols * _rows)
	lus.fill(-1)
	var rom := lus.duplicate()
	var n := fighters.size()
	var next := PackedInt32Array()
	next.resize(n)
	_at.resize(n)
	for i in range(n - 1, -1, -1):
		var f := fighters[i]
		if not f.alive or f.extracted: continue
		_at[i] = f.pos
		var c := clampi(int(f.pos.y / CELL), 0, _rows - 1) * _cols + clampi(int(f.pos.x / CELL), 0, _cols - 1)
		if f.side == "lus":
			next[i] = lus[c]
			lus[c] = i
		else:
			next[i] = rom[c]
			rom[c] = i
	_head = {"lus": lus, "rom": rom}
	_next = next
	_measure_gaps()

## One man looks round him, once, for everything that needs to know who stands near: who is within an arm's length or jostles
## him (`_near`, `_touch`), how many of his own and of theirs are still in the fight close by, and which way he is pushed
## (`_push`). It reads the others and writes only what is his, so a crowd can do it on several cores at once.
func _look_round(i: int) -> void:
	var f := fighters[i]
	const NEAR2 := 39.0 * 39.0         # a spear's reach
	const TOUCH2 := 24.0 * 24.0        # HARD_MIN_DIST and what two men cover on their way to it
	const SLACK := 8.0      # a square may be three steps old
	var near := PackedInt32Array()
	var touch := PackedInt32Array()
	var push := Vector2.ZERO
	var allies := 0
	var foes := 0
	var p := f.pos
	var ours := f.side == "lus"
	var men := fighters
	var next := _next
	var at := _at
	for side in 1 if f.group != null and f.group.foe_gap > 64.0 else 2:
		var head: PackedInt32Array = _head["lus" if ours == (side == 0) else "rom"]
		var reach := 46.0 + SLACK if side == 0 else 56.0 + SLACK
		var close2 := 44.0 * 44.0 if side == 0 else 56.0 * 56.0
		var wide2 := reach * reach
		var room := PERSONAL_R_FRIEND if side == 0 else PERSONAL_R_ENEMY
		var x0 := maxi(0, int((p.x - reach) / CELL))
		var x1 := mini(_cols, int((p.x + reach) / CELL) + 1)
		for y in range(maxi(0, int((p.y - reach) / CELL)), mini(_rows, int((p.y + reach) / CELL) + 1)):
			for x in range(x0, x1):
				var j := head[y * _cols + x]
				while j >= 0:
					var k := j
					j = next[j]
					if k == i or p.distance_squared_to(at[k]) > wide2: continue
					var o := men[k]
					if not o.alive or o.extracted: continue
					var diff := p - o.pos
					var d2 := diff.length_squared()
					if d2 <= close2 and not o.panicking:
						if side == 0: allies += 1
						else: foes += 1
					if d2 >= NEAR2: continue
					near.append(k)
					if d2 < TOUCH2: touch.append(k)
					if d2 >= room * room or d2 < 0.0004: continue
					if walls and not nav.clear_line(p, o.pos): continue
					var d := sqrt(d2)
					push += (diff / d) * ((room - d) * 3.8 + maxf(0.0, 14.0 - d) * 4.5)
	_near[i] = near
	_touch[i] = touch
	f.support_allies = allies
	f.foes_near = foes
	_push[i] = push

## How far each band is at least from the nearest foe: the distance between the boxes the bands stand in.
func _measure_gaps() -> void:
	var ours: Array[Squad] = lus_squads.duplicate()
	if hero_squad != null: ours.append(hero_squad)
	var boxes := [[], []]
	var sides := [ours, rom_squads]
	for k in 2:
		for sq: Squad in sides[k]:
			var low := Vector2.INF
			var high := -Vector2.INF
			for m in sq.members:
				if not m.alive or m.extracted: continue
				low = low.min(m.pos)
				high = high.max(m.pos)
			sq.foe_gap = INF
			if low.x <= high.x: boxes[k].append([sq, low, high])
	for a: Array in boxes[0]:
		for b: Array in boxes[1]:
			var apart: Vector2 = ((a[1] as Vector2) - b[2]).max((b[1] as Vector2) - a[2]).max(Vector2.ZERO)
			var gap := apart.length() - 2.0 * STALE_PX
			a[0].foe_gap = minf(a[0].foe_gap, gap)
			b[0].foe_gap = minf(b[0].foe_gap, gap)

func _look_if_up(i: int) -> void:
	if fighters[i].alive and not fighters[i].extracted: _look_round(i)

## The men of a side within `r` of `p` who are on the field, in the order of `fighters`.
func _men_within(side: String, p: Vector2, r: float) -> PackedInt32Array:
	if _next.size() != fighters.size(): _find_neighbours()
	var head: PackedInt32Array = _head[side]
	var out := PackedInt32Array()
	var reach := r + STALE_PX
	for y in range(maxi(0, int((p.y - reach) / CELL)), mini(_rows, int((p.y + reach) / CELL) + 1)):
		for x in range(maxi(0, int((p.x - reach) / CELL)), mini(_cols, int((p.x + reach) / CELL) + 1)):
			var j := head[y * _cols + x]
			while j >= 0:
				var o := fighters[j]
				if o.pos.distance_squared_to(p) <= r * r and o.alive and not o.extracted: out.append(j)
				j = _next[j]
	out.sort()
	return out

## How many men of a side still in the fight stand within `r` of `p`; no further than `enough`.
func _count_steady(side: String, p: Vector2, r: float, enough := 9999) -> int:
	if _next.size() != fighters.size(): _find_neighbours()
	var head: PackedInt32Array = _head[side]
	var n := 0
	var r2 := r * r
	var reach := r + STALE_PX
	for y in range(maxi(0, int((p.y - reach) / CELL)), mini(_rows, int((p.y + reach) / CELL) + 1)):
		for x in range(maxi(0, int((p.x - reach) / CELL)), mini(_cols, int((p.x + reach) / CELL) + 1)):
			var j := head[y * _cols + x]
			while j >= 0:
				var o := fighters[j]
				if o.pos.distance_squared_to(p) <= r2 and o.alive and not o.extracted and not o.panicking:
					n += 1
					if n >= enough: return n
				j = _next[j]
	return n

func _step_fighters(step_dt: float) -> void:
	if tick_count % 3 == 1 or _next.size() != fighters.size(): _find_neighbours()
	var turn := tick_count % turns
	var dt := step_dt * turns
	if turns == 1 or one_core:
		for i in range(turn, fighters.size(), turns): _look_if_up(i)
	else:
		nav.clear_line(Vector2.ZERO, Vector2.ZERO)     # the ground is looked at again, if need be, before several ask about it
		var all := ceili((fighters.size() - turn) / float(turns))
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(k): _look_if_up(turn + k * turns), all, -1, true))
	var ease16 := 1.0 - exp(-dt * 16.0)
	var ease12 := 1.0 - exp(-dt * 12.0)
	var ease11 := 1.0 - exp(-dt * 11.0)
	var ease10 := 1.0 - exp(-dt * 10.0)
	var ease6 := 1.0 - exp(-dt * 6.0)
	for i in range(turn, fighters.size(), turns):
		var f := fighters[i]
		if not f.alive:
			if f.death_t > 0.0:
				f.death_t = maxf(0.0, f.death_t - dt)
				f.knock_off = f.knock_off.lerp(Vector2.ZERO, ease10)
			continue
		if f.extracted: continue
		var sep := _push[i]
		if f.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
			continue

		f.cooldown_t = maxf(0.0, f.cooldown_t - dt)
		f.guard_pause_t = maxf(0.0, f.guard_pause_t - dt)
		f.strike_anim_t = maxf(0.0, f.strike_anim_t - dt)
		f.hit_flash_t = maxf(0.0, f.hit_flash_t - dt)
		f.hit_recoil_t = maxf(0.0, f.hit_recoil_t - dt)
		f.block_recoil_t = maxf(0.0, f.block_recoil_t - dt)
		f.parry_flash_t = maxf(0.0, f.parry_flash_t - dt)
		f.stagger_t = maxf(0.0, f.stagger_t - dt)
		f.poise_t = maxf(0.0, f.poise_t - dt)
		f.detour_cd = maxf(0.0, f.detour_cd - dt)
		f.shun_t = maxf(0.0, f.shun_t - dt)
		if f.mounted:
			f.charge_cd = maxf(0.0, f.charge_cd - dt)
			if f.charge_windup and f.windup_t <= 0.0:
				f.charge_windup = false
				stats["cavalry_charge_disrupted"] += 1
		f.order_ack_t = maxf(0.0, f.order_ack_t - dt)
		if f.ambush_grace_t > 0.0:
			f.ambush_grace_t = maxf(0.0, f.ambush_grace_t - dt)
			if f.ambush_grace_t <= 0.0 and not f.concealed:
				f.ambush_ready = false
		if f.lunge_off != Vector2.ZERO: f.lunge_off = f.lunge_off.lerp(Vector2.ZERO, ease16) if f.lunge_off.length_squared() > 0.0001 else Vector2.ZERO
		if f.knock_off != Vector2.ZERO: f.knock_off = f.knock_off.lerp(Vector2.ZERO, ease11) if f.knock_off.length_squared() > 0.0001 else Vector2.ZERO

		# Wounded subtle blood drops while moving
		if f.wounded and f.vel.length_squared() > 140.0:
			f.bleed_t += dt
			if f.bleed_t >= 1.4:
				f.bleed_t = 0.0
				fx_requested.emit({"kind": "bleed_drop", "pos": f.pos, "dir": Vector2.ZERO, "scale": 0.6})

		# Active melee windup
		if f.windup_t > 0.0:
			if f.stagger_t > 0.0 or f.panicking:
				f.windup_t = 0.0
				if f.charge_windup: stats["cavalry_charge_disrupted"] += 1
				f.charge_windup = false
			else:
				f.windup_t -= dt
				if f.windup_t <= 0.0:
					_resolve_ai_strike(f)

		# Earlier ranged throw anticipation (Astra Visual V0.5 frames 0..3 before ammo decrement!)
		if f.throw_windup_t > 0.0:
			if f.stagger_t > 0.0 or f.panicking:
				f.throw_windup_t = 0.0
				f.throwing = false
			else:
				f.throw_windup_t -= dt
				if f.throw_windup_t <= 0.0:
					_release_ai_throw(f)

		var pace := _fighter_speed(f)
		var seek := Vector2.ZERO
		if f.has_goal and f.stagger_t <= 0.0 and (f.windup_t <= 0.0 or f.charge_windup) and f.throw_windup_t <= 0.0:
			var to := f.goal - f.pos
			if f.detour_t > 0.0:
				f.detour_t -= dt
				if f.pos.distance_squared_to(f.detour) > 25.0: to = f.detour - f.pos
				else:
					f.detour_t = 0.0
					if not nav.clear_line(f.pos, f.goal): _go_round(f)     # the next corner, not back into the same rock
			if to.length_squared() > 16.0:
				var ground := map.speed_factor_at(f.pos)
				if ground < 1.0: ground = lerpf(ground, 1.0, (1.0 - f.rough) * 0.6)     # the light man loses less of his pace on bad ground
				var sp := pace * ground
				if f.in_ford and f.role == "legionario":
					sp *= 0.68
				if f.mounted: sp *= lerpf(cavalry_terrain_factor(f.pos), 1.0, f.horse_sure)
				if f.target == null: sp = minf(sp, to.length() * ARRIVE)
				seek = to.normalized() * sp

		var desired := seek + sep
		if seek == Vector2.ZERO and sep.length_squared() < JOSTLE * JOSTLE: desired = Vector2.ZERO
		# Our men step round one another; a Roman keeps his place in the rank, except among walls (R5C).
		var nimble := f.side == "lus" or walls or raid != null or f.mounted
		if nimble and seek.length_squared() > 25.0:
			desired += _avoidance(f, i, seek)
		var max_sp := pace * 1.28
		if desired.length() > max_sp:
			desired = desired.normalized() * max_sp
		var stake_factor := stake_speed_factor(f.pos)
		if f.mounted and stake_factor < 1.0:
			stake_factor *= 0.68
			f.charge_run = 0.0
			if f.charge_windup: stats["cavalry_charge_disrupted"] += 1
			f.charge_windup = false
		f.vel = f.vel.lerp(desired * stake_factor, ease12)

		var np := _slide_passable(f.pos, f.pos + f.vel * dt)
		var displacement := np - f.pos
		var moved := displacement.length()
		f.vel = displacement / dt
		f.pos = np
		if (nimble or f.target == null) and seek.length_squared() > 25.0:
			f.stuck_t = f.stuck_t + dt if moved < seek.length() * dt * 0.25 else 0.0
			if f.stuck_t > 0.5 and f.detour_t <= 0.0:
				f.stuck_t = 0.0
				_go_round(f)
		if f.mounted:
			if cavalry_terrain_factor(f.pos) < 0.85 or stake_speed_factor(f.pos) < 1.0:
				f.charge_run = 0.0
				if f.charge_windup: stats["cavalry_charge_disrupted"] += 1
				f.charge_windup = false
			if f.running and f.target != null and not f.panicking and f.vel.length() >= 65.0 and f.vel.normalized().dot(f.pos.direction_to(f.target.pos)) > 0.80 and cavalry_terrain_factor(f.pos) >= 0.85 and stake_speed_factor(f.pos) >= 1.0:
				f.charge_run = minf(CAVALRY_CHARGE_RUN + 1.0, f.charge_run + moved)
			elif f.windup_t <= 0.0:
				f.charge_run = maxf(0.0, f.charge_run - dt * 24.0)

		# Individual AI stamina consumption & recovery
		var open_col := (f.group != null and f.group.formation == Formation2D.FormationType.COLUMN)
		if f.mounted:
			var bad := 1.0 - cavalry_terrain_factor(f.pos)
			var gallop := f.vel.length() > f.horse_speed * 0.9
			f.horse_wind = clampf(f.horse_wind + (-(5.5 + bad * 8.0) if gallop else (7.0 if moved < 0.12 * turns else 3.5)) * dt, 0.0, 100.0)
			if not f.in_combat: _recover_stamina(f, 11.0 * dt)
			elif f.guard_pause_t > 0.0: _recover_stamina(f, 11.5 * dt)
		elif f.running and moved > 0.10:
			var run_drain := 8.5 * (0.70 if open_col else 1.0)
			_consume_stamina(f, run_drain * dt)
		elif f.in_ford and f.in_combat:
			_consume_stamina(f, 4.0 * dt)
		elif not f.in_combat:
			_recover_stamina(f, (13.5 if moved < 0.12 else 9.0) * dt)
		elif f.guard_pause_t > 0.0:
			_recover_stamina(f, 11.5 * dt)
		elif f.windup_t <= 0.0 and f.throw_windup_t <= 0.0 and f.strike_anim_t <= 0.0:
			_recover_stamina(f, 3.2 * dt)

		# Shielded AI fighters visibly hold guard during LINE/defend/guard-pause (drives Astra's block pose!)
		var has_shield := f.has_shield and (not f.shield_dropped) and (f.role in SHIELD_ROLES)
		var wants_guard := has_shield and f.in_combat and not f.panicking and not f.retreating and f.stagger_t <= 0.0 and f.windup_t <= 0.0 and f.throw_windup_t <= 0.0 and f.strike_anim_t <= 0.0 and f.stamina >= 6.0 and (f.guard_pause_t > 0.0 or (f.group != null and f.group.formation == Formation2D.FormationType.LINE and (f.group.order == "defend" or f.cooldown_t > 0.25)))
		if wants_guard:
			if not f.blocking:
				f.blocking = true
				f.block_hold_t = 0.0
			else:
				f.block_hold_t += dt
		else:
			f.blocking = false
			f.block_hold_t = 0.0

		if moved > 0.08:
			# Animation advances with actual travel, including slow terrain, not wall-clock time.
			f.anim_t += moved / (8.0 if f.panicking else 9.5)
			if f.vel.length_squared() > 144.0:
				f.foot_dust_t += dt
				if f.foot_dust_t >= (0.20 if f.panicking else (0.28 if f.running else 0.45 + float(f.id % 5) * 0.025)):
					f.foot_dust_t = 0.0
					fx_requested.emit({"kind": "splash" if f.in_ford else "dust", "pos": f.pos, "dir": -f.vel.normalized(), "scale": 0.68 if f.panicking else 0.55})

		var moving := f.vel.length_squared() > 25.0
		var combat_facing := not f.panicking and not f.retreating and (f.blocking or f.windup_t > 0.0 or f.throw_windup_t > 0.0 or f.strike_anim_t > 0.0)
		if combat_facing and f.target != null and f.target.alive:
			f.heading = lerp_angle(f.heading, (f.target.pos - f.pos).angle(), ease10)
		elif moving:
			f.heading = lerp_angle(f.heading, f.vel.angle(), ease10)
		elif f.target != null and f.target.alive:
			f.heading = lerp_angle(f.heading, (f.target.pos - f.pos).angle(), ease10)
		elif f.group != null:
			f.heading = lerp_angle(f.heading, f.group.heading, ease6)
		if moving and not combat_facing:
			if absf(f.vel.x) > 4.0:
				f.facing_left = f.vel.x < 0.0
		else:
			f.facing_left = cos(f.heading) < 0.0

		if f.target != null and f.target.alive and not f.target.extracted and not f.panicking and f.stagger_t <= 0.0 and f.windup_t <= 0.0 and f.throw_windup_t <= 0.0 and f.cooldown_t <= 0.0 and f.guard_pause_t <= 0.0:
			_try_start_ai_attack(f)

	# Hard positional depenetration pass
	for i in range(turn, fighters.size(), turns):
		var a := fighters[i]
		if not a.alive or a.extracted: continue
		for j in _touch[i]:
			if j < i: continue
			var b := fighters[j]
			if not b.alive or b.extracted: continue
			var diff := b.pos - a.pos
			var d2 := diff.length_squared()
			if d2 < HARD_MIN_DIST * HARD_MIN_DIST and (d2 > 0.0001 or built):
				if walls and not nav.clear_line(a.pos, b.pos): continue
				var d := sqrt(d2)
				var axis := diff / d if d > 0.01 else Vector2.from_angle(float(a.id % 8) * TAU / 8.0)
				var push := axis * ((HARD_MIN_DIST - d) * 0.52)
				if not (a.is_hero and control_mode == ControlMode.MODE_B_HYBRID):
					a.pos = _slide_passable(a.pos, a.pos - push)
				if not (b.is_hero and control_mode == ControlMode.MODE_B_HYBRID):
					b.pos = _slide_passable(b.pos, b.pos + push)

## The first corner of his own way to where he is going, for a man whom rock or a wall keeps from it.
func _go_round(f: Fighter) -> void:
	var route := nav.find_path(f.pos, f.goal)
	if not route.is_empty() and route[0] != f.goal:
		f.detour = route[0]
		f.detour_t = 2.5

func _throws(f: Fighter) -> bool:
	return f.ammo > 0 and (f.role == "fundeiro" or f.role == "velite" or f.javelins)

func _try_start_ai_attack(f: Fighter) -> void:
	var t := f.target
	var d := f.pos.distance_to(t.pos)
	var holding := f.group != null and f.group.ambush_hold
	var is_ranged := not holding and _throws(f) and not (f.javelins and d < 46.0)
	if is_ranged:
		var max_r := (225.0 if f.on_high_ground else 185.0) if f.role == "fundeiro" else f.throw_reach
		if d <= max_r and d >= 34.0:
			var dir := (t.pos - f.pos).normalized() if d > 0.5 else Vector2(cos(f.heading), sin(f.heading))
			var fat_m := 1.24 if f.fatigue_tier == 2 else (1.10 if f.fatigue_tier == 1 else 1.0)
			f.throw_windup_max = THROW_WINDUP_AI_S * fat_m
			f.throw_windup_t = f.throw_windup_max
			f.throwing = true
			f.throw_dir = dir
			f.throw_target = t
			f.heading = atan2(dir.y, dir.x)
			f.facing_left = dir.x < 0.0
			_consume_stamina(f, 7.5 * _specialist_stamina_factor(f, "throw"))
			var pkind := "sling" if f.role == "fundeiro" else "javelin"
			anim_event.emit({"type": "throw_windup", "id": f.id, "side": f.side, "role": f.role, "kind": pkind, "pos": f.pos, "dir": dir, "dur": f.throw_windup_max, "ammo": f.ammo})
		return

	if walls and not nav.clear_line(f.pos, t.pos):
		return # no melee through the stockade
	var ready_charge := cavalry_can_charge(f)
	var reach := 58.0 if ready_charge else (40.0 if f.weapon == WeaponKind.SPEAR else 29.0)
	if d <= reach:
		# Natural frontage crowding: in tight passes, 3+ frontal attackers jockey for room against a cohesive line
		# (flankers, rear attackers, and strikes against isolated/broken targets bypass frontage friction completely!)
		var atk_dir := (t.pos - f.pos).normalized() if d > 0.5 else Vector2(cos(f.heading), sin(f.heading))
		if not ready_charge and t.cohesion >= 0.30 and t.attackers_count >= 2 and _classify_arc(t, atk_dir) == "front" and rng.randf() < 0.70:
			f.guard_pause_t = rng.randf_range(0.75, 1.25)
			return
		# If heavily winded/exhausted, catch breath in guard stance before swinging again
		if f.stamina < 24.0 and rng.randf() < 0.65:
			f.guard_pause_t = rng.randf_range(1.25, 1.85)
			f.exchange_count = 0
			anim_event.emit({"type": "disengage", "id": f.id, "side": f.side, "pos": f.pos, "dir": -Vector2(cos(f.heading), sin(f.heading))})
			return
		var fat_w := 1.28 if f.fatigue_tier == 2 else (1.10 if f.fatigue_tier == 1 else 1.0)
		f.charge_windup = ready_charge
		f.windup_max = (0.50 if f.charge_windup else WINDUP_S) * (1.20 if f.wavering else 1.0) * fat_w
		f.windup_t = f.windup_max
		if f.charge_windup:
			stats["cavalry_charge_started"] += 1
			fx_requested.emit({"kind": "charge", "pos": f.pos, "dir": atk_dir, "scale": 1.0})
			f.charge_cd = CAVALRY_CHARGE_CD
			f.horse_wind = maxf(0.0, f.horse_wind - 14.0)
			f.charge_run = 0.0
			fx_requested.emit({"kind": "dust", "pos": f.pos, "dir": -atk_dir, "scale": 1.3})
		f.windup_target = t
		f.windup_weapon = f.weapon
		f.windup_heavy = false
		f.windup_dir = atk_dir
		f.heading = atan2(f.windup_dir.y, f.windup_dir.x)
		f.facing_left = f.windup_dir.x < 0.0
		_consume_stamina(f, 9.0 * _specialist_stamina_factor(f, "melee"))
		anim_event.emit({"type": "attack_windup", "id": f.id, "side": f.side, "role": f.role, "weapon": f.windup_weapon, "heavy": false, "pos": f.pos, "dir": f.windup_dir, "dur": f.windup_max})

func _release_ai_throw(f: Fighter) -> void:
	f.throwing = false
	var t := f.throw_target
	f.throw_target = null
	if not f.alive or f.extracted or f.ammo <= 0 or (f.group != null and f.group.ambush_hold): return
	f.ammo -= 1
	var fat_cd := 1.48 if f.fatigue_tier == 2 else (1.20 if f.fatigue_tier == 1 else 1.0)
	f.cooldown_t = (2.65 if f.role == "fundeiro" else 2.95) * (1.25 if f.wavering else 1.0) * fat_cd * rng.randf_range(0.88, 1.15)
	f.strike_anim_t = 0.24
	var aim_pt := (t.pos + t.vel * 0.16) if (t != null and t.alive and not t.extracted) else (f.pos + f.throw_dir * 110.0)
	var spread := 11.0 if f.fatigue_tier == 2 else 8.0
	var lead := aim_pt + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
	var dir := (lead - f.pos).normalized()
	var d := f.pos.distance_to(aim_pt)
	f.strike_dir = dir
	var is_amb := f.ambush_ready
	f.ambush_ready = false
	var p := Projectile.new()
	p.from = f.pos
	p.pos = f.pos + dir * 6.0
	p.vel = dir * ((285.0 if f.on_high_ground else 255.0) if f.role == "fundeiro" else 290.0)
	p.side = f.side
	p.kind = "sling" if f.role == "fundeiro" else "javelin"
	p.dmg = ((19.5 if f.on_high_ground else 16.0) if f.role == "fundeiro" else f.throw_damage) * _exp_dmg_mult(f.experience) * f.throw_mult
	if is_amb: p.dmg *= 1.30 * f.ambush_mult
	p.high_ground = f.on_high_ground
	p.ambush_shot = is_amb
	p.max_t = clampf(d / p.vel.length() + 0.18, 0.25, 1.05)
	p.arc_h = 24.0 if f.role == "fundeiro" else 14.0
	p.attacker = f
	p.pierce = f.throw_pierce
	projectiles.append(p)
	stats["thrown"] = int(stats.get("thrown", 0)) + 1
	sfx_requested.emit("sling", f.pos)
	anim_event.emit({"type": "throw_release", "id": f.id, "side": f.side, "role": f.role, "kind": p.kind, "pos": f.pos, "dir": dir, "ammo": f.ammo})

func _resolve_ai_strike(f: Fighter) -> void:
	var t := f.windup_target
	f.windup_target = null
	var charge := f.charge_windup and f.mounted and cavalry_terrain_factor(f.pos) >= 0.85 and stake_speed_factor(f.pos) >= 1.0
	f.charge_windup = false
	f.strike_anim_t = 0.24
	f.strike_dir = f.windup_dir
	var fat_cd := 1.60 if f.fatigue_tier == 2 else (1.25 if f.fatigue_tier == 1 else 1.0)
	f.cooldown_t = 1.85 * (1.22 if f.wavering else 1.0) * fat_cd * rng.randf_range(0.86, 1.16)
	f.lunge_off = f.windup_dir * (8.5 if f.weapon == WeaponKind.SPEAR else 6.8)
	anim_event.emit({"type": "attack_release", "id": f.id, "side": f.side, "role": f.role, "weapon": f.windup_weapon, "heavy": false, "pos": f.pos, "dir": f.windup_dir})

	# Natural guard/breath cadence after 2-3 consecutive exchanges
	f.exchange_count += 1
	var max_exch := 2 if f.fatigue_tier >= 1 else 3
	if f.exchange_count >= max_exch:
		f.exchange_count = 0
		var p_min := 1.30 if f.fatigue_tier == 0 else (1.60 if f.fatigue_tier == 1 else 2.00)
		f.guard_pause_t = rng.randf_range(p_min, p_min + 0.70)
		anim_event.emit({"type": "disengage", "id": f.id, "side": f.side, "pos": f.pos, "dir": -f.windup_dir})

	if t == null or not t.alive or t.extracted: return
	var reach := 44.0 if f.weapon == WeaponKind.SPEAR else 33.0
	if f.pos.distance_to(t.pos) > reach: return
	if t.dodge_t > 0.0:
		return

	var dir := (t.pos - f.pos).normalized()
	if charge and _braced_spear(t, dir):
		stats["cavalry_repulsed"] += 1
		f.stagger_t = maxf(f.stagger_t, 0.65)
		f.knock_off -= dir * 9.0
		_consume_stamina(t, 6.0)
		_shock_morale(f, 8.0)
		_damage_fighter(f, 14.0, t, -dir, true)     # the man is carried onto the point
		fx_requested.emit({"kind": "shield_block", "pos": (f.pos + t.pos) * 0.5, "dir": dir, "scale": 1.2})
		sfx_requested.emit("shield_block", t.pos)
		return
	var dmg := rng.randf_range(9.8, 13.4)
	if charge:
		stats["cavalry_charges"] += 1
		# R10-A: a horse does not run onto a line that stands shoulder to shoulder; it goes through men who do not.
		if t.order_kept > 0.55 and _classify_arc(t, dir) == "front": dmg *= 0.8
		else:
			dmg *= 1.55
			_shock_morale(t, 9.0)
	if f.role == "espadeiro": dmg *= 1.08    # Falcata cleave bite
	if f.role == "lanceiro": dmg *= 1.05     # Spear reach & thrust
	if f.role == "legionario": dmg *= 1.02
	if f.mounted: dmg *= 1.06
	if f.is_officer: dmg *= 1.16
	if f.is_hero: dmg *= 1.32
	dmg *= _exp_dmg_mult(f.experience)
	if f.fatigue_tier == 1: dmg *= 0.90
	elif f.fatigue_tier == 2: dmg *= 0.76
	if f.group != null and f.group.formation == Formation2D.FormationType.WEDGE and f.running:
		dmg *= 1.10
	if f.on_high_ground and not t.on_high_ground: dmg *= 1.15
	var is_ambush := f.ambush_ready
	if is_ambush:
		dmg *= 1.36 * f.ambush_mult
		f.ambush_ready = false
		stats["ambush_strikes"] += 1

	# Viriato active directional Caetra block & PERFECT PARRY
	if t.is_hero and t.blocking:
		var block_dot := t.aim_dir.dot(-dir)
		if block_dot >= ARC_FRONT_MIN_DOT:
			if t.block_hold_t <= PARRY_WINDOW_S:
				stats["hero_parries"] += 1
				_recover_stamina(t, 20.0)
				t.parry_flash_t = 0.28
				f.stagger_t = 1.50
				f.knock_off -= dir * 18.0
				f.hit_dir = -dir
				f.hit_recoil_t = 0.26
				f.pos = _slide_passable(f.pos, f.pos - dir * 10.0)
				_shock_morale(f, 13.0)
				fx_requested.emit({"kind": "parry", "pos": (f.pos + t.pos) * 0.5, "dir": t.aim_dir, "scale": 1.55})
				sfx_requested.emit("rally", t.pos)
				anim_event.emit({"type": "parry", "id": t.id, "attacker_id": f.id, "pos": t.pos, "dir": t.aim_dir})
				return
			else:
				_consume_stamina(t, 7.5)
				t.knock_off += dir * 4.5
				t.block_recoil_t = 0.20
				fx_requested.emit({"kind": "shield_block", "pos": (f.pos + t.pos) * 0.5, "dir": dir, "scale": 1.15})
				sfx_requested.emit("shield_block", t.pos)
				anim_event.emit({"type": "block_impact", "id": t.id, "attacker_id": f.id, "side": t.side, "pos": t.pos, "dir": dir, "chip_dmg": dmg * 0.12, "cohesive": true})
				_damage_fighter(t, dmg * 0.12, f, dir)
				return

	var arc := _classify_arc(t, dir)
	var mid := (f.pos + t.pos) * 0.5
	var is_spear := (f.weapon == WeaponKind.SPEAR)
	var block_ch := _compute_block_chance(t, f, arc, is_spear)
	var blocked := (not is_ambush) and (block_ch > 0.0) and (rng.randf() < block_ch)

	if blocked:
		var chip := 0.11 if t.cohesion >= 0.45 else 0.15
		dmg *= chip
		t.knock_off += dir * 3.0
		t.block_recoil_t = 0.20
		_consume_stamina(t, 6.5 * (1.0 - t.cohesion * 0.25))
		fx_requested.emit({"kind": "shield_block", "pos": mid, "dir": dir, "scale": 0.94})
		sfx_requested.emit("shield_block", mid)
		anim_event.emit({"type": "block_impact", "id": t.id, "attacker_id": f.id, "side": t.side, "pos": t.pos, "dir": dir, "chip_dmg": dmg, "cohesive": t.cohesion >= 0.45})
	elif arc == "rear" or is_ambush:
		dmg *= (1.42 if arc == "rear" else 1.25)
		if t.support_allies == 0 and t.foes_near >= 2:
			dmg *= 1.25
		t.knock_off += dir * 10.5
		t.stagger_t = maxf(t.stagger_t, 0.35)
		_shock_morale(t, 14.0 if is_ambush else 12.0)
		fx_requested.emit({"kind": "flank_crit", "pos": mid, "dir": dir, "scale": 1.12, "arc": arc})
		sfx_requested.emit("crit_cleave", mid)
		anim_event.emit({"type": "stagger", "id": t.id, "pos": t.pos, "dir": dir, "dur": 0.35})
	elif arc == "flank":
		dmg *= 1.24
		if t.support_allies == 0 and t.foes_near >= 2:
			dmg *= 1.24
		t.knock_off += dir * 8.5
		t.stagger_t = maxf(t.stagger_t, 0.22)
		_shock_morale(t, 8.5)
		fx_requested.emit({"kind": "flank_crit", "pos": mid, "dir": dir, "scale": 1.02, "arc": arc})
		sfx_requested.emit("crit_cleave", mid)
	else:
		# Clean frontal unblocked hit (mitigated by disciplined LINE cohesion)
		if t.cohesion > 0.0:
			dmg *= (1.0 - t.cohesion * 0.26)
		if t.support_allies == 0 and t.foes_near >= 2:
			dmg *= 1.25
		t.knock_off += dir * (8.0 if is_spear else 5.5)
		if is_spear:
			t.pos = _slide_passable(t.pos, t.pos + dir * 3.5)
		fx_requested.emit({"kind": "thrust" if is_spear else "slash", "pos": mid, "dir": dir, "scale": 1.0})
		sfx_requested.emit("clash", mid)

	_damage_fighter(t, dmg, f, dir)

func _damage_fighter(t: Fighter, dmg: float, attacker: Fighter, dir: Vector2, rider := false) -> void:
	if not t.alive or t.extracted: return
	if attacker != null:
		if aftermath.is_empty():     # cutting down men who run teaches nobody anything
			attacker.fought = true
			t.fought = true
		if attacker.pos.distance_squared_to(t.pos) < 3600.0 and not (_throws(attacker) and not attacker.javelins):
			for sq: Squad in [attacker.group, t.group]:   # hand to hand: a rank under stones is still waiting
				if sq != null: sq.quiet_t = 0.0
		dmg *= attacker.dmg_mult * (LEAD_DAMAGE if attacker.led else 1.0)
	dmg *= t.guard_mult
	# Experimental pacing: preserve directional advantage, avoid instant melee collapse.
	if attacker != null:
		dmg *= 0.72
		if t.order_kept > 0.0 and _classify_arc(t, dir) == "front": dmg *= 1.0 - ORDER_TAKEN * _wall(t)
	if t.mounted and not rider and attacker != null and rng.randf() < (HORSE_SHOT if attacker.pos.distance_squared_to(t.pos) > 46.0 * 46.0 else HORSE_HIT):
		fx_requested.emit({"kind": "damage", "id": t.id, "pos": t.pos, "dir": dir, "scale": clampf(dmg / 22.0, 0.6, 1.4)})
		t.horse_hp -= dmg
		if t.horse_hp <= 0.0: _horse_falls(t, attacker, dir)
		return
	t.hp -= dmg
	if attacker != null:
		var how := "%s_%s" % [attacker.side, "missile" if attacker.pos.distance_squared_to(t.pos) > 46.0 * 46.0 else "hand"]
		stats[how] = float(stats.get(how, 0.0)) + dmg
	if raid != null:
		raid.on_hit(t, attacker)
	if dmg > 0.0:
		fx_requested.emit({"kind": "damage", "id": t.id, "pos": t.pos, "dir": dir, "scale": clampf(dmg / 22.0, 0.6, 1.4)})
	t.hit_flash_t = 0.14
	t.hit_recoil_t = 0.20
	t.hit_dir = dir
	if t.hp < t.max_hp * 0.42:
		t.wounded = true
	_shock_morale(t, dmg * 0.032)
	if t.hp <= 0.0:
		t.alive = false
		t.death_t = 0.30
		t.death_dir = dir
		t.windup_t = 0.0
		t.throw_windup_t = 0.0
		t.throwing = false
		t.blocking = false
		if t.mounted: t.horse_lost = "loose"
		t.knock_off = dir * 14.0
		t.pos = _slide_passable(t.pos, t.pos + dir * 7.0)
		if raid != null:
			raid.on_death(t)
		if attacker != null and attacker.side != t.side:
			attacker.kills += 1
			if attacker.is_hero:
				stats["hero_kills"] += 1
		if t.group != null:
			if t.group.members.size() > 2: t.group.lost_share += 1.0 / t.group.members.size()
			t.group.morale = maxf(0.0, t.group.morale - 11.4 * (1.0 - t.group.cohesion * 0.35) * _share(t.group))     # as much as a death cost a band of eight
			for m in t.group.alive_members():
				if m.morale_cd_t <= 0.0 and m.pos.distance_squared_to(t.pos) < SEEN_TO_FALL * SEEN_TO_FALL:
					_shock_morale(m, 2.8, true, true)
		fx_requested.emit({"kind": "kill", "pos": t.pos, "dir": dir, "scale": 1.4 if (t.is_officer or t.is_hero) else 1.05})
		sfx_requested.emit("kill_drop", t.pos)
		anim_event.emit({"type": "death_start", "id": t.id, "side": t.side, "role": t.role, "pos": t.pos, "dir": dir, "dur": 0.30})
		if t.side == "lus":
			stats["lus_dead"] += 1
			if t.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
				control_mode = ControlMode.MODE_A_TACTICAL
		else:
			stats["rom_dead"] += 1
		if t.is_officer or t.is_hero:
			_leader_falls(t)

## R10-A: the horse is killed under him. He is the same man, with the same number and in the same band, on his own feet.
func _horse_falls(f: Fighter, by: Fighter, dir: Vector2) -> void:
	f.mounted = false
	f.horse_hp = 0.0
	f.horse_lost = "killed"
	f.charge_windup = false
	f.charge_run = 0.0
	f.windup_t = 0.0
	f.throw_windup_t = 0.0
	f.throwing = false
	f.stagger_t = maxf(f.stagger_t, 1.1)
	f.knock_off = dir * 9.0
	fallen_horses.append({"pos": f.pos, "left": f.facing_left, "side": f.side})
	stats["%s_horses_dead" % f.side] = int(stats.get("%s_horses_dead" % f.side, 0)) + 1
	fx_requested.emit({"kind": "kill", "pos": f.pos, "dir": dir, "scale": 1.3})
	sfx_requested.emit("kill_drop", f.pos)
	_shock_morale(f, 12.0)
	f.hp = maxf(1.0, f.hp - rng.randf_range(4.0, 14.0))     # the fall; it takes a blow to kill him
	if by != null and by.side != f.side: by.horses_felled += 1

## R10-A: horsemen do not stand and fence. After a few seconds at blows they ride clear, draw breath and come again at the same
## enemies. True while that is what they are doing.
func _ride(sq: Squad) -> bool:
	if sq.ride == "":
		if sq.order != "attack" or not in_melee(sq):
			if sq.order != "attack": sq.ride_t = 0.0
			return false
		sq.ride_t += AI_DT
		if sq.ride_t < RIDE_IN_S: return false
		var c := sq.centroid()
		var foe := sq.target_squad
		if foe == null or foe.alive_count() == 0:
			var one: Fighter = null
			for m in sq.alive_members():
				if m.target != null: one = m.target
			foe = one.group if one != null else null
		if foe == null: return false
		var away := foe.centroid().direction_to(c)
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
			var p := nav.project_passable((c + away.rotated(turn) * RIDE_OUT).clamp(Vector2(30, 30), Vector2(map.width_px - 30, map.height_px - 30)), c)
			var route := nav.find_path(c, p)
			if route.is_empty() or p.distance_to(c) < RIDE_OUT * 0.5: continue
			_reset_order_members(sq)
			sq.ride = "out"
			sq.ride_foe = foe
			sq.order = "move"
			sq.target_squad = null
			sq.anchor = c
			sq.goal_anchor = p
			sq.target_heading = p.angle_to_point(foe.centroid())
			sq.path = route
			sq.path_i = 0
			stats["rode_clear"] = int(stats.get("rode_clear", 0)) + 1
			return true
		sq.ride_t = 0.0
		return false
	sq.ride_t += AI_DT
	var up := sq.alive_members()
	var wind: float = up.reduce(func(sum, m): return sum + (m.horse_wind if m.mounted else 100.0), 0.0) / maxf(up.size(), 1.0)
	if sq.ride_t < 9.0 + RIDE_IN_S and (sq.path_i < sq.path.size() or wind < 45.0): return true
	sq.ride = ""
	sq.ride_t = 0.0
	var found := _way_to_fight(sq, sq.centroid(), sq.ride_foe) if sq.side == "lus" else {}
	if not found.is_empty(): _set_on(sq, found)
	sq.cavalry_engaged = false
	sq.cavalry_flanking = false
	return false

## R10-A: what became of every man, by his number: {id, side, band, kind, officer, fate, kills, hp, horse}. fate: standing | dead |
## fled (broke and ran) | withdrew (left in order). horse: "" for a man on foot, else kept | killed | loose.
func roll() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in fighters:
		var fate := "dead" if not f.alive else "fled" if f.panicking or (f.extracted and f.side == "rom") else "withdrew" if f.extracted else "standing"
		out.append({"id": f.id, "side": f.side, "band": f.group.id, "kind": f.role, "officer": f.is_officer, "fate": fate, "kills": f.kills, "hp": maxf(0.0, f.hp), "max_hp": f.max_hp,
			"horse": "" if f.role not in HORSE else ("kept" if f.horse_lost == "" else f.horse_lost)})
	return out

## Localised shock for the men who saw their leader die, with distance and cohesion falloff. R4: Viriato's death weighs on
## his band as a centurion's does on his, so a chief who fights alone is a risk to everybody.
func _leader_falls(t: Fighter) -> void:
	for sq in (lus_squads if t.side == "lus" else rom_squads):
		if sq.routed or sq.alive_count() == 0: continue
		var sd := sq.centroid().distance_to(t.pos)
		if sd <= OFFICER_SHOCK_RADIUS:
			var falloff := 1.0 - 0.5 * (sd / OFFICER_SHOCK_RADIUS)
			sq.morale = maxf(0.0, sq.morale - 10.0 * falloff * (1.0 - sq.cohesion * 0.35))
	for m in fighters:
		if m.side == t.side and m.alive and not m.extracted and not m.panicking:
			var md := m.pos.distance_to(t.pos)
			if md <= OFFICER_SHOCK_RADIUS:
				var falloff := 1.0 - 0.5 * (md / OFFICER_SHOCK_RADIUS)
				_shock_morale(m, 12.0 * falloff, false)
	fx_requested.emit({"kind": "morale_break", "pos": t.pos, "dir": Vector2.UP, "scale": 1.55})
	sfx_requested.emit("rout", t.pos)

func _first_projectile_target(p: Projectile, previous: Vector2) -> Fighter:
	const HIT_RADIUS := 18.0
	# Preserve the proven AI combat balance. Only direct Viriato throws use
	# swept first-contact selection; other fighters keep their previous hit rule.
	if p.attacker == null or not p.attacker.is_hero:
		for j in _men_within("lus" if p.side == "rom" else "rom", p.pos, HIT_RADIUS):
			if fighters[j].dodge_t <= 0.0: return fighters[j]
		return null
	var best: Fighter = null
	var best_t := INF
	var best_d := INF
	var max_distance := HIT_RADIUS + previous.distance_to(p.pos)
	for f in fighters:
		if f.side == p.side or not f.alive or f.extracted or f.dodge_t > 0.0: continue
		var distance := previous.distance_squared_to(f.pos)
		if distance > max_distance * max_distance: continue
		var entry := 0.0 if distance <= HIT_RADIUS * HIT_RADIUS else Geometry2D.segment_intersects_circle(previous, p.pos, f.pos, HIT_RADIUS)
		if entry < 0.0: continue
		if entry < best_t or (is_equal_approx(entry, best_t) and (distance < best_d or (is_equal_approx(distance, best_d) and best != null and f.id < best.id))):
			best = f
			best_t = entry
			best_d = distance
	return best

func _step_projectiles(dt: float) -> void:
	var keep: Array[Projectile] = []
	for p in projectiles:
		if p.done: continue
		var previous := p.pos
		p.t += dt
		p.pos += p.vel * dt
		if p.t >= p.max_t or _projectile_blocked(p.pos):
			p.done = true
			continue
		var dir := p.vel.normalized()
		var f := _first_projectile_target(p, previous)
		if f != null:
			p.done = true
			var arc := _classify_arc(f, dir)
			# Men in loose order are hard to hit, men packed together easy (R5C).
			var exposed: float = MISSILE_EXPOSURE[f.group.formation] if f.group != null else 1.0
			if f.is_hero and f.blocking and f.aim_dir.dot(-dir) >= ARC_FRONT_MIN_DOT:
				f.block_recoil_t = 0.20
				_consume_stamina(f, 6.0)
				fx_requested.emit({"kind": "shield_block", "pos": p.pos, "dir": dir, "scale": 1.15})
				sfx_requested.emit("shield_block", p.pos)
				anim_event.emit({"type": "block_impact", "id": f.id, "attacker_id": p.attacker.id if p.attacker != null else 0, "side": f.side, "pos": f.pos, "dir": dir, "chip_dmg": 0.0, "cohesive": true})
			elif (not p.ambush_shot) and arc == "front" and f.role in ["legionario", "lanceiro", "espadeiro"] and f.stagger_t <= 0.0 and not f.panicking and f.has_shield and not f.shield_dropped and f.stamina >= 5.0 and rng.randf() < clampf(0.44 + f.cohesion * 0.28 + _exp_block_bonus(f.experience) + _wall(f) * ORDER_BLOCK - (0.14 if p.kind == "javelin" else 0.0) - p.pierce, 0.05, 0.80):
				# Cohesive frontal shield block against missile fire!
				f.block_recoil_t = 0.20
				_consume_stamina(f, 5.5 * (1.0 - f.cohesion * 0.25))
				var chip_dmg := p.dmg * 0.14 * exposed
				fx_requested.emit({"kind": "shield_block", "pos": p.pos, "dir": dir, "scale": 0.96})
				sfx_requested.emit("shield_block", p.pos)
				anim_event.emit({"type": "block_impact", "id": f.id, "attacker_id": p.attacker.id if p.attacker != null else 0, "side": f.side, "pos": f.pos, "dir": dir, "chip_dmg": chip_dmg, "cohesive": f.cohesion >= 0.45})
				_damage_fighter(f, chip_dmg, p.attacker, dir)
			else:
				if p.attacker != null and p.attacker.is_hero:
					stats["hero_throws_hit"] += 1
				var pdmg := p.dmg * exposed * (1.0 - 0.45 * map.cover_at(f.pos))     # R10-A: trees take their part
				if arc == "rear": pdmg *= 1.25
				elif arc == "flank": pdmg *= 1.12
				if p.ambush_shot:
					stats["ambush_strikes"] += 1
					_shock_morale(f, 12.0)
				var hero_missile := p.attacker != null and p.attacker.is_hero
				f.knock_off += dir * (5.0 if hero_missile else 9.0)
				f.stagger_t = maxf(f.stagger_t, 0.18 if hero_missile else 0.30)
				var crit := arc != "front" or p.ambush_shot
				fx_requested.emit({"kind": "flank_crit" if crit else ("thrust" if p.kind == "javelin" else "slash"), "pos": p.pos, "dir": dir, "scale": 1.12 if crit else 0.86, "arc": arc})
				sfx_requested.emit("crit_cleave" if crit else "clash", p.pos)
				_damage_fighter(f, pdmg, p.attacker, dir)
		if not p.done:
			keep.append(p)
	projectiles = keep

## Panicked fugitives and troops withdrawn before seizure escape alive but carry no supplies.
func _extract_orderly(f: Fighter) -> void:
	if not f.alive or f.extracted or f.panicking: return
	f.extracted = true
	stats["lus_extracted"] += 1
	if raid != null: raid.on_extract(f)
	if place != null: place.on_extract(f)
	if mission_kind == "raid_extract" and cart != null and cart.captured:
		raid_extracted += 1
		if f.is_hero: raid_leader_extracted = true

func raid_supplies_recovered() -> bool:
	# A campaign band that took the cart and broke every Roman owns the field: nobody is left to run from.
	if campaign and mission_kind == "raid_extract" and cart != null and cart.captured and int(stats.get("rom_alive", 1)) == 0:
		return true
	return mission_kind == "raid_extract" and cart != null and cart.captured and hero != null and hero.alive and raid_leader_extracted and raid_extracted >= mission_required

func mission_briefing() -> String:
	if mission_kind == "raid_extract":
		if mission_required == 1: return tr("Seize the cart, then withdraw %s.") % hero_squad.name
		return tr("Seize the cart, then withdraw %s and %d companions.") % [hero_squad.name, mission_required - 1]
	if raid != null:
		return raid.briefing()
	if place != null:
		return place.briefing()
	if mission_kind == "camp_assault":
		return tr("Seize the command courtyard with %d warriors for %ds, then defeat the garrison.") % [mission_required, ceili(mission_hold_s)]
	if mission_kind == "hold_zone":
		return tr("Hold the neck with %d steady warriors for %ds.") % [mission_required, ceili(mission_hold_s)]
	return ""

func _update_mission(dt: float) -> void:
	if mission_kind not in ["hold_zone", "camp_assault"]: return
	mission_lus_in_zone = 0
	mission_rom_in_zone = 0
	for f in fighters:
		if not f.alive or f.extracted or f.panicking or f.pos.distance_squared_to(mission_zone) > mission_radius * mission_radius: continue
		if f.side == "lus": mission_lus_in_zone += 1
		else: mission_rom_in_zone += 1
	if mission_lus_in_zone >= mission_required and mission_rom_in_zone == 0:
		mission_hold_progress = minf(mission_hold_s, mission_hold_progress + dt)

func mission_status_text() -> String:
	var remaining := ceili(maxf(0.0, time_limit_s - sim_time))
	if mission_kind == "raid_extract":
		if raid_supplies_recovered():
			return tr("Supplies safe · Withdraw or defeat Romans")
		var secured := cart != null and cart.captured
		var leader_status := tr("safe" if raid_leader_extracted else ("left early" if hero != null and hero.extracted else "in field"))
		return tr("%s · Withdraw %d/%d · Leader %s · %ds") % [tr("Supplies secured" if secured else "Seize supplies"), raid_extracted, mission_required, leader_status, remaining]
	if raid != null:
		return raid.status_text()
	if place != null:
		return place.status_text()
	if mission_kind == "camp_assault":
		if mission_hold_progress >= mission_hold_s:
			return tr("Command courtyard secured · Defeat the remaining garrison")
		return tr("Courtyard %d/%ds · %d/%d warriors · %s · %ds") % [floori(mission_hold_progress), ceili(mission_hold_s), mission_lus_in_zone, mission_required, tr("Contested" if mission_rom_in_zone > 0 else "Secure the courtyard"), remaining]
	if mission_kind == "hold_zone":
		if mission_hold_progress >= mission_hold_s:
			return tr("Position held · Withdraw or defeat Romans")
		var status := "Contested" if mission_rom_in_zone > 0 else ("Holding" if mission_lus_in_zone >= mission_required else "Need defenders")
		return tr("Hold %d/%ds · %d/%d in zone · %s · %ds") % [floori(mission_hold_progress), ceili(mission_hold_s), mission_lus_in_zone, mission_required, tr(status), remaining]
	return ""

func _finish_mission(verdict: String, reason: String) -> void:
	mission_outcome = reason
	stats["mission_kind"] = mission_kind
	stats["mission_outcome"] = mission_outcome
	stats["hold_seconds"] = snappedf(mission_hold_progress, 0.1)
	stats["raid_extracted"] = raid_extracted
	stats["mission_required"] = mission_required
	_finish(verdict)

func _check_end() -> void:
	var lus_n := 0
	for f in fighters:
		if f.side == "lus" and f.alive and not f.extracted and not f.panicking: lus_n += 1
	var rom_n := 0
	for rsq in rom_squads:
		if not rsq.routed:
			for m in rsq.alive_members():
				if not m.panicking: rom_n += 1
	stats["lus_alive"] = lus_n
	stats["rom_alive"] = rom_n
	if not aftermath.is_empty():
		if lus_n == 0 or sim_time - float(aftermath.at) >= linger: conclude()
		return

	if mission_kind == "raid_extract":
		if raid_supplies_recovered():
			# The supplies are safe, but leave control with the player while both sides
			# still have fighting troops. The extraction deadline no longer applies.
			if lus_n == 0 or rom_n == 0:
				_finish_mission("VICTORY", "Supplies secured and the raid completed.")
		elif not campaign and (hero == null or not hero.alive):      # R5C: in the campaign his men can still win the field, and him
			_finish_mission("DEFEAT", "%s fell during the raid." % hero_squad.name)
		elif cart == null or cart.escaped:
			_finish_mission("DEFEAT", "The Roman supplies escaped.")
		elif lus_n == 0:
			_finish_mission("DEFEAT", "Not enough warriors withdrew with the supplies.")
		elif sim_time >= time_limit_s:
			_finish_mission("DEFEAT", "Time expired before extraction.")
		return
	if raid != null:
		raid.check_end(lus_n, rom_n)
		return
	if place != null:
		place.check_end(lus_n, rom_n)
		return
	if mission_kind == "camp_assault":
		if lus_n == 0:
			_finish_mission("DEFEAT", "The assault force was lost or withdrew.")
		elif rom_n == 0 and mission_hold_progress >= mission_hold_s:
			_finish_mission("VICTORY", "Command courtyard captured and garrison defeated.")
		elif sim_time >= time_limit_s and mission_hold_progress < mission_hold_s:
			_finish_mission("DEFEAT", "The assault failed to secure the camp in time.")
		return
	if mission_kind == "hold_zone":
		if mission_hold_progress >= mission_hold_s:
			if lus_n == 0:
				if int(stats.get("lus_extracted", 0)) > 0:
					_finish_mission("VICTORY", "The neck was held and survivors withdrew.")
				else:
					_finish_mission("DEFEAT", "The neck was held, but the defending force was lost.")
			elif rom_n == 0:
				_finish_mission("VICTORY", "The neck was held and the Roman assault defeated.")
		elif lus_n == 0:
			_finish_mission("DEFEAT", "The defending force was lost or withdrew.")
		elif sim_time >= time_limit_s:
			_finish_mission("DEFEAT", "Time expired before the neck was secured.")
		return

	var rom_broken := int(stats.get("rom_dead", 0)) + int(stats.get("rom_routed", 0))
	var lus_ext := int(stats.get("lus_extracted", 0))
	# R4: in the campaign leaving the field is a victory only with the convoy taken. Five dead Romans and a withdrawal are not one.
	var extract_win := allow_extract_victory and lus_n == 0 and (
		(cart != null and ((cart.captured and lus_ext >= 1) or (not campaign and lus_ext >= 5 and rom_broken >= 10)))
		or (not campaign and cart == null and lus_ext >= 6 and rom_broken >= 5)
	)
	if rom_n == 0 or extract_win:
		_finish("VICTORY", "You got away with the supplies." if rom_n > 0 else "The enemy is beaten and running." if int(stats.get("rom_dead", 0)) * 2 < _side.rom.size() else "Few of the enemy are left alive.")
	elif lus_n == 0 or (cart != null and cart.escaped and rom_n > 6):
		_finish("DEFEAT", "The carts got away, with their escort." if lus_n > 0 else "Your men left the field." if lus_ext > 0 else "Nobody is left to fight on.")

## The beaten have been run after long enough: the battle closes on what is on the field now, once.
func conclude() -> void:
	if ended or aftermath.is_empty(): return
	if raid != null: stats["raid"] = raid.result()
	if place is VillageWatch: stats.village.militia = place.result().militia     # the rest was settled when it was won
	_finish(aftermath.verdict, str(stats.reason))

func _finish(verdict: String, reason := "") -> void:
	if ended: return
	stats["reason"] = mission_outcome if reason == "" else reason
	if aftermath.is_empty(): stats["more_fled"] = int(stats.get("rom_panicked", 0)) > int(stats.get("rom_dead", 0))
	# Won by coming away with the goods, with Viriato already gone: there is no field left to walk.
	if linger > 0.0 and aftermath.is_empty() and verdict == "VICTORY" and int(stats.get("rom_alive", 0)) == 0 and int(stats.get("lus_alive", 0)) > 0 and not hero.extracted:
		aftermath = {"verdict": verdict, "at": sim_time}
		stats["verdict"] = verdict
		field_won.emit(stats.duplicate(true))
		return
	ended = true
	stats["verdict"] = verdict
	stats["duration_s"] = snappedf(sim_time, 0.1)
	stats["leader_down"] = hero != null and not hero.alive
	stats["field_held"] = verdict == "VICTORY" and int(stats.get("rom_alive", 0)) == 0
	battle_ended.emit(stats.duplicate(true))

# ─────────────────────────── Helpers & Anti-Blob Geometry ───────────────────────────

## R5C: Line (LINE) two ranks deep, so that most of its men can strike; Compact (WEDGE) a block at most four wide, shoulder to
## shoulder, for gates and streets; Loose (COLUMN) in open, staggered order. A front wider than the way narrows to it.
## Men abreast in a band of `n`: as many as was asked, or as is usual for the formation.
##
## R10-A: that was for bands of ten. A large one is drawn up four ranks deep in Line, in a square when Compact, and as wide as
## the player asks.
func files_of(n: int, form: int, asked := 0) -> int:
	if asked > 0: return mini(asked, n)
	match form:
		Formation2D.FormationType.WEDGE: return mini(clampi(ceili(n / 4.0), 2, maxi(4, ceili(sqrt(n)))), n)
		Formation2D.FormationType.COLUMN: return mini(clampi(ceili(n / 3.0), 2, maxi(6, ceili(n / 4.0))), n)
	return mini(clampi(ceili(n / 2.0), 4, maxi(10, ceili(n / 4.0))), n)

## Between ranks, and between files. In Line it depends on how the kind of man fights (data/doctrine.json).
## Foot soldiers of a small band stand as close as they always did.
func gap_of(form: int, kind := "", n := 99) -> Vector2:
	if form == Formation2D.FormationType.WEDGE: return Vector2(23.0, 23.0)
	if form == Formation2D.FormationType.COLUMN: return Vector2(36.0, 46.0)
	var g: Array = drill_of("" if n <= SMALL_BAND and not drill_of(kind).has("horse") else kind).gap
	return Vector2(g[0], g[1])

func _compute_spaced_slots(n: int, anchor: Vector2, heading: float, form: int, roman := false, files := 0, kind := "") -> PackedVector2Array:
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var out := PackedVector2Array()
	var gap := gap_of(form, kind, n)
	var cols := files_of(n, form, files)
	if form == Formation2D.FormationType.COLUMN and roman:      # an escort on the road marches in file
		gap = Vector2(32.0, 36.0)
		cols = mini(2, n)
	if cols > 2:
		var room := nav.corridor_width_at(anchor, heading, cols * gap.y * 0.5 + 14.0)
		while cols > 2 and (cols - 1) * gap.y > room: cols -= 1
	for i in n:
		var r := i / cols
		var c := i % cols
		var local := Vector2(-float(r) * gap.x, (float(c) - float(cols - 1) * 0.5) * gap.y)
		if form == Formation2D.FormationType.COLUMN and not roman: local.y += gap.y * (0.25 if r % 2 == 0 else -0.25)
		out.append(local)
	var center := Vector2.ZERO
	for local in out:
		center += local
	if n > 0:
		center /= float(n)
	for i in out.size():
		var local := out[i] - center
		var cand := anchor + fwd * local.x + right * local.y
		out[i] = cand if map.passable(cand) else _free_place(nav.project_passable(cand, anchor), anchor, out, i)
	return out

## The place in the band that suits each man as he stands: the foremost take the front rank, and in every rank they go by who
## is further left. Without it a band that turns about walks through itself.
func _take_places(sq: Squad, heading: float, cols: int) -> void:
	var fwd := Vector2.from_angle(heading)
	var right := Vector2(-fwd.y, fwd.x)
	var up: Array[Fighter] = sq.alive_members()
	var rest: Array[Fighter] = sq.members.filter(func(m: Fighter): return not m.alive or m.extracted)
	up.sort_custom(func(a: Fighter, b: Fighter): return a.pos.dot(fwd) > b.pos.dot(fwd))
	var out: Array[Fighter] = []
	for from in range(0, up.size(), cols):
		var rank := up.slice(from, from + cols)
		rank.sort_custom(func(a: Fighter, b: Fighter): return a.pos.dot(right) < b.pos.dot(right))
		out.append_array(rank)
	out.append_array(rest)
	sq.members = out

## R10-A.5: where a man falls or runs, the one behind him steps up, and his file closes. Places used to be dealt out again in
## order, so for every man who fell the whole band behind him moved one place sideways in the middle of the fight.
func _close_ranks(sq: Squad, cols: int) -> void:
	var files: Array = []
	for c in cols: files.append([])
	var gone: Array[Fighter] = []
	var ran: Array[Fighter] = []
	var place := 0
	for m in sq.members:
		if not m.alive or m.extracted:
			if sq._left.has(m.id):
				gone.append(m)
				continue
			sq._left[m.id] = true
			gone.append(m)
		elif m.panicking: ran.append(m)
		else: files[place % cols].append(m)
		place += 1
	var n := 0
	for f: Array in files: n += f.size()
	# The last rank is filled from the longest files.
	for c in cols:
		while files[c].size() < (n - c + cols - 1) / cols:
			var most := 0
			for k in cols:
				if files[k].size() - (n - k + cols - 1) / cols > files[most].size() - (n - most + cols - 1) / cols: most = k
			files[c].append(files[most].pop_back())
	var out: Array[Fighter] = []
	for i in n: out.append(files[i % cols][i / cols])
	out.append_array(ran)
	out.append_array(gone)
	sq.members = out

## R6A.1: the nearest place to `p` that none of the first `n` of `taken` stands on: a rock in the line never puts two men on one spot.
func _free_place(p: Vector2, anchor: Vector2, taken: PackedVector2Array, n: int) -> Vector2:
	for r: float in [0.0, 16.0, 26.0, 38.0]:
		for k in (1 if r == 0.0 else 12):
			var q := p + Vector2.from_angle(k * TAU / 12.0) * r
			if r > 0.0 and not (map.passable(q) and map.reachable(q) and nav.clear_line(anchor, q)): continue
			var free := true
			for j in n:
				if taken[j].distance_squared_to(q) < 196.0:
					free = false
					break
			if free: return q
	return p

# Small reciprocal right-hand sidestep on actual predicted congested
# approaches. Keep the existing hard separation and grid obstacle checks.
func _avoidance(f: Fighter, my_idx: int, seek: Vector2) -> Vector2:
	var forward := seek.normalized()
	var lateral := forward.orthogonal()
	var pressure := 0.0
	for j in _near[my_idx]:
		var other := fighters[j]
		if not other.alive or other.extracted or other.side != f.side: continue
		var delta := other.pos - f.pos
		var ahead := delta.dot(forward)
		if ahead <= 0.0 or ahead >= 32.0 or absf(delta.dot(lateral)) > 15.0: continue
		var closing := (seek - other.vel).dot(forward)
		if closing <= 3.0: continue
		pressure = maxf(pressure, (1.0 - ahead / 32.0) * 22.0)
	if pressure <= 0.0: return Vector2.ZERO
	if nav.clear_line(f.pos, f.pos + lateral * 11.0 + forward * 5.0):
		return lateral * pressure
	if nav.clear_line(f.pos, f.pos - lateral * 11.0 + forward * 5.0):
		return -lateral * pressure
	return Vector2.ZERO

## Horses lose their advantage on broken slopes and in constricted terrain.
func cavalry_terrain_factor(p: Vector2) -> float:
	var t := map.world_to_tile(p)
	var k := map.tile_kind(t.x, t.y)
	if map.elevation_at(p) >= 2: return 0.52
	if k in [EaglesRoadMap.TileKind.FORD, EaglesRoadMap.TileKind.BRIDGE, EaglesRoadMap.TileKind.STAIRS]: return 0.52
	if k in [EaglesRoadMap.TileKind.FOREST_FLOOR, EaglesRoadMap.TileKind.HIGH_GRASS, EaglesRoadMap.TileKind.GOAT_TRAIL]: return 0.72
	if k == EaglesRoadMap.TileKind.HEATHER: return 0.88
	return 1.0

func cavalry_can_charge(f: Fighter) -> bool:
	return f.mounted and f.charge_cd <= 0.0 and f.charge_run >= CAVALRY_CHARGE_RUN and f.fatigue_tier < 2 and f.horse_wind > HORSE_BLOWN and cavalry_terrain_factor(f.pos) >= 0.85 and stake_speed_factor(f.pos) >= 1.0

func _braced_spear(defender: Fighter, dir: Vector2) -> bool:
	return defender.role == "lanceiro" and defender.group != null and defender.group.order == "defend" and defender.group.formation == Formation2D.FormationType.LINE and not defender.panicking and defender.stagger_t <= 0.0 and defender.stamina >= 10.0 and defender.vel.length_squared() <= 22.0 * 22.0 and _classify_arc(defender, dir) == "front"

func _fighter_speed(f: Fighter) -> float:
	var base := f.horse_speed * (1.0 if f.horse_wind > HORSE_BLOWN else 0.72) if f.mounted else f.pace
	if f.role == "fundeiro": base += 10.0
	if f.group != null and f.group.formation == Formation2D.FormationType.COLUMN:
		base *= 1.12
	if f.panicking: base *= 1.56
	elif f.retreating: base *= 1.48
	elif f.running and not (f.group != null and f.group.stealth): base *= 1.42
	if f.group != null and f.group.stealth and raid != null: base *= float(raid.t.stealth_speed)
	if f.group != null and f.group.raid_escort > 0 and raid != null: base *= float(raid.t.escort_speed)
	if f.blocking and not f.panicking: base *= 0.72
	if f.mounted: return base * f.speed_mult     # the horse's legs, not his
	if f.fatigue_tier == 1: base *= 0.90
	elif f.fatigue_tier == 2: base *= 0.74
	if f.wounded: base *= 0.86
	return base * f.speed_mult

func _projectile_blocked(p: Vector2) -> bool:
	if p.x < 0.0 or p.y < 0.0 or p.x >= map.width_px or p.y >= map.height_px:
		return true
	var t := map.world_to_tile(p)
	var tk := map.tile_kind(t.x, t.y)
	return tk == EaglesRoadMap.TileKind.CLIFF_FACE or tk == EaglesRoadMap.TileKind.CRAG

func _slide_passable(from: Vector2, to: Vector2) -> Vector2:
	if map.passable(to): return to
	if map.passable(Vector2(to.x, from.y)): return Vector2(to.x, from.y)
	if map.passable(Vector2(from.x, to.y)): return Vector2(from.x, to.y)
	return from

func _count_side_near(p: Vector2, r: float, side: String) -> int:
	var n := 0
	var r2 := r * r
	for f: Fighter in _side[side]:
		if f.pos.distance_squared_to(p) <= r2 and f.alive and not f.extracted and not f.panicking:
			n += 1
	return n

func _nearest_visible_lus_fighter(p: Vector2, max_d: float) -> Fighter:
	var best: Fighter = null; var bd2 := max_d * max_d
	for f in fighters:
		if f.side != "lus" or not f.alive or f.extracted: continue
		var d2 := p.distance_squared_to(f.pos)
		if f.concealed and d2 > 58.0 * 58.0: continue
		if raid != null and f.rom_known_t <= 0.0: continue   # Romans act only on raiders they have seen
		if d2 < bd2: bd2 = d2; best = f
	return best
