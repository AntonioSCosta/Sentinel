class_name BridgeClient
extends Node
## Runs the JavaScript simulator (bridge/server.mjs) as a local child process and exchanges newline-delimited JSON over
## its stdin/stdout (protocol: bridge/PROTOCOL.md). Two reader threads (stdout, stderr) feed a queue drained on the main
## thread. Detects: failure to start, missing handshake, protocol errors, silence (no heartbeat) and process exit.
## stop() asks the server to quit, then kills it; freeing the node always stops the process.

signal message(msg: Dictionary)
signal failed(reason: String)

enum State { IDLE, STARTING, READY, FAILED, STOPPED }
const PROTOCOL := 1
const HELLO_TIMEOUT_MS := 10000
const SILENCE_MS := 4000

var state: int = State.IDLE
var pid := -1
var info := {}                      # the server's hello
var stderr_tail: PackedStringArray = []
var _io: FileAccess
var _err: FileAccess
var _threads: Array[Thread] = []
var _mutex := Mutex.new()
var _lines: Array = []               # [line, usec when the reader thread received it]
var _eof := false
var _t_start := 0
var _t_last := 0
var _next_id := 1
# traffic and latency, measured on the client (overlay / perf log)
var node_perf := {}                 # the server's own last `perf` report (CPU, tick time, JSON time, RSS)
var _sent_at := {}                  # id -> usec when sent
var _win := {"t0": 0, "bytes": 0, "msgs": 0, "snaps": 0, "parse_us": 0}
var _rates := {}
var rtt_io: Array[float] = []       # send -> reply line read from the pipe (IPC + Node), ms
var rtt_frame: Array[float] = []    # send -> reply handled on the main thread (adds the wait for the next frame), ms
var _ping_t := 0

## Resolves node + server + simulator root: exported build (sim/ next to the executable), then the source tree (dev),
## then command-line overrides node=... server=... sim_root=...
static func resolve_runtime(args: Dictionary) -> Dictionary:
	var exe_dir := OS.get_executable_path().get_base_dir()
	var win := OS.get_name() == "Windows"
	var packaged_node := exe_dir.path_join("sim").path_join("node.exe" if win else "node")
	var rt := {}
	if FileAccess.file_exists(packaged_node):
		rt = {"node": packaged_node, "server": exe_dir.path_join("sim/bridge/server.mjs"), "sim_root": exe_dir.path_join("sim")}
	else:
		var proj := ProjectSettings.globalize_path("res://")
		rt = {"node": "node", "server": proj.path_join("bridge/server.mjs"), "sim_root": proj.path_join("../..").simplify_path()}
	for k in ["node", "server", "sim_root"]:
		if args.has(k): rt[k] = args[k]
	return rt

func start(rt: Dictionary) -> bool:
	stop()
	state = State.STARTING; _eof = false; _lines.clear(); stderr_tail = []
	var r := OS.execute_with_pipe(rt["node"], PackedStringArray([rt["server"], "--sim-root", rt["sim_root"]]))
	if r.is_empty():
		_fail("could not start the simulation process (%s)" % rt["node"]); return false
	_io = r["stdio"]; _err = r["stderr"]; pid = int(r["pid"])
	for f in [_io, _err]:
		var th := Thread.new(); th.start(_reader.bind(f, f == _err)); _threads.append(th)
	_t_start = Time.get_ticks_msec(); _t_last = _t_start
	send({"type": "hello", "client": "godot", "protocol": PROTOCOL})
	return true

func _reader(f: FileAccess, is_err: bool) -> void:
	while true:
		var line := f.get_line()
		if line == "" and (f.eof_reached() or f.get_error() != OK):
			if not is_err:
				_mutex.lock(); _eof = true; _mutex.unlock()
			return
		_mutex.lock()
		if is_err:
			stderr_tail.append(line)
			if stderr_tail.size() > 20: stderr_tail.remove_at(0)
		else:
			_lines.append([line, Time.get_ticks_usec()])
		_mutex.unlock()

## Sends one message; returns its id (acks carry it back).
func send(msg: Dictionary) -> int:
	if _io == null or state in [State.FAILED, State.STOPPED]: return -1
	var id := _next_id; _next_id += 1
	msg["v"] = PROTOCOL; msg["id"] = id
	_io.store_line(JSON.stringify(msg)); _io.flush()
	_sent_at[id] = Time.get_ticks_usec()
	return id

## Client-side traffic and latency over the last second: snapshots/s, bytes/s, parse time, ack/pong round trip.
func stats() -> Dictionary:
	var r := _rates.duplicate(); r["node"] = node_perf
	r["rtt_io"] = _summary(rtt_io); r["rtt_frame"] = _summary(rtt_frame)
	return r

