class_name Perf
extends CanvasLayer
## Frame profiler + optional in-game overlay (F3). Static section timers (Perf.begin/Perf.end) measure the GDScript work of
## each subsystem per frame; the overlay adds engine monitors, render CPU/GPU time (viewport timers), frame-time percentiles
## and spikes, the bridge's traffic/latency and the Node process's own report. `perflog=path.csv` writes one line per second.

static var _open := {}
static var _acc := {}            # section -> usec this frame
static var hist := {}            # section -> Array of last 240 usec values
static var counters := {}        # free-form per-frame counters (men visible, animated, ...)

static func begin(name: String) -> void:
	_open[name] = Time.get_ticks_usec()

static func end(name: String) -> void:
	if _open.has(name): _acc[name] = _acc.get(name, 0) + Time.get_ticks_usec() - int(_open[name])

static func count(name: String, v: int) -> void:
	counters[name] = v

var frames: Array[float] = []     # last 240 frame times (ms)
var gpu_ms: Array[float] = []
var cpu_render_ms: Array[float] = []
var bridge: BridgeClient
var extra: Callable               # () -> Dictionary with client-specific numbers (render delay, ...)
var panel: PanelContainer
var label: Label
var graph: Control
var _t_last := 0
var _log: FileAccess
var _log_t := 0.0
var spikes := 0                  # frames over 33.3 ms since start
var worst := 0.0

func _ready() -> void:
	layer = 50
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	panel = PanelContainer.new(); panel.position = Vector2(12, 60); panel.visible = false
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.05, 0.04, 0.82); sb.set_content_margin_all(8); sb.corner_radius_top_left = 4; sb.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new(); panel.add_child(v)
	label = Label.new(); label.add_theme_font_size_override("font_size", 12); label.add_theme_color_override("font_color", Color("#e6e0cc")); v.add_child(label)
	graph = Control.new(); graph.custom_minimum_size = Vector2(360, 70); graph.draw.connect(_draw_graph); v.add_child(graph)
	add_child(panel)
	_t_last = Time.get_ticks_usec()

func open_log(path: String) -> void:
	_log = FileAccess.open(path, FileAccess.WRITE)
	if _log: _log.store_line("t,fps,frame_ms_p50,frame_ms_p95,frame_ms_max,gpu_ms,cpu_render_ms,process_ms,draw_calls,primitives,men_visible,men_animated,troops_ms,states_ms,ui_ms,bridge_ms,snap_bytes_s,rtt_frame_ms_p50,render_delay_ms,node_cpu_pct,node_tick_ms,node_json_ms")

func toggle() -> void:
	panel.visible = not panel.visible

static func _pct(a: Array, q: float) -> float:
	if a.is_empty(): return 0.0
	var b := a.duplicate(); b.sort()
	return b[clampi(int(round(q * (b.size() - 1))), 0, b.size() - 1)]

static func _mean(a: Array) -> float:
	if a.is_empty(): return 0.0
	var s := 0.0
	for x in a: s += x
	return s / a.size()

func _process(dt: float) -> void:
	var now := Time.get_ticks_usec(); var ms := (now - _t_last) / 1000.0; _t_last = now
	frames.append(ms); if frames.size() > 240: frames.pop_front()
	if ms > 33.4 and Engine.get_process_frames() > 30: spikes += 1
	worst = maxf(worst, ms if Engine.get_process_frames() > 30 else 0.0)
	var rid := get_viewport().get_viewport_rid()
	gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid)); cpu_render_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	if gpu_ms.size() > 240: gpu_ms.pop_front(); cpu_render_ms.pop_front()
	for k in _acc:
		if not hist.has(k): hist[k] = []
		hist[k].append(_acc[k]); if hist[k].size() > 240: hist[k].pop_front()
	_acc.clear()
	_log_t += dt
	if _log != null and _log_t >= 1.0:
		_log_t = 0.0; _log.store_line(_csv()); _log.flush()
	if panel.visible and Engine.get_process_frames() % 10 == 0:
		label.text = _text(); graph.queue_redraw()

func section_ms(name: String) -> float:
	return _mean(hist.get(name, [])) / 1000.0

func snapshot() -> Dictionary:
	var e: Dictionary = extra.call() if extra.is_valid() else {}
	var b := bridge.stats() if bridge != null else {}
	return {"fps": Engine.get_frames_per_second(), "p50": _pct(frames, 0.5), "p95": _pct(frames, 0.95), "max": _pct(frames, 1.0), "gpu": _mean(gpu_ms), "cpu_render": _mean(cpu_render_ms),
		"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, "calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), "objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"bridge": b, "extra": e}

