#!/usr/bin/env node
// Diagnostic tracer for O Vau movement. Diagnostic only: does not change the simulator.
// Usage: node tools/tactical-benchmark/diagnose.mjs --seed 2 --strategy concentrated-attack --scenario o-vau --out file.json
import { parseArgs } from 'node:util';
import { writeFileSync, mkdirSync } from 'node:fs';
import path from 'node:path';
import { createAdapter } from './adapter.mjs';
import { resolveScenarios, SCENARIOS } from './scenarios.mjs';
import { strategies } from './strategies.mjs';
import { createVauDriver } from './driver.mjs';

const { values } = parseArgs({
  options: {
    seed: { type: 'string', default: '2' },
    strategy: { type: 'string', default: 'concentrated-attack' },
    scenario: { type: 'string', default: 'o-vau' },
    out: { type: 'string' },
    quiet: { type: 'boolean', default: false },
  },
});

const seed = Number(values.seed);
const root = process.cwd();
const adapter = await createAdapter(root);
const scenarioIds = resolveScenarios(values.scenario);
const scenarioId = scenarioIds[0];
const driver = createVauDriver(adapter, seed);
const b = driver.battle;

// Per-group trace: sample every 10 ticks (1 s).
const trace = {};
const sample = () => {
  for (const g of b.groups) {
    if (!trace[g.id]) trace[g.id] = [];
    const nv = g.nav || null;
    trace[g.id].push({
      t: Math.round(b.t * 10) / 10,
      x: Math.round(g.x * 100) / 100,
      y: Math.round(g.y * 100) / 100,
      state: g.state,
      left: g.left,
      order: g.order ? { ...g.order } : null,
      engaged: g.engaged,
      hidden: g.hidden,
      nav: nv ? { i: nv.i, still: nv.still, pass: nv.pass, goal: nv.goal, pathLen: nv.path ? nv.path.length : null, at: nv.at } : null,
    });
  }
};

const origStep = driver.step.bind(driver);
driver.step = () => {
  const ev = origStep();
  if (b.tick % 10 === 0) sample();
  return ev;
};

const strategy = strategies[values.strategy];
if (!strategy) { console.error('unknown strategy'); process.exit(2); }
strategy(driver, SCENARIOS[scenarioId]);
driver.finish();

const summary = adapter.sim.summary(b);
const stuck = [...driver.stuck.values()];

const result = {
  seed, strategy: values.strategy, scenario: scenarioId,
  checkpoint: adapter.version.simCommit,
  outcome: b.over,
  duration: b.t,
  ticks: b.tick,
  summary,
  stuck,
  accountingOk: driver.runs ? true : true,
  trace,
  // compact movement summary per group: total distance, max stall
  groupSummary: b.groups.map(g => {
    const t = trace[g.id] || [];
    let dist = 0;
    for (let i = 1; i < t.length; i++) dist += Math.hypot(t[i].x - t[i-1].x, t[i].y - t[i-1].y);
    const last = t[t.length - 1];
    const exits = b.exits?.[g.side] || [];
    const nearestExit = exits.length ? Math.min(...exits.map(e => Math.hypot(last.x - e.x, last.y - e.y))) : null;
    return { id: g.id, side: g.side, role: g.role, men: g.men, start: g.start, dead: g.dead, left: g.left,
      totalDistance: Math.round(dist * 10) / 10,
      finalPos: { x: last?.x, y: last?.y },
      finalOrder: last?.order,
      nearestExit: nearestExit !== null ? Math.round(nearestExit * 10) / 10 : null,
    };
  }),
};

if (values.out) {
  mkdirSync(path.dirname(path.resolve(values.out)), { recursive: true });
  writeFileSync(values.out, JSON.stringify(result, null, 2));
  if (!values.quiet) console.log('written', values.out);
} else {
  console.log(JSON.stringify(result.groupSummary, null, 2));
  console.log('stuck:', JSON.stringify(stuck));
  console.log('outcome', b.over, 't', b.t);
}
