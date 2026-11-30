// Sentinel tactical bridge: runs the EXISTING JavaScript Vau simulation (authoritative) as a local subprocess and talks
// to a presentation client (Godot) over stdin/stdout with newline-delimited JSON. No network. See bridge/PROTOCOL.md.
//
//   node bridge/server.mjs [--sim-root <checkout>] [--log <file>]
//
// --sim-root selects which checkout's src/ is simulated (default: this repository), so the same bridge runs against
// other branches (e.g. PR #54) without copying simulator code. The simulator is imported read-only and never modified.
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';
import { createHash } from 'node:crypto';
import { pathToFileURL, fileURLToPath } from 'node:url';

export const PROTOCOL = 1;
const args = process.argv.slice(2);
const opt = (name, d) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : d; };
const HERE = path.dirname(fileURLToPath(import.meta.url));
const SIM_ROOT = path.resolve(opt('--sim-root', process.env.SENTINEL_SIM_ROOT || path.join(HERE, '..', '..', '..')));
const LOG = opt('--log', null);

const load = rel => import(pathToFileURL(path.join(SIM_ROOT, rel)).href);
const { createVauSession, VAU_VERSION } = await load('src/tactical/proto/session-vau.js');
const { vauField } = await load('src/tactical/maps/vau-field.js');
const { DT } = await load('src/tactical/data.js');
const EN = (await load('src/i18n/catalogs/en/tactical.js')).default;   // names and outcome texts from the game's own catalogue

/** Self-measurement, reported once per second as a `perf` message (CPU of this process, tick and serialisation cost). */
const perf = { ticks: 0, tickMs: 0, tickMax: 0, jsonMs: 0, bytes: 0, msgs: 0, snapshots: 0, cpu: process.cpuUsage(), t0: performance.now() };
const out = msg => {
  const a = performance.now(), line = JSON.stringify({ v: PROTOCOL, ...msg }) + '\n';
  perf.jsonMs += performance.now() - a; perf.bytes += line.length; perf.msgs++; if (msg.type === 'snapshot') perf.snapshots++;
  process.stdout.write(line);
};
const log = (...a) => { const s = `[bridge] ${a.join(' ')}\n`; process.stderr.write(s); if (LOG) fs.appendFileSync(LOG, s); };

/** The same outfit rule as view-vau.js (outfitOf) and export-vau.mjs, so the client dresses men identically. The tunic
 * index is sent unreduced (i + id length, as troops.make does); the client takes it modulo the variants it has. */
const outfitOf = (g, i) => g.side === 'lusitanos' ? (g.role === 'fundeiro' ? 'fundeiro' : g.id === 'lobos' && i === 0 ? 'chefe' : ['lanceiro', 'espadeiro', 'guerreiro'][(i + g.id.length) % 3])
  : g.role === 'velite' ? 'velite' : g.id === 'vanguarda' && i === 0 ? 'centuriao' : 'legionario';
const rosterOf = g => ({ id: g.id, name: EN[`group.${g.id}`] ?? g.id, side: g.side, role: g.role, men: g.start ?? g.men, men_list: Array.from({ length: g.start ?? g.men }, (_, i) => { const o = outfitOf(g, i); return [o, i + g.id.length]; }) });

/**
 * One battle: the session, the command log (every applied command with the tick it was applied before), the clock and the
 * fog-of-war filter. Pure with respect to time: `advance(n)` steps exactly n fixed ticks.
 */
