import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createAdapter } from '../tools/tactical-benchmark/adapter.mjs';
import { strategies, strategyNames, STRATEGY_META } from '../tools/tactical-benchmark/strategies.mjs';
import {
  SCENARIOS,
  SCENARIO_IDS,
  AVAILABLE_SCENARIO_IDS,
  DEFAULT_SCENARIO,
  resolveScenarios,
} from '../tools/tactical-benchmark/scenarios.mjs';
import { runOne, runSuite, compareSuites } from '../tools/tactical-benchmark/runner.mjs';
import { percentile, stats, summarizeRuns } from '../tools/tactical-benchmark/metrics.mjs';
import { buildReport } from '../tools/tactical-benchmark/report.mjs';
import {
  CONVOY_METRICS_VERSION,
  readConvoyMetrics,
  validateConvoyMetrics,
  convoyMetricsFromContract,
} from '../tools/tactical-benchmark/g15b.mjs';
import { ownGroupsOf, visibleEnemiesOf } from '../tools/tactical-benchmark/battle-view.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const STRATEGY_NAMES = [
  'no-attack',
  'full-ambush',
  'concentrated-attack',
  'early-retreat',
  'delayed-retreat',
  'selective-engagement',
  'destroy-cargo',
];

test('adapter loads simulator, scenarios and version metadata', async () => {
  const adapter = await createAdapter(ROOT);
  assert.ok(adapter.sim.createBattle);
  assert.ok(adapter.scenarios.ambush);
  assert.ok(adapter.sim.summary);
  assert.equal(adapter.version.root, ROOT);
  assert.match(adapter.version.simSha256, /^[0-9a-f]{64}$/);
  assert.match(adapter.version.simCommit, /^[0-9a-f]{40}$/);
});

test('scenario registry separates available scenarios from G1.5a O Vau', () => {
  assert.equal(DEFAULT_SCENARIO, 'legacy-patrol');
  assert.ok(SCENARIO_IDS.includes('legacy-patrol'));
  assert.ok(SCENARIO_IDS.includes('prototype-ribeiro'));
  assert.ok(SCENARIO_IDS.includes('prototype-ribeiro-exposed'));
  assert.ok(SCENARIO_IDS.includes('o-vau'));

  const legacy = SCENARIOS['legacy-patrol'];
  assert.equal(legacy.available, true);
  assert.deepEqual(legacy.field, { w: 160, h: 110, roadY: 55 });
  assert.deepEqual(legacy.sides, { lusitanos: 14, romanos: 8 });
  assert.equal(legacy.capabilities.detection, false);

  const proto = SCENARIOS['prototype-ribeiro'];
  assert.equal(proto.available, true);
  assert.deepEqual(proto.sides, { lusitanos: 15, romanos: 13 });
  assert.equal(proto.capabilities.detection, true);

  const oVau = SCENARIOS['o-vau'];
  assert.equal(oVau.available, true);
  assert.deepEqual(oVau.field, { w: 240, h: 180 });
  assert.deepEqual(oVau.sides, { lusitanos: 35, romanos: 66 });

  const convoy = SCENARIOS['convoy-vau'];
  assert.equal(convoy.available, true);
  assert.equal(convoy.capabilities.cargo, true);

  assert.deepEqual(AVAILABLE_SCENARIO_IDS, ['legacy-patrol', 'prototype-ribeiro', 'prototype-ribeiro-exposed', 'o-vau', 'convoy-vau']);
  assert.deepEqual(resolveScenarios('all'), AVAILABLE_SCENARIO_IDS);
  assert.throws(() => resolveScenarios('nope'), /desconhecido/);
});

test('strategies list matches the required set and has audit metadata', () => {
  for (const name of STRATEGY_NAMES) assert.ok(strategyNames.includes(name), name);
  for (const name of STRATEGY_NAMES) {
    assert.equal(typeof strategies[name], 'function', name);
    const meta = STRATEGY_META[name];
    assert.ok(meta, `missing meta for ${name}`);
    assert.equal(typeof meta.intent, 'string');
    assert.equal(typeof meta.commands, 'string');
    assert.ok(Array.isArray(meta.weaknesses) && meta.weaknesses.length > 0, name);
  }
});

