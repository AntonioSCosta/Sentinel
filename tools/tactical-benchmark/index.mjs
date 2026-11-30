#!/usr/bin/env node
// Tactical benchmark laboratory — headless, deterministic, diagnostic only.
//
// Usage:
//   node tools/tactical-benchmark/index.mjs [options]
//
// Options:
//   --seeds <n>              seeds 1..n (default 20)
//   --strategy <name|all>    one strategy or a comma-separated list (default all)
//   --scenario <id|all>      one scenario, a comma-separated list, or all (default legacy-patrol)
//   --compare <root>         run the same suite against another checkout and diff it
//   --repeat <n>             repeat the suite n times and compare fingerprints
//   --stress                 run an extra 1000-seed pass on --stress-scenario
//   --stress-seeds <n>       stress seeds (default 1000)
//   --stress-scenario <id>   stress scenario (default legacy-patrol)
//   --out <dir>              evidence directory (default production/qa/evidence/tactical-benchmark)
//   --json                   write benchmark.json
//   --csv                    write benchmark.csv
//   --report <file>          write the Markdown baseline report
//   --quiet                  less console output
import { parseArgs } from 'node:util';
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { createAdapter } from './adapter.mjs';
import { resolveScenarios, SCENARIOS } from './scenarios.mjs';
import { strategyNames, STRATEGY_META } from './strategies.mjs';
import { runSuite, compareSuites } from './runner.mjs';
import { summarizeRuns } from './metrics.mjs';
import { buildReport } from './report.mjs';
import { CONVOY_METRICS_SCHEMA, convoyMetricsFromContract, readConvoyMetrics } from './g15b.mjs';

const { values } = parseArgs({
  options: {
    seeds: { type: 'string', default: '20' },
    strategy: { type: 'string', default: 'all' },
    scenario: { type: 'string', default: 'legacy-patrol' },
    compare: { type: 'string' },
    repeat: { type: 'string', default: '1' },
    stress: { type: 'boolean', default: false },
    'stress-seeds': { type: 'string', default: '1000' },
    'stress-scenario': { type: 'string', default: 'legacy-patrol' },
    out: { type: 'string', default: 'production/qa/evidence/tactical-benchmark' },
    json: { type: 'boolean', default: false },
    csv: { type: 'boolean', default: false },
    report: { type: 'string' },
    quiet: { type: 'boolean', default: false },
  },
});

const log = (...args) => { if (!values.quiet) console.log(...args); };
const progress = message => { if (!values.quiet) process.stderr.write(`${message}\n`); };

const seedCount = Number(values.seeds);
if (!Number.isSafeInteger(seedCount) || seedCount < 1) {
  console.error('--seeds must be a positive integer');
  process.exit(2);
}

const repeatCount = Number(values.repeat);
if (!Number.isSafeInteger(repeatCount) || repeatCount < 1) {
  console.error('--repeat must be a positive integer');
  process.exit(2);
}

const stressSeedCount = Number(values['stress-seeds']);
if (!Number.isSafeInteger(stressSeedCount) || stressSeedCount < 1) {
  console.error('--stress-seeds must be a positive integer');
  process.exit(2);
}

let scenarioIds;
try {
  scenarioIds = resolveScenarios(values.scenario);
} catch (error) {
  console.error(error.message);
  process.exit(2);
}

const strategyList = values.strategy === 'all'
  ? [...strategyNames]
  : values.strategy.split(',').map(name => name.trim()).filter(Boolean);
const unknownStrategies = strategyList.filter(name => !strategyNames.includes(name));
if (unknownStrategies.length) {
  console.error(`unknown strategy: ${unknownStrategies.join(', ')}`);
  process.exit(2);
}

const seeds = Array.from({ length: seedCount }, (_, index) => index + 1);
const startedAt = new Date().toISOString();
const totalRuns = scenarioIds.length * strategyList.length * seedCount;

log('=== Tactical benchmark ===');
log(`seeds 1..${seedCount} | strategies ${strategyList.length} | scenarios ${scenarioIds.join(', ')} | runs ${totalRuns}`);

const adapter = await createAdapter(process.cwd());
log(`baseline ${adapter.version.branch || '—'} @ ${(adapter.version.head || '').slice(0, 12)} | sim ${(adapter.version.simCommit || '').slice(0, 12)}`);