export function createBattleHost({ seed = 1 } = {}) {
  const field = vauField();
  const session = createVauSession({ seed, placement: field.defaultBand(), field });
  const b = session.battle;
  const commands = [];
  let tick = 0;
  const everSeen = new Set();
  const own = g => g.side === 'lusitanos';
  const shown = vis => g => own(g) || vis.includes(g.id);
  const apply = cmd => {
    let r;
    if (cmd.type === 'sinal') r = session.order({ type: 'sinal' });
    else r = session.order({ group: cmd.group, ...cmd.cmd });
    if (r.ok) commands.push({ tick, cmd });
    return r;
  };
  const filterEvents = (events, vis) => events.filter(e => {
    const g = e.group ? b.groups.find(x => x.id === e.group) : null;
    if (g && !own(g) && !vis.includes(g.id) && !(g.left === 'morto' && everSeen.has(g.id))) return false;   // the rule of main.js onEvents
    return true;
  }).map(e => ({ t: Math.round(b.t * 10) / 10, type: e.type, group: e.group ?? null, target: e.target && (b.groups.find(x => x.id === e.target)?.side === 'lusitanos' || vis.includes(e.target)) ? e.target : null, n: e.n ?? null }));
  return {
    session, battle: b, commands, field, seed,
    get tick() { return tick; },
    /** Advances `n` fixed simulation ticks (DT each) and returns the events the player may know about. */
    advance(n = 1) {
      const evs = [];
      for (let k = 0; k < n && !b.over; k++) {
        const ta = performance.now();
        const e = session.tick(); tick++;
        const dt = performance.now() - ta; perf.ticks++; perf.tickMs += dt; if (dt > perf.tickMax) perf.tickMax = dt;
        const vis = session.visibleIds(); for (const id of vis) everSeen.add(id);
        evs.push(...filterEvents(e, vis));
      }
      return evs;
    },
    apply,
    /** What the player may see: own groups plus enemy groups visible now. Hidden enemies are never sent. */
    snapshot() {
      const vis = session.visibleIds();
      return {
        tick, t: Math.round(b.t * 1000) / 1000, over: !!b.over, signal: b.signals?.includes('lusitanos') ?? false,
        groups: b.groups.filter(shown(vis)).map(g => [g.id, +g.x.toFixed(3), +g.y.toFixed(3), +(g.facing ?? 0).toFixed(4), g.men, g.state,
          (g.hidden ? 1 : 0) | (g.engaged ? 2 : 0) | (g.left !== null ? 4 : 0) | (g.alerted ? 8 : 0) | (g.rough ? 16 : 0),
          g.order?.type === 'mover' ? (g.order.pace === 'furtivo' ? 2 : 1) : g.order?.type === 'atacar' ? 3 : g.order?.type === 'retirar' ? 4 : 0, g.left]),
        visible: vis,
      };
    },
    /** Hash of the FULL authoritative state (hidden groups included) — only the hash leaves the bridge, never the data. */
    stateHash() {
      const s = b.groups.map(g => [g.id, g.x, g.y, g.facing, g.men, g.state, g.left, g.hidden, g.engaged]);
      return createHash('sha256').update(JSON.stringify([tick, b.t, s, b.over ?? null])).digest('hex').slice(0, 16);
    },
    roster: g => rosterOf(g),
  };
}

