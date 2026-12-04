class_name LabSim extends Match
## The combat lab's simulation context: the game's own Match (the gorge ambush) reduced to a one-on-one duel, plus
## the combat event log the animation system and the automated checks consume.
##
## The lab does not add a second combat engine. It reuses the ported systems (Agent, PlayerController, AIController,
## Match) and only trims the ambush context down to a duel field, so the player's blow resolution, stamina, blocking,
## recovery, death and the AI all run through the same code the tactical game uses.

signal duelStarted
signal duelEnded(winner: Agent)

var duel_time := 0.0
var events: Array = []      # {type, attacker, defender, damage, result, dir, power, time}

func _init(p_valley: Valley, p_terrain: Terrain, p_nav: NavGrid, p_troops: Troops, p_sfx: Sfx) -> void:
	super(p_valley, p_terrain, p_nav, p_troops, p_sfx)
	phase = "battle"
	time = 0.0
	agents.clear()
	lus.clear()
	rom.clear()
	boulders.clear()
	javelins.clear()
	loose_bundles.clear()
	signal_used = true
	officer_dead = false
	horn_played = false
	duel_time = 0.0
	events = []

## A new duel round on the same field context.
func start_duel() -> void:
	agents.clear()
	lus.clear()
	rom.clear()
	boulders.clear()
	javelins.clear()
	loose_bundles.clear()
	signal_used = true
	officer_dead = false
	horn_played = false
	phase = "battle"
	time = 0.0
	duel_time = 0.0
	events = []
	stats = {"secured": 0, "men_out": 0, "lus_dead": 0, "rom_dead": 0, "rom_escaped": 0, "cart_escaped": false, "lus_total": 0, "rom_total": 0}
	_march = AudioStreamPlayer3D.new()
	_march.stream = sfx.looped("march")
	_march.unit_size = 12.0
	_march.max_distance = 150.0
	_march.volume_db = -3.0
	duelStarted.emit()