let lastProgress = 0;
const baseline = runSuite(adapter, {
  scenarioIds,
  seeds,
  strategies: strategyList,
  onProgress: ({ done, total }) => {
    const percent = Math.floor((done / total) * 10) * 10;
    if (percent !== lastProgress) {
      lastProgress = percent;
      progress(`  ${percent}% (${done}/${total})`);
    }
  },
});

const summary = summarizeRuns(baseline.runs, SCENARIOS);

let repeat = null;
if (repeatCount > 1) {
  progress(`repeat: ${repeatCount} passes`);
  const fingerprints = [baseline.fingerprint];
  for (let pass = 1; pass < repeatCount; pass++) {
    const again = runSuite(adapter, { scenarioIds, seeds, strategies: strategyList });
    fingerprints.push(again.fingerprint);
  }
  repeat = {
    count: repeatCount,
    identical: fingerprints.every(fingerprint => fingerprint === fingerprints[0]),
    fingerprints,
  };
}

let compareAdapter = null;
let comparison = null;
if (values.compare) {
  progress(`compare: ${values.compare}`);
  compareAdapter = await createAdapter(values.compare);
  const other = runSuite(compareAdapter, { scenarioIds, seeds, strategies: strategyList });
  comparison = {
    ...compareSuites(baseline.runs, other.runs),
    compareVersion: compareAdapter.version,
    otherFingerprint: other.fingerprint,
    otherElapsedMs: other.elapsedMs,
  };
}

let stress = null;
if (values.stress) {
  const stressIds = resolveScenarios(values['stress-scenario']);
  const stressSeeds = Array.from({ length: stressSeedCount }, (_, index) => index + 1);
  progress(`stress: ${stressSeedCount} seeds on ${stressIds.join(', ')}`);
  const stressSuite = runSuite(adapter, {
    scenarioIds: stressIds,
    seeds: stressSeeds,
    strategies: strategyList,
  });
  stress = {
    scenario: values['stress-scenario'],
    seedCount: stressSeedCount,
    strategies: strategyList,
    elapsedMs: stressSuite.elapsedMs,
    runsPerSecond: stressSuite.runsPerSecond,
    memory: stressSuite.memory,
    fingerprint: stressSuite.fingerprint,
    summary: summarizeRuns(stressSuite.runs, SCENARIOS),
  };
}

const sanitizeDescriptor = ({ create, ...rest }) => rest;

const exampleContract = {
  outcome: 'vitoria',
  ticksElapsed: 1200,
  groups: [
    { id: 'lobos', dead: 1, aliveOnField: 3, fled: 0, withdrawn: 0, escaped: 0 },
    { id: 'javalis', dead: 0, aliveOnField: 0, fled: 0, withdrawn: 4, escaped: 0 },
  ],
  cargo: [
    { id: 'grain', initial: 10, disposition: 'captured' },
    { id: 'arms', initial: 4, disposition: 'destroyed' },
    { id: 'salt', initial: 2, disposition: 'escaped' },
  ],
  objectiveEvidence: [{ code: 'intercept-convoy', targetRef: 'convoy-1', achieved: true }],
  source: { contractVersion: 1, encounterId: 'enc-1', rulesetId: 'tactical-v1' },
};

const result = {
  meta: {
    generatedAt: startedAt,
    command: `node tools/tactical-benchmark/index.mjs ${process.argv.slice(2).join(' ')}`.trim(),
    node: process.version,
    platform: process.platform,
    seedCount,
    seeds: { from: seeds[0], to: seeds[seeds.length - 1] },
    scenarios: scenarioIds,
    strategies: strategyList,
    runs: baseline.runs.length,
    elapsedMs: baseline.elapsedMs,
    runsPerSecond: baseline.runsPerSecond,
    memory: baseline.memory,
    fingerprint: baseline.fingerprint,
    repeat,
    stress,
    comparison,
  },
  adapters: {
    baseline: { version: adapter.version },
    compare: compareAdapter ? { version: compareAdapter.version } : null,
  },
  scenarios: Object.fromEntries(Object.entries(SCENARIOS).map(([id, descriptor]) => [id, sanitizeDescriptor(descriptor)])),
  availability: Object.fromEntries(Object.entries(SCENARIOS).map(([id, descriptor]) => [id, {
    available: descriptor.available,
    capabilities: descriptor.capabilities,
    reason: descriptor.reason ?? null,
  }])),
  runs: baseline.runs,
  summary,
  convoy: {
    current: readConvoyMetrics(),
    schema: CONVOY_METRICS_SCHEMA,
    example: convoyMetricsFromContract(exampleContract),
  },
  strategyMeta: STRATEGY_META,
};