// ───────────────────────── process loop ─────────────────────────
async function main() {
  let host = null, speed = 1, paused = true, acc = 0, last = performance.now(), sentRoster = new Set(), resultSent = false, quitting = false;
  const sendSnapshot = events => {
    const s = host.snapshot();
    const roster = [];
    for (const [id] of s.groups) if (!sentRoster.has(id)) { sentRoster.add(id); roster.push(host.roster(host.battle.groups.find(g => g.id === id))); }
    out({ type: 'snapshot', ...s, paused, speed, events, roster });
    if (s.over && !resultSent) {
      resultSent = true;
      const rep = host.session.report({ language: 'en' }).data;
      out({ type: 'result', tick: s.tick, outcome: rep.outcome, title: EN[`result.${rep.outcome}`] ?? rep.outcome, text: EN[`result.text.${rep.outcome}`] ?? '', report: rep, hash: host.stateHash(), commands: host.commands.length });
    }
  };
  const reply = (id, ok, reason = null, extra = {}) => out({ type: 'ack', id, ok, reason, ...extra });

  const handle = msg => {
    if (msg.v !== PROTOCOL) { out({ type: 'error', code: 'protocol', message: `protocol ${msg.v} not supported (server speaks ${PROTOCOL})` }); log('protocol mismatch'); process.exit(2); }
    switch (msg.type) {
      case 'hello': return out({ type: 'hello', protocol: PROTOCOL, server: 'sentinel-bridge', sim: { dt: DT, version: VAU_VERSION, root: path.basename(SIM_ROOT) } });
      case 'start': {
        host = createBattleHost({ seed: msg.seed ?? 1 });
        sentRoster = new Set(); resultSent = false; acc = 0; paused = msg.paused ?? true; speed = msg.speed ?? 1;
        const t = host.field;
        out({ type: 'started', seed: host.seed, field: { w: t.FIELD.w, h: t.FIELD.h }, exits: t.EXITS.lusitanos ?? null });
        return sendSnapshot([]);
      }
      case 'order': case 'signal': {
        if (!host) return reply(msg.id, false, 'no-battle');
        const r = host.apply(msg.type === 'signal' ? { type: 'sinal' } : { group: msg.group, cmd: msg.cmd });
        reply(msg.id, r.ok, r.ok ? null : (r.reason ?? r.error ?? 'refused'), { tick: host.tick });
        return sendSnapshot([]);
      }
      case 'pause': paused = true; return sendSnapshot([]);
      case 'resume': paused = false; last = performance.now(); return sendSnapshot([]);
      case 'speed': speed = Math.max(0.25, Math.min(64, Number(msg.value) || 1)); return sendSnapshot([]);
      case 'step': {   // deterministic stepping for tests and frame-locked clients (only while paused)
        if (!host) return reply(msg.id, false, 'no-battle');
        const ev = host.advance(Math.max(1, Math.min(100000, msg.ticks | 0)));
        return sendSnapshot(ev);
      }
      case 'hash': return reply(msg.id, true, null, { hash: host ? host.stateHash() : null, tick: host?.tick ?? 0, commands: host?.commands ?? [] });
      case 'ping': return out({ type: 'pong', id: msg.id ?? null, t: msg.t ?? null });
      case 'quit': quitting = true; out({ type: 'bye' }); return setTimeout(() => process.exit(0), 20);
      default: out({ type: 'error', code: 'unknown-type', message: `unknown message type ${msg.type}` });
    }
  };

  const rl = readline.createInterface({ input: process.stdin });
  rl.on('line', line => {
    if (!line.trim()) return;
    let msg;
    try { msg = JSON.parse(line); } catch { return out({ type: 'error', code: 'parse', message: 'malformed JSON line' }); }
    try { handle(msg); } catch (e) { log('handler error', e.stack); out({ type: 'error', code: 'internal', message: String(e.message || e) }); }
  });
  rl.on('close', () => { if (!quitting) log('stdin closed: client gone, exiting'); process.exit(0); });   // the client died or closed the pipe
  process.stdout.on('error', () => process.exit(0));   // broken pipe

  // the fixed-step clock: real time x speed, in whole DT ticks; a snapshot after every batch, a heartbeat while paused
  let beat = 0;
  setInterval(() => {   // once per second: what this process costs
    const now = performance.now(), secs = (now - perf.t0) / 1000, c = process.cpuUsage(perf.cpu);
    out({ type: 'perf', seconds: +secs.toFixed(3), cpu_pct: +((c.user + c.system) / 1000 / (secs * 1000) * 100).toFixed(1), ticks: perf.ticks, tick_ms_avg: perf.ticks ? +(perf.tickMs / perf.ticks).toFixed(3) : 0,
      tick_ms_max: +perf.tickMax.toFixed(3), json_ms: +perf.jsonMs.toFixed(3), bytes: perf.bytes, msgs: perf.msgs, snapshots: perf.snapshots, rss_mb: +(process.memoryUsage().rss / 1048576).toFixed(1) });
    Object.assign(perf, { ticks: 0, tickMs: 0, tickMax: 0, jsonMs: 0, bytes: 0, msgs: 0, snapshots: 0, cpu: process.cpuUsage(), t0: now });
  }, 1000);
  setInterval(() => {
    const now = performance.now(), real = Math.min(0.25, (now - last) / 1000); last = now;
    if (!host) return;
    if (!paused && !host.battle.over) {
      acc += real * speed;
      const n = Math.floor(acc / DT + 1e-9);
      if (n > 0) { acc -= n * DT; sendSnapshot(host.advance(n)); }
    } else if ((beat += real) >= 0.5) { beat = 0; out({ type: 'heartbeat', tick: host.tick, paused }); }
  }, 16);
  log(`ready: protocol ${PROTOCOL}, sim ${VAU_VERSION} from ${SIM_ROOT}`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) await main();
