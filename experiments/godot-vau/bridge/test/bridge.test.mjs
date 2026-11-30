// Deterministic compatibility tests of the Godot <-> JavaScript bridge. Run: node --test experiments/godot-vau/bridge/test/
// SENTINEL_SIM_ROOT=<checkout> runs the same tests against another branch's simulator (e.g. PR #54).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import { createBattleHost } from '../server.mjs';

const SERVER = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'server.mjs');
const ROOT = process.env.SENTINEL_SIM_ROOT ? ['--sim-root', process.env.SENTINEL_SIM_ROOT] : [];

/** Spawns the bridge and returns { send, next(type), all, proc, closed }. */
function bridge() {
  const proc = spawn(process.execPath, [SERVER, ...ROOT], { stdio: ['pipe', 'pipe', 'pipe'] });
  const queue = [], waiters = [], all = [];
  readline.createInterface({ input: proc.stdout }).on('line', l => {
    const m = JSON.parse(l); all.push(m);
    const w = waiters.findIndex(x => x.pred(m));
    if (w >= 0) waiters.splice(w, 1)[0].res(m); else queue.push(m);
  });
  const closed = new Promise(res => proc.on('exit', (code, sig) => res({ code, sig })));
  return {
    proc, all, closed,
    send: m => proc.stdin.write(JSON.stringify({ v: 1, ...m }) + '\n'),
    next: (pred, ms = 20000) => new Promise((res, rej) => {
      const p = typeof pred === 'string' ? (m => m.type === pred) : pred;
      const i = queue.findIndex(p); if (i >= 0) return res(queue.splice(i, 1)[0]);
      const t = setTimeout(() => rej(new Error('timeout waiting for message')), ms);
      waiters.push({ pred: p, res: m => { clearTimeout(t); res(m); } });
    }),
  };
}

// A fixed plan: [tick, command]. Signal when the scouts are close, then the band attacks and later part of it falls back.
const PLAN = [
  [150, { type: 'order', group: 'ursos', cmd: { type: 'mover', path: [{ x: 70, y: 112 }], pace: 'furtivo' } }],
  [194, { type: 'signal' }],
  [200, { type: 'order', group: 'lobos', cmd: { type: 'atacar', target: 'exploradores' } }],
  [200, { type: 'order', group: 'javalis', cmd: { type: 'atacar', target: 'exploradores' } }],
  [205, { type: 'order', group: 'corvos', cmd: { type: 'atacar', target: 'batedores' } }],
  [400, { type: 'order', group: 'fundeiros', cmd: { type: 'retirar', x: 60, y: 150 } }],
  [600, { type: 'order', group: 'aguias', cmd: { type: 'manter' } }],
];
const toHost = c => (c.type === 'signal' ? { type: 'sinal' } : { group: c.group, cmd: c.cmd });

async function runBridgeStepped() {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1 }); await br.next('started');
  let tick = 0, id = 0;
  for (const [at, cmd] of PLAN) {
    if (at > tick) { br.send({ type: 'step', ticks: at - tick }); await br.next(m => m.type === 'snapshot' && m.tick === at); tick = at; }
    br.send({ ...cmd, id: ++id }); await br.next(m => m.type === 'ack' && m.id === id);
  }
  br.send({ type: 'step', ticks: 6000 }); const res = await br.next('result', 60000);
  br.send({ type: 'hash', id: 999 }); const h = await br.next(m => m.type === 'ack' && m.id === 999);
  br.send({ type: 'quit' }); await br.closed;
  return { res, h, all: br.all };
}

function runInProcess(log) {
  const host = createBattleHost({ seed: 1 });
  for (const { tick, cmd } of log) { host.advance(tick - host.tick); host.apply(cmd); }
  host.advance(6000);
  return host.stateHash();
}

test('the bridge is deterministic: the same plan through the subprocess twice gives the same final state', async () => {
  const a = await runBridgeStepped(), b = await runBridgeStepped();
  assert.equal(a.h.hash, b.h.hash);
  assert.equal(a.res.outcome, b.res.outcome);
});

test('bridge == in-process simulation: replaying the bridge command log without the bridge gives the same hash', async () => {
  const a = await runBridgeStepped();
  assert.ok(a.h.commands.length >= 5, `${a.h.commands.length} commands applied`);
  assert.equal(runInProcess(a.h.commands), a.h.hash);
  assert.equal(a.res.hash, a.h.hash);
});