test('strategies never read hidden enemy groups or mutate the battle', () => {
  const source = readFileSync(path.join(ROOT, 'tools/tactical-benchmark/strategies.mjs'), 'utf8');
  // Drop comments first: the audit is about executable code, not prose.
  const code = source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
  assert.doesNotMatch(code, /battle\.groups/);
  assert.doesNotMatch(code, /\.hidden/);
  assert.doesNotMatch(code, /signals/);
  assert.doesNotMatch(code, /\bsim\./);
  assert.doesNotMatch(code, /reveal\(|alert\(/);
  assert.doesNotMatch(code, /driver\.battle\.(?!over|t\b)/);
});

test('visibleEnemiesOf hides hidden Romans and ownGroupsOf only returns able Lusitanians', async () => {
  const adapter = await createAdapter(ROOT);
  const battle = adapter.scenarios.ambush(1);
  const romans = battle.groups.filter(group => group.side === 'romanos');
  assert.equal(visibleEnemiesOf(battle).length, romans.length);

  romans[0].hidden = true;
  assert.equal(visibleEnemiesOf(battle).length, romans.length - 1);
  assert.ok(!visibleEnemiesOf(battle).some(group => group.id === romans[0].id));

  const lusitanians = battle.groups.filter(group => group.side === 'lusitanos');
  assert.equal(ownGroupsOf(battle).length, lusitanians.length);
  lusitanians[0].state = 'quebrou';
  assert.equal(ownGroupsOf(battle).length, lusitanians.length - 1);
});

test('runOne is deterministic and reports conserved casualties', async () => {
  const adapter = await createAdapter(ROOT);
  const first = runOne(adapter, 'legacy-patrol', 1, 'full-ambush');
  const second = runOne(adapter, 'legacy-patrol', 1, 'full-ambush');

  assert.equal(first.failed, false);
  assert.equal(first.outcome, second.outcome);
  assert.equal(first.duration, second.duration);
  assert.equal(first.lusitanianDead, second.lusitanianDead);
  assert.equal(first.romanDead, second.romanDead);
  assert.deepEqual(first.accounting, second.accounting);

  assert.equal(first.accountingOk, true);
  for (const side of ['lusitanos', 'romanos']) {
    const accounting = first.accounting[side];
    assert.equal(
      accounting.start,
      accounting.alive + accounting.dead + accounting.fled + accounting.withdrawn + accounting.escaped,
      side,
    );
    assert.equal(accounting.deadSum, accounting.dead, side);
  }
  assert.equal(first.lusitanianStart, 14);
  assert.equal(first.romanStart, 8);
});

test('failed and incomplete runs are excluded from successful outcomes', async () => {
  const adapter = await createAdapter(ROOT);
  const ok = runOne(adapter, 'legacy-patrol', 1, 'no-attack');
  const failed = { ...ok, seed: 2, failed: true, error: 'boom', outcome: null };
  const incomplete = { ...ok, seed: 3, incomplete: true, outcome: null };

  const summary = summarizeRuns([ok, failed, incomplete], SCENARIOS);
  const strategy = summary.scenarios['legacy-patrol'].strategies['no-attack'];
  assert.equal(strategy.runs, 3);
  assert.equal(strategy.successful, 1);
  assert.equal(strategy.failed, 1);
  assert.equal(strategy.incomplete, 1);
  assert.equal(strategy.outcomes.escapou, 1);
  assert.equal(strategy.outcomeRates.escapou, 1);
});

test('unknown strategies produce failed records, never wins', async () => {
  const adapter = await createAdapter(ROOT);
  const unknown = runOne(adapter, 'legacy-patrol', 1, 'does-not-exist');
  assert.equal(unknown.failed, true);
  assert.match(unknown.error, /desconhecida/);
});

test('O Vau and convoy scenarios run successfully', async () => {
  const adapter = await createAdapter(ROOT);
  const oVau = runOne(adapter, 'o-vau', 1, 'no-attack');
  assert.equal(oVau.failed, false);
  assert.equal(oVau.lusitanianStart, 35);
  assert.equal(oVau.romanStart, 66);
  const convoy = runOne(adapter, 'convoy-vau', 1, 'full-ambush');
  assert.equal(convoy.failed, false);
  assert.ok(convoy.convoyResult, 'convoy result present');
});

test('percentile and stats helpers are correct', () => {
  const values = [1, 2, 3, 4];
  assert.equal(percentile(values, 0), 1);
  assert.equal(percentile(values, 0.5), 2.5);
  assert.equal(percentile(values, 1), 4);
  assert.equal(percentile([], 0.5), null);

  const s = stats(values);
  assert.equal(s.n, 4);
  assert.equal(s.min, 1);
  assert.equal(s.max, 4);
  assert.equal(s.mean, 2.5);
  assert.equal(s.median, 2.5);

  assert.equal(stats([]).mean, null);
  assert.equal(stats([1, null, undefined, Number.NaN, 3]).n, 2);
});

test('runSuite is reproducible and same-root comparison has zero differences', async () => {
  const adapter = await createAdapter(ROOT);
  const options = {
    scenarioIds: ['legacy-patrol'],
    seeds: [1, 2],
    strategies: ['no-attack', 'full-ambush'],
  };
  const a = runSuite(adapter, options);
  const b = runSuite(adapter, options);

  assert.equal(a.runs.length, 4);
  assert.equal(a.fingerprint, b.fingerprint);
  assert.ok(a.runsPerSecond > 0);

  const comparison = compareSuites(a.runs, b.runs);
  assert.equal(comparison.compared, 4);
  assert.equal(comparison.identical, true);
  assert.equal(comparison.differenceCount, 0);
  assert.deepEqual(comparison.byField, {});
});

test('G1.5b convoy metrics are declared unavailable but validated when present', () => {
  const current = readConvoyMetrics();
  assert.equal(current.available, false);
  assert.equal(current.version, CONVOY_METRICS_VERSION);
  assert.equal(typeof current.reason, 'string');
  assert.deepEqual(validateConvoyMetrics(current), { ok: true, errors: [] });

  const contract = {
    outcome: 'vitoria',
    ticksElapsed: 1200,
    groups: [
      { id: 'lobos', withdrawn: 0 },
      { id: 'javalis', withdrawn: 4 },
    ],
    cargo: [
      { id: 'grain', initial: 10, disposition: 'captured' },
      { id: 'arms', initial: 4, disposition: 'destroyed' },
      { id: 'salt', initial: 2, disposition: 'escaped' },
    ],
    objectiveEvidence: [{ code: 'intercept-convoy', targetRef: 'convoy-1', achieved: true }],
    source: { contractVersion: 1, encounterId: 'enc-1', rulesetId: 'tactical-v1' },
  };
  const metrics = convoyMetricsFromContract(contract);
  assert.equal(metrics.available, true);
  assert.equal(metrics.cargoExtracted, 10);
  assert.equal(metrics.cargoDestroyed, 4);
  assert.equal(metrics.cargoDelivered, 2);
  assert.equal(metrics.cargoUnclaimed, 0);
  assert.equal(metrics.convoyDelaySeconds, 120);
  assert.deepEqual(metrics.orderlyWithdrawals, { groups: 1, men: 4 });
  assert.equal(metrics.objective.code, 'intercept-convoy');
  assert.equal(metrics.validation.ok, true);

  const broken = { ...metrics, cargoExtracted: 999 };
  const validation = validateConvoyMetrics(broken);
  assert.equal(validation.ok, false);
  assert.ok(validation.errors.some(error => error.startsWith('cargo:')));

  assert.equal(convoyMetricsFromContract({ outcome: 'vitoria' }).available, false);
});

test('report generation includes the required sections and scenario facts', async () => {
  const adapter = await createAdapter(ROOT);
  const suite = runSuite(adapter, {
    scenarioIds: ['legacy-patrol'],
    seeds: [1],
    strategies: ['full-ambush'],
  });
  const result = {
    meta: {
      generatedAt: '2026-01-01T00:00:00.000Z',
      command: 'node tools/tactical-benchmark/index.mjs --seeds 1',
      seedCount: 1,
      seeds: { from: 1, to: 1 },
      scenarios: ['legacy-patrol'],
      strategies: ['full-ambush'],
      runs: suite.runs.length,
      elapsedMs: suite.elapsedMs,
      runsPerSecond: suite.runsPerSecond,
      memory: suite.memory,
      fingerprint: suite.fingerprint,
      repeat: null,
      stress: null,
      comparison: null,
    },
    adapters: { baseline: { version: adapter.version }, compare: null },
    scenarios: SCENARIOS,
    summary: summarizeRuns(suite.runs, SCENARIOS),
    runs: suite.runs,
    convoy: { current: readConvoyMetrics() },
    strategyMeta: STRATEGY_META,
  };
  const report = buildReport(result);
  assert.match(report, /# Tactical benchmark — baseline report/);
  assert.match(report, /## 1\. Baseline verification/);
  assert.match(report, /## 9\. Reproducibility and validation/);
  assert.match(report, /G1\.5a O Vau/);
  assert.match(report, /14 Lusitanians vs 8 Romans/);
  assert.match(report, /G1\.5b/);
  assert.match(report, /available: false/);
  assert.match(report, new RegExp(suite.fingerprint));
});

test('CLI writes JSON and CSV evidence for a small run', () => {
  const outDir = mkdtempSync(path.join(tmpdir(), 'tactical-bench-'));
  try {
    execFileSync(process.execPath, [
      path.join(ROOT, 'tools/tactical-benchmark/index.mjs'),
      '--seeds', '1',
      '--strategy', 'no-attack',
      '--scenario', 'legacy-patrol',
      '--out', outDir,
      '--json',
      '--csv',
      '--quiet',
    ], { cwd: ROOT, stdio: 'ignore' });

    const json = JSON.parse(readFileSync(path.join(outDir, 'benchmark.json'), 'utf8'));
    assert.equal(json.meta.seedCount, 1);
    assert.equal(json.runs.length, 1);
    assert.equal(json.runs[0].strategy, 'no-attack');
    assert.equal(json.convoy.current.available, false);

    const csv = readFileSync(path.join(outDir, 'benchmark.csv'), 'utf8').trim().split('\n');
    assert.equal(csv.length, 2);
    assert.match(csv[0], /^scenario,seed,strategy,failed,outcome/);
    assert.match(csv[1], /^legacy-patrol,1,no-attack,/);
  } finally {
    rmSync(outDir, { recursive: true, force: true });
  }
});
