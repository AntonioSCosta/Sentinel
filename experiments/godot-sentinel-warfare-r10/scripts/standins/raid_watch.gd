class_name RaidWatch
extends RefCounted
## Stand-in. The lab never raids a camp: this only lets the copied engine keep its references, so that it can still be compared
## line by line with the original. The real rules are in godot-sentinel-2d/scripts/hybrid/raid_watch.gd.
enum Alert { CALM, SUSPICIOUS, INVESTIGATING, ALARM, MOBILISED }
var sim: RefCounted
var t := {"stealth_speed": 1.0, "escort_speed": 1.0}
var alert := Alert.CALM
func _init(_sim: RefCounted, _data: Dictionary) -> void: pass
func tick(_dt: float) -> void: pass
func orders(_sq: RefCounted) -> void: pass
func on_hit(_f: RefCounted, _by: RefCounted) -> void: pass
func on_death(_f: RefCounted) -> void: pass
func on_extract(_f: RefCounted) -> void: pass
func check_end(_lus: int, _rom: int) -> void: pass
func result() -> Dictionary: return {}
func briefing() -> String: return ""
func status_text() -> String: return ""
var night := false
var goals: Array[Dictionary] = []
var priority := ""
var objective_id := ""
var objective_label := ""
var scout_progress := 0.0
var scout_s := 4.0
func objective_done() -> bool: return false
func squad_state(_sq: RefCounted) -> int: return 0
func fulfilled(_id: String) -> bool: return false
func progress_text(_id: String) -> String: return ""