test('real-time mode: wall-clock jitter does not matter, the tick-stamped command log reproduces the battle', async () => {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1, paused: false, speed: 40 }); await br.next('started');
  await new Promise(r => setTimeout(r, 400));
  br.send({ type: 'signal', id: 1 }); await br.next(m => m.type === 'ack' && m.id === 1);
  await new Promise(r => setTimeout(r, 150));
  br.send({ type: 'order', id: 2, group: 'lobos', cmd: { type: 'atacar', target: 'exploradores' } }); await br.next(m => m.type === 'ack' && m.id === 2);
  const res = await br.next('result', 90000);
  br.send({ type: 'hash', id: 3 }); const h = await br.next(m => m.type === 'ack' && m.id === 3);
  br.send({ type: 'quit' }); await br.closed;
  assert.equal(runInProcess(h.commands), h.hash);
  assert.ok(['vitoria', 'derrota', 'retirada', 'escapou', 'tempo'].includes(res.outcome), res.outcome);
});

test('fog of war: every snapshot carries only own groups and enemies the band sees at that tick (checked against the simulator)', async () => {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1 }); await br.next('started');
  const host = createBattleHost({ seed: 1 });
  let checked = 0, leaks = 0, seenEnemies = 0, id = 0;
  for (let k = 0; k < 80; k++) {
    if (k === 8) { br.send({ type: 'signal', id: ++id }); await br.next(m => m.type === 'ack' && m.id === id); host.apply({ type: 'sinal' }); }
    br.send({ type: 'step', ticks: 25 });
    const snap = await br.next(m => m.type === 'snapshot' && m.tick === (k + 1) * 25 || (m.type === 'snapshot' && m.over));
    host.advance(snap.tick - host.tick);
    const vis = new Set(host.session.visibleIds());
    const enemies = snap.groups.map(g => g[0]).filter(i => host.battle.groups.find(x => x.id === i).side === 'romanos');
    leaks += enemies.filter(i => !vis.has(i)).length; seenEnemies += enemies.length;
    assert.deepEqual(enemies.sort(), host.battle.groups.filter(g => g.side === 'romanos' && vis.has(g.id)).map(g => g.id).sort());
    checked++;
    if (snap.over) break;
  }
  br.send({ type: 'quit' }); await br.closed;
  assert.equal(leaks, 0); assert.ok(checked >= 20 && seenEnemies > 0, `${checked} snapshots, ${seenEnemies} enemy sightings`);
});

test('robustness: malformed JSON and unknown messages are reported, the server keeps running', async () => {
  const br = bridge();
  br.proc.stdin.write('{not json\n'); assert.equal((await br.next('error')).code, 'parse');
  br.send({ type: 'teleport' }); assert.equal((await br.next('error')).code, 'unknown-type');
  br.send({ type: 'order', id: 4, group: 'lobos', cmd: { type: 'mover', path: [{ x: 1, y: 1 }] } }); assert.equal((await br.next('ack')).reason, 'no-battle');
  br.send({ type: 'ping', t: 5 }); assert.equal((await br.next('pong')).t, 5);
  br.send({ type: 'quit' }); assert.equal((await br.closed).code, 0);
});

test('robustness: a protocol mismatch is refused with exit code 2', async () => {
  const br = bridge();
  br.proc.stdin.write(JSON.stringify({ v: 99, type: 'hello' }) + '\n');
  assert.equal((await br.next('error')).code, 'protocol');
  assert.equal((await br.closed).code, 2);
});

test('lifecycle: when the client goes away (stdin closes) the server exits on its own', async () => {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1, paused: false }); await br.next('started');
  const t0 = Date.now(); br.proc.stdin.end();
  const r = await br.closed;
  assert.equal(r.code, 0); assert.ok(Date.now() - t0 < 2000);
});

test('orders are validated by the simulator: attacking an enemy the band cannot see is refused', async () => {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1 }); await br.next('started');
  br.send({ type: 'order', id: 1, group: 'lobos', cmd: { type: 'atacar', target: 'retaguarda' } });
  const a = await br.next(m => m.type === 'ack' && m.id === 1);
  assert.equal(a.ok, false);
  br.send({ type: 'quit' }); await br.closed;
});

test('diagnostics: the server reports its own cost once per second and pong echoes the request id', async () => {
  const br = bridge();
  br.send({ type: 'hello' }); await br.next('hello');
  br.send({ type: 'start', seed: 1, paused: false, speed: 4 }); await br.next('started');
  br.send({ type: 'ping', id: 42, t: 7 }); const pong = await br.next('pong');
  assert.equal(pong.id, 42); assert.equal(pong.t, 7);
  const p = await br.next('perf', 3000);
  for (const k of ['seconds', 'cpu_pct', 'ticks', 'tick_ms_avg', 'tick_ms_max', 'json_ms', 'bytes', 'msgs', 'snapshots', 'rss_mb']) assert.equal(typeof p[k], 'number', k);
  assert.ok(p.ticks > 0 && p.snapshots > 0 && p.bytes > 0);
  br.send({ type: 'quit' }); await br.closed;
});