## Starts a new measurement window for the round-trip samples.
func reset_samples() -> void:
	rtt_io.clear(); rtt_frame.clear()

static func _summary(a: Array[float]) -> Dictionary:
	if a.is_empty(): return {"n": 0}
	var b := a.duplicate(); b.sort(); var sum := 0.0
	for x in b: sum += x
	return {"n": b.size(), "mean": snappedf(sum / b.size(), 0.01), "p50": snappedf(b[b.size() / 2], 0.01), "p95": snappedf(b[mini(b.size() - 1, int(b.size() * 0.95))], 0.01), "max": snappedf(b[-1], 0.01)}

func _process(_dt: float) -> void:
	if state not in [State.STARTING, State.READY]: return
	_mutex.lock(); var batch := _lines.duplicate(); _lines.clear(); var eof := _eof; _mutex.unlock()
	var now := Time.get_ticks_msec()
	Perf.begin("bridge")
	if state == State.READY and now - _ping_t > 1000:   # continuous round-trip measurement
		_ping_t = now; send({"type": "ping", "t": now})
	if now - int(_win["t0"]) >= 1000:
		var s := maxf((now - int(_win["t0"])) / 1000.0, 0.001)
		_rates = {"snaps_s": _win["snaps"] / s, "bytes_s": _win["bytes"] / s, "msgs_s": _win["msgs"] / s, "parse_ms_s": _win["parse_us"] / 1000.0 / s, "bytes_per_snap": float(_win["bytes"]) / maxf(1.0, float(_win["msgs"]))}
		_win = {"t0": now, "bytes": 0, "msgs": 0, "snaps": 0, "parse_us": 0}
	for item in batch:
		var line: String = item[0]
		var tp := Time.get_ticks_usec()
		var m = JSON.parse_string(line)
		_win["parse_us"] += Time.get_ticks_usec() - tp; _win["bytes"] += line.length() + 1; _win["msgs"] += 1
		if typeof(m) != TYPE_DICTIONARY:
			_fail("unreadable message from the simulation: %s" % line.left(80)); return
		_t_last = now
		if int(m.get("v", -1)) != PROTOCOL:
			_fail("protocol mismatch (client %d, server %s)" % [PROTOCOL, str(m.get("v"))]); return
		if m["type"] == "snapshot": _win["snaps"] += 1
		elif m["type"] == "perf": node_perf = m; continue
		elif (m["type"] == "ack" or m["type"] == "pong") and _sent_at.has(int(m.get("id", -1))):
			var t_sent := int(_sent_at[int(m["id"])]); _sent_at.erase(int(m["id"]))
			rtt_io.append((int(item[1]) - t_sent) / 1000.0); rtt_frame.append((Time.get_ticks_usec() - t_sent) / 1000.0)
			if rtt_io.size() > 2000: rtt_io.pop_front(); rtt_frame.pop_front()
			if m["type"] == "pong": continue
		if m["type"] == "hello":
			info = m; state = State.READY
		elif m["type"] == "error" and m.get("code") == "protocol":
			_fail("protocol refused: %s" % m.get("message")); return
		message.emit(m)
	Perf.end("bridge")
	if eof or (pid > 0 and not OS.is_process_running(pid)):
		_fail("the simulation process stopped"); return
	if state == State.STARTING and now - _t_start > HELLO_TIMEOUT_MS:
		_fail("the simulation did not answer the handshake within %d s" % (HELLO_TIMEOUT_MS / 1000)); return
	if state == State.READY and now - _t_last > SILENCE_MS:
		_fail("no message from the simulation for %d s" % (SILENCE_MS / 1000)); return

func _fail(reason: String) -> void:
	if state == State.FAILED: return
	state = State.FAILED
	var tail := "\n".join(stderr_tail.slice(maxi(0, stderr_tail.size() - 4)))
	failed.emit(reason + ("\n" + tail if tail != "" else ""))
	_kill()

## Polite stop: quit message, short grace period, then kill. Safe to call repeatedly.
func stop() -> void:
	if pid > 0 and OS.is_process_running(pid):
		if _io != null:
			_io.store_line(JSON.stringify({"v": PROTOCOL, "type": "quit"})); _io.flush()
		var t0 := Time.get_ticks_msec()
		while OS.is_process_running(pid) and Time.get_ticks_msec() - t0 < 400: OS.delay_msec(10)
	_kill()
	if state != State.FAILED: state = State.STOPPED

func _kill() -> void:
	if pid > 0 and OS.is_process_running(pid): OS.kill(pid)
	for th in _threads:   # the pipes close when the process is gone, so the reader threads return
		if th.is_started(): th.wait_to_finish()
	_threads.clear()
	if _io != null: _io.close()
	if _err != null: _err.close()
	_io = null; _err = null
	pid = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST: stop()
