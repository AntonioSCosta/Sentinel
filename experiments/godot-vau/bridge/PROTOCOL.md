# Sentinel tactical bridge — protocol v1

Transport: the client (Godot) starts `node bridge/server.mjs --sim-root <checkout>` as a **local child process** and exchanges
**newline-delimited JSON** over its stdin (client → server) and stdout (server → client). stderr carries human-readable logs only.
No sockets, no network. Every message carries `"v": 1`; a different version is refused (`error`/`protocol`, exit code 2).

Authority: the JavaScript simulator is authoritative for movement, pathing, combat, damage, morale, visibility and the clock.
The client never simulates; it only sends commands and displays snapshots.

## Client → server

| type | fields | effect |
|---|---|---|
| `hello` | `client`, `protocol` | handshake; answered by `hello` |
| `start` | `seed`, `paused` (default true), `speed` (default 1) | new battle (default band placement); answered by `started` + first `snapshot` |
| `order` | `id`, `group`, `cmd` | a player order, validated by the simulator (`session.order`): `{type:'mover', path:[{x,y}], pace:'furtivo'|'marcha'}`, `{type:'atacar', target}`, `{type:'manter'}`, `{type:'retirar'}` (leave the field), `{type:'retirar', x, y}` (fall back to a point). Answered by `ack` |
| `signal` | `id` | the ambush signal; `ack` |
| `pause` / `resume` | | stop / restart the simulation clock |
| `speed` | `value` (0.25–64) | time scale |
| `step` | `ticks` | advance exactly N fixed ticks (tests, frame-locked clients) |
| `hash` | `id` | `ack` with the SHA-256 (16 hex) of the full authoritative state and the command log — never the hidden data itself |
| `ping` | `id`, `t` | `pong` (echoes `id` and `t`; the Godot client pings once per second to measure the round trip) |
| `quit` | | `bye`, then exit 0. Closing stdin has the same effect |

## Server → client

| type | fields |
|---|---|
| `hello` | `protocol`, `server`, `sim: {dt, version, root}` |
| `started` | `seed`, `field: {w, h}`, `exits` |
| `snapshot` | `tick`, `t`, `over`, `signal`, `paused`, `speed`, `visible` (enemy ids the band sees), `groups: [[id, x, y, facing, men, state, flags, order, left], …]` (own groups + visible enemies **only**), `events: [{t, type, group, target, n}]` (filtered like `main.js` `onEvents`), `roster: [{id, name, side, role, men, men_list:[[outfit, tunicIndex]]}]` (a group's static data the first time it is shown) |
| `heartbeat` | `tick`, `paused` (every 0.5 s while paused; the client treats 4 s of silence as a failure) |
| `result` | `tick`, `outcome`, `title`, `text` (from the game's EN catalogue), `report` (`session.report().data`), `hash`, `commands` |
| `ack` | `id`, `ok`, `reason`, `tick` (+ `hash`, `commands` for `hash`) |
| `error` | `code` (`parse`, `unknown-type`, `protocol`, `internal`), `message` |
| `perf` | once per second, the server's own cost over that second: `seconds`, `cpu_pct` (process CPU), `ticks`, `tick_ms_avg`, `tick_ms_max` (simulator step time), `json_ms` (serialisation), `bytes`, `msgs`, `snapshots`, `rss_mb`. Diagnostics only; clients may ignore it |
| `pong` | `id`, `t` |
| `bye` | |

`flags`: 1 hidden, 2 engaged, 4 off the field, 8 alerted, 16 rough ground. `order`: 0 none, 1 march, 2 sneak, 3 attack, 4 retreat.

## Clock and determinism

The server advances whole `DT` ticks (0.1 s, from `src/tactical/data.js`) from real time × speed; commands are applied
between ticks and logged as `{tick, cmd}`. Wall-clock jitter therefore only changes *which tick* a command lands on, and the
log reproduces the battle exactly (tests: `bridge/test/bridge.test.mjs`). The client renders `render_tick`, which advances at
10 × speed ticks per second and is clamped to the last two snapshots, interpolating positions and facings.