func _text() -> String:
	var s := snapshot(); var b: Dictionary = s["bridge"]; var n: Dictionary = b.get("node", {}); var e: Dictionary = s["extra"]
	var t := "FPS %d   frame p50 %.1f  p95 %.1f  max %.1f ms   spikes>33ms %d (worst %.0f)\n" % [s["fps"], s["p50"], s["p95"], s["max"], spikes, worst]
	t += "render  CPU %.2f ms  GPU %.2f ms   process %.2f ms   calls %d  prims %dk  objects %d\n" % [s["cpu_render"], s["gpu"], s["process"], s["calls"], int(s["prims"]) / 1000, s["objects"]]
	t += "GDScript  troops %.2f  states %.2f  ui %.2f  camera %.2f  marks %.2f  bridge-io %.2f ms\n" % [section_ms("troops"), section_ms("states"), section_ms("ui"), section_ms("camera"), section_ms("marks"), section_ms("bridge")]
	t += "men visible %d  animated %d  troop shadows %d   mem %.0f MB  vram %.0f MB\n" % [counters.get("men_visible", 0), counters.get("men_animated", 0), counters.get("troop_shadows", 0), s["static_mb"], s["vram_mb"]]
	if not b.is_empty():
		t += "bridge  %.1f snap/s  %.1f KB/s  %.0f B/msg  parse %.2f ms/s  RTT pipe %.1f / frame %.1f ms (max %.1f)  render delay %.0f ms\n" % [b.get("snaps_s", 0.0), b.get("bytes_s", 0.0) / 1024.0, b.get("bytes_per_snap", 0.0), b.get("parse_ms_s", 0.0), b["rtt_io"].get("p50", 0.0), b["rtt_frame"].get("p50", 0.0), b["rtt_frame"].get("max", 0.0), e.get("render_delay_ms", 0.0)]
		t += "command -> visible effect %.0f ms (max %.0f)   order marks drawn the same frame\n" % [e.get("cmd_effect_ms", 0.0), e.get("cmd_effect_max_ms", 0.0)]
		t += "node  CPU %.1f %%  tick %.3f ms (max %.2f)  JSON %.2f ms/s  RSS %.0f MB\n" % [n.get("cpu_pct", 0.0), n.get("tick_ms_avg", 0.0), n.get("tick_ms_max", 0.0), n.get("json_ms", 0.0), n.get("rss_mb", 0.0)]
	t += "quality %s   [F2 cycle quality · F3 hide]" % e.get("quality", "?")
	return t

func _csv() -> String:
	var s := snapshot(); var b: Dictionary = s["bridge"]; var n: Dictionary = b.get("node", {}); var e: Dictionary = s["extra"]
	return ",".join([str(Time.get_ticks_msec() / 1000.0), str(s["fps"]), "%.2f" % s["p50"], "%.2f" % s["p95"], "%.2f" % s["max"], "%.3f" % s["gpu"], "%.3f" % s["cpu_render"], "%.3f" % s["process"], str(s["calls"]), str(s["prims"]),
		str(counters.get("men_visible", 0)), str(counters.get("men_animated", 0)), "%.3f" % section_ms("troops"), "%.3f" % section_ms("states"), "%.3f" % section_ms("ui"), "%.3f" % section_ms("bridge"),
		"%.0f" % b.get("bytes_s", 0.0), "%.2f" % float((b.get("rtt_frame", {}) as Dictionary).get("p50", 0.0)), "%.1f" % e.get("render_delay_ms", 0.0), str(n.get("cpu_pct", "")), str(n.get("tick_ms_avg", "")), str(n.get("json_ms", ""))])

func _draw_graph() -> void:
	var w := graph.size.x; var h := graph.size.y
	graph.draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.35))
	for ref in [16.7, 33.3]:
		var y := h - minf(ref / 50.0, 1.0) * h
		graph.draw_line(Vector2(0, y), Vector2(w, y), Color(1, 1, 1, 0.25))
	if frames.size() < 2: return
	var pts := PackedVector2Array()
	for i in frames.size():
		pts.append(Vector2(w * i / 239.0, h - minf(frames[i] / 50.0, 1.0) * h))
	graph.draw_polyline(pts, Color("#f0c060"), 1.5)
