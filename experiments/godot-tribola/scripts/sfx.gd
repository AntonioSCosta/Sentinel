class_name Sfx
extends Node
## Positional one-shot sounds from a pool of AudioStreamPlayer3D, plus looped streams for carts, marching and
## rolling boulders. All sounds are synthesised for the project (tools/gen-sfx.mjs, CC0).

var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0

func _ready() -> void:
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 10.0; p.max_distance = 160.0; p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p); _pool.append(p)

func stream(name_: String) -> AudioStream:
	if not _streams.has(name_): _streams[name_] = load("res://assets/audio/sfx/%s.wav" % name_)
	return _streams[name_]

func looped(name_: String) -> AudioStreamWAV:
	var key := name_ + "#loop"
	if not _streams.has(key):
		var s := (stream(name_) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = int(s.get_length() * s.mix_rate) - 1
		_streams[key] = s
	return _streams[key]

func play(name_: String, at: Vector3, db := 0.0, pitch_jitter := 0.08) -> void:
	var p := _pool[_next]; _next = (_next + 1) % _pool.size()
	p.stream = stream(name_)
	p.global_position = at
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
