#!/usr/bin/env node
// Tactical benchmark laboratory. Headless, deterministic.
// Usage: node tools/tactical-benchmark/index.mjs [--seeds 20|100|500|1000] [--strategy name|all] [--compare root2] [--out dir] [--json] [--csv]
import { parseArgs } from 'node:util';
import { mkdirSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import path from 'node:path';
import { createAdapter } from './adapter.mjs';
import { strategies, strategyNames } from './strategies.mjs';

const { values } = parseArgs({
  options: {
    seeds: { type: 'string', default: '20' },
    strategy: { type: 'string', default: 'all' },
    compare: { type: 'string' },
    out: { type: 'string', default: 'production/qa/evidence/tactical-benchmark' },
    json: { type: 'boolean', default: false },
    csv: { type: 'boolean', default: false },
  },
});

const seedCount = Number(values.seeds);
const seeds = Array.from({ length: seedCount }, (_, i) => i + 1);
const selected = values.strategy === 'all' ? strategyNames : [values.strategy];

async function runOne(adapter, seed, strategyName) {
  const battle = adapter.scenarios.ambush(seed);
  const ctx = { step: adapter.step, command: adapter.command, groupOf: adapter.groupOf, run: adapter.run };
  const start = Date.now();
  strategies[strategyName](battle, ctx);
  const ms = Date.now() - start;
  const s = adapter.summary(battle);
  // detection/reaction: count events
  const events = battle.log || [];
  const detected = events.filter(e => e.type === 'revelado').length;
  const stuck = 0; // placeholder: implement per-strategy tracking if needed
  // abnormal: outcome not in list
  const abnormal = !['vitoria','derrota','retirada','escapou','tempo'].includes(battle.over);
  const retreats = battle.groups.reduce((n, g) => n + (g.left === 'retirou' || g.left === 'fugiu' || g.left === 'escapou' ? 1 : 0), 0);
  return {
    seed,
    strategy: strategyName,
    outcome: battle.over,
    t: battle.t,
    ticks: battle.tick,
    lusitanianDead: s.lusitanos.dead,
    romanDead: s.romanos.dead,
    retreats,
    detected,
    stuckGroups: stuck,
    abnormal,
    ms,
  };
}

async function runAdapter(adapter, label) {
  const results = [];
  for (const strategy of selected) {
    for (const seed of seeds) {
      results.push(await runOne(adapter, seed, strategy));
    }
  }
  return { label, results };
}

const adapterA = await createAdapter(process.cwd());
const runA = await runAdapter(adapterA, 'baseline');

let runB = null;
if (values.compare) {
  const adapterB = await createAdapter(values.compare);
  runB = await runAdapter(adapterB, 'compare');
}

// Summary
function summarize(results) {
  const byStrategy = {};
  for (const r of results) {
    if (!byStrategy[r.strategy]) byStrategy[r.strategy] = [];
    byStrategy[r.strategy].push(r);
  }
  const out = {};
  for (const [strat, rs] of Object.entries(byStrategy)) {
    const outcomes = {};
    for (const r of rs) outcomes[r.outcome] = (outcomes[r.outcome] || 0) + 1;
    out[strat] = {
      seeds: rs.length,
      outcomes,
      meanDuration: rs.reduce((a, r) => a + r.t, 0) / rs.length,
      meanLusitanianDead: rs.reduce((a, r) => a + r.lusitanianDead, 0) / rs.length,
      meanRomanDead: rs.reduce((a, r) => a + r.romanDead, 0) / rs.length,
      meanRetreats: rs.reduce((a, r) => a + r.retreats, 0) / rs.length,
      abnormal: rs.filter(r => r.abnormal).length,
      stuck: rs.reduce((a, r) => a + r.stuckGroups, 0),
    };
  }
  return out;
}

const summaryA = summarize(runA.results);
console.log('=== Benchmark summary (baseline) ===');
for (const [strat, s] of Object.entries(summaryA)) {
  console.log(`${strat.padEnd(24)} seeds=${s.seeds} outcomes=${JSON.stringify(s.outcomes)} dur=${s.meanDuration.toFixed(1)} lusDead=${s.meanLusitanianDead.toFixed(1)} romDead=${s.meanRomanDead.toFixed(1)} retreats=${s.meanRetreats.toFixed(2)} abnormal=${s.abnormal} stuck=${s.stuck}`);
}

if (runB) {
  const summaryB = summarize(runB.results);
  console.log('\n=== Compare summary ===');
  for (const strat of selected) {
    const a = summaryA[strat], b = summaryB[strat];
    console.log(`${strat}: A outcomes=${JSON.stringify(a.outcomes)} dur=${a.meanDuration.toFixed(1)} | B outcomes=${JSON.stringify(b.outcomes)} dur=${b.meanDuration.toFixed(1)}`);
  }
}

mkdirSync(values.out, { recursive: true });
const jsonPath = path.join(values.out, 'benchmark.json');
writeFileSync(jsonPath, JSON.stringify({ seeds: seedCount, strategies: selected, baseline: runA, compare: runB, summary: summaryA }, null, 2));
console.log(`\nJSON written: ${jsonPath}`);

if (values.csv) {
  const csvPath = path.join(values.out, 'benchmark.csv');
  const header = 'seed,strategy,outcome,t,ticks,lusitanianDead,romanDead,retreats,detected,stuckGroups,abnormal,ms';
  const rows = runA.results.map(r => `${r.seed},${r.strategy},${r.outcome},${r.t},${r.ticks},${r.lusitanianDead},${r.romanDead},${r.retreats},${r.detected},${r.stuckGroups},${r.abnormal},${r.ms}`);
  writeFileSync(csvPath, [header, ...rows].join('\n') + '\n');
  console.log(`CSV written: ${csvPath}`);
}