const format = (value, digits = 1) => (value === null || value === undefined ? '—' : Number(value).toFixed(digits));

for (const [scenarioId, scenario] of Object.entries(summary.scenarios)) {
  log('');
  log(`[${scenarioId}] ${scenario.label}`);
  for (const [name, strategy] of Object.entries(scenario.strategies)) {
    log(
      `  ${name.padEnd(22)} runs=${String(strategy.runs).padStart(5)} ok=${String(strategy.successful).padStart(5)} ` +
      `outcomes=${JSON.stringify(strategy.outcomes)} ` +
      `friendlyDead=${format(strategy.lusitanianDead.mean)} enemyDead=${format(strategy.romanDead.mean)} ` +
      `duration=${format(strategy.duration.mean)}`,
    );
  }
}

log('');
log(`fingerprint ${baseline.fingerprint}`);
log(`wall ${format(baseline.elapsedMs, 0)} ms (${format(baseline.runsPerSecond, 1)} runs/s), peak RSS ${format(baseline.memory.peakRss / 1048576, 1)} MiB`);
if (repeat) log(`repeat ${repeat.identical ? 'identical' : 'DIFFERENT'} (${repeat.count} passes)`);
if (comparison) log(`comparison ${comparison.identical ? 'zero differences' : `${comparison.differenceCount} differences`} (${comparison.compared} runs)`);
if (stress) log(`stress ${stress.seedCount} seeds, ${format(stress.elapsedMs, 0)} ms (${format(stress.runsPerSecond, 1)} runs/s), peak RSS ${format(stress.memory.peakRss / 1048576, 1)} MiB`);

mkdirSync(values.out, { recursive: true });

if (values.json) {
  const jsonPath = path.join(values.out, 'benchmark.json');
  writeFileSync(jsonPath, `${JSON.stringify(result, null, 2)}\n`);
  log(`JSON written: ${jsonPath}`);
}

if (values.csv) {
  const csvPath = path.join(values.out, 'benchmark.csv');
  const columns = [
    'scenario', 'seed', 'strategy', 'failed', 'outcome', 'duration', 'ticks',
    'lusitanianStart', 'lusitanianDead', 'lusitanianFled', 'lusitanianWithdrawn', 'lusitanianEscaped', 'lusitanianAlive',
    'romanStart', 'romanDead', 'romanFled', 'romanWithdrawn', 'romanEscaped', 'romanAlive',
    'lusitanianCasualtyRatio', 'romanCasualtyRatio',
    'firstEngagement', 'firstDetection', 'detectionAvailable', 'detectionCount', 'firstBlood', 'firstCharge', 'firstVolley', 'romanReactions',
    'withdrawnGroups', 'withdrawnMen', 'fledGroups', 'fledMen', 'escapedGroups', 'escapedMen', 'orderlyWithdrawal',
    'stuckGroups', 'timeout', 'abnormal', 'incomplete', 'accountingOk', 'score',
    'orders', 'refused', 'refusalRate', 'attackOrders', 'retreatOrders', 'signalAt', 'attackTargets', 'ms',
  ];
  const escape = value => {
    if (value === null || value === undefined) return '';
    if (Array.isArray(value)) return escape(value.join(';'));
    const text = String(value);
    return /[",\n\r]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
  };
  const rows = baseline.runs.map(run => columns.map(column => escape(run[column])).join(','));
  writeFileSync(csvPath, `${[columns.join(','), ...rows].join('\n')}\n`);
  log(`CSV written: ${csvPath}`);
}

if (values.report) {
  const reportPath = path.resolve(values.report);
  mkdirSync(path.dirname(reportPath), { recursive: true });
  writeFileSync(reportPath, buildReport(result));
  log(`Report written: ${reportPath}`);
}
