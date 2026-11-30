// Run one battle or a whole suite, and collect the diagnostic record.
import { createHash } from 'node:crypto';
import { SCENARIOS } from './scenarios.mjs';
import { strategies } from './strategies.mjs';
import { convoyMetricsFromContract } from './g15b.mjs';

export const OUTCOMES = ['vitoria', 'derrota', 'retirada', 'escapou', 'tempo'];

const nowMs = () => Number(process.hrtime.bigint()) / 1e6;

export function memorySnapshot() {
  const memory = process.memoryUsage();
  return {
    rss: memory.rss,
    heapUsed: memory.heapUsed,
    external: memory.external,
    arrayBuffers: memory.arrayBuffers,
  };
}

function sideAccounting(side, groups) {
  const conserved = side.start === side.alive + side.dead + side.fled + side.withdrawn + side.escaped;
  const deadSum = groups.reduce((total, group) => total + group.dead, 0);
  return { ...side, conserved, deadSum, deadMatches: deadSum === side.dead };
}

function failedRecord(scenarioId, seed, strategy, error, elapsedMs) {
  return {
    scenario: scenarioId,
    seed,
    strategy,
    failed: true,
    error,
    outcome: null,
    duration: null,
    ticks: null,
    lusitanianStart: null,
    lusitanianDead: null,
    lusitanianFled: null,
    lusitanianWithdrawn: null,
    lusitanianEscaped: null,
    lusitanianAlive: null,
    romanStart: null,
    romanDead: null,
    romanFled: null,
    romanWithdrawn: null,
    romanEscaped: null,
    romanAlive: null,
    lusitanianCasualtyRatio: null,
    romanCasualtyRatio: null,
    firstEngagement: null,
    firstDetection: null,
    detectionAvailable: false,
    detectionCount: null,
    firstBlood: null,
    firstCharge: null,
    firstVolley: null,
    romanReactions: null,
    withdrawnGroups: null,
    withdrawnMen: null,
    fledGroups: null,
    fledMen: null,
    escapedGroups: null,
    escapedMen: null,
    orderlyWithdrawal: null,
    stuckGroups: null,
    stuckDetails: [],
    timeout: null,
    abnormal: true,
    incomplete: false,
    accountingOk: null,
    accounting: null,
    score: null,
    orders: null,
    refused: null,
    refusalRate: null,
    attackOrders: null,
    retreatOrders: null,
    signalAt: null,
    attackTargets: [],
    refusals: [],
    ms: elapsedMs,
  };
}

function collect(adapter, driver, scenario, seed, strategy, elapsedMs) {
  const { battle } = driver;
  const summary = adapter.sim.summary(battle);
  const lusitanianGroups = battle.groups.filter(group => group.side === 'lusitanos');
  const romanGroups = battle.groups.filter(group => group.side === 'romanos');

  const lusitanianAccounting = sideAccounting(summary.lusitanos, lusitanianGroups);
  const romanAccounting = sideAccounting(summary.romanos, romanGroups);

  const withdrawn = lusitanianGroups.filter(group => group.left === 'retirou');
  const fled = lusitanianGroups.filter(group => group.left === 'fugiu');
  const escaped = lusitanianGroups.filter(group => group.left === 'escapou');

  const orders = driver.commands;
  const refused = orders.filter(order => !order.ok);
  const attacks = orders.filter(order => order.ok && order.type === 'atacar');
  const retreats = orders.filter(order => order.ok && order.type === 'retirar');
  const signalOrder = orders.find(order => order.ok && order.type === 'sinal');

  const detectionEvents = driver.events.filter(event => event.type === 'avistado' || event.type === 'descoberto');
  const detectionAvailable = !!scenario.capabilities?.detection;

  const outcome = battle.over;
  const incomplete = !!driver.incomplete || outcome === null;
  const abnormal = !OUTCOMES.includes(outcome);
  const timeout = outcome === 'tempo';
  const stuckDetails = [...driver.stuck.values()];
  const accountingOk = lusitanianAccounting.conserved && romanAccounting.conserved
    && lusitanianAccounting.deadMatches && romanAccounting.deadMatches;

  const lusitanianStart = summary.lusitanos.start;
  const romanStart = summary.romanos.start;

  return {
    scenario: scenario.id,
    seed,
    strategy,
    failed: false,
    error: null,
    outcome,
    duration: battle.t,
    ticks: battle.tick,

    lusitanianStart,
    lusitanianDead: summary.lusitanos.dead,
    lusitanianFled: summary.lusitanos.fled,
    lusitanianWithdrawn: summary.lusitanos.withdrawn,
    lusitanianEscaped: summary.lusitanos.escaped,
    lusitanianAlive: summary.lusitanos.alive,
    romanStart,
    romanDead: summary.romanos.dead,
    romanFled: summary.romanos.fled,
    romanWithdrawn: summary.romanos.withdrawn,
    romanEscaped: summary.romanos.escaped,
    romanAlive: summary.romanos.alive,

    lusitanianCasualtyRatio: lusitanianStart ? summary.lusitanos.dead / lusitanianStart : null,
    romanCasualtyRatio: romanStart ? summary.romanos.dead / romanStart : null,

    firstEngagement: driver.metrics.firstEngagement,
    firstDetection: detectionAvailable ? driver.metrics.firstDetection : null,
    detectionAvailable,
    detectionCount: detectionAvailable ? detectionEvents.length : null,
    detectionReason: detectionAvailable ? null : 'The simulator does not expose Roman detection in this scenario.',
    firstBlood: driver.metrics.firstBlood,
    firstCharge: driver.metrics.firstCharge,
    firstVolley: driver.metrics.firstVolley,
    romanReactions: detectionAvailable ? driver.metrics.reactions : null,

    withdrawnGroups: withdrawn.length,
    withdrawnMen: summary.lusitanos.withdrawn,
    fledGroups: fled.length,
    fledMen: summary.lusitanos.fled,
    escapedGroups: escaped.length,
    escapedMen: summary.lusitanos.escaped,
    orderlyWithdrawal: withdrawn.length > 0,

    stuckGroups: stuckDetails.length,
    stuckDetails,

    timeout,
    abnormal,
    incomplete,
    accountingOk,
    accounting: { lusitanos: lusitanianAccounting, romanos: romanAccounting },
    score: summary.romanos.dead - summary.lusitanos.dead,
    convoyResult: typeof driver.convoyResult === 'function' ? driver.convoyResult() : null,
    convoyMetrics: typeof driver.convoyResult === 'function' ? convoyMetricsFromContract(driver.convoyResult()) : null,

    orders: orders.length,
    refused: refused.length,
    refusalRate: orders.length ? refused.length / orders.length : null,
    attackOrders: attacks.length,
    retreatOrders: retreats.length,
    signalAt: signalOrder ? signalOrder.t : null,
    attackTargets: [...new Set(attacks.map(order => order.target).filter(Boolean))],
    convoyCommands: orders.filter(order => order.type === 'convoy').reduce((acc, order) => {
      const kind = order.kind || 'unknown';
      if (!acc[kind]) acc[kind] = { issued: 0, accepted: 0, refused: 0, reasons: {} };
      acc[kind].issued++;
      if (order.ok) acc[kind].accepted++;
      else { acc[kind].refused++; const why = order.why || 'unknown'; acc[kind].reasons[why] = (acc[kind].reasons[why] || 0) + 1; }
      return acc;
    }, {}),
    refusals: refused.slice(0, 20).map(order => ({ t: order.t, type: order.type, group: order.group ?? null, target: order.target ?? null, why: order.why })),

    ms: elapsedMs,
  };
}

/**
 * Run one seed/strategy/scenario. Errors are captured in the record, never
 * thrown into the suite, so a broken simulation cannot be counted as a win.
 */
export function runOne(adapter, scenarioId, seed, strategyName) {
  const scenario = SCENARIOS[scenarioId];
  if (!scenario) return failedRecord(scenarioId, seed, strategyName, `cenário desconhecido: ${scenarioId}`, 0);
  if (!scenario.available) return failedRecord(scenarioId, seed, strategyName, scenario.reason, 0);

  const strategy = strategies[strategyName];
  if (!strategy) return failedRecord(scenarioId, seed, strategyName, `estratégia desconhecida: ${strategyName}`, 0);

  const start = nowMs();
  try {
    const driver = scenario.create(adapter, seed);
    strategy(driver, scenario);
    driver.finish();
    return collect(adapter, driver, scenario, seed, strategyName, nowMs() - start);
  } catch (error) {
    return failedRecord(scenarioId, seed, strategyName, error?.stack || String(error), nowMs() - start);
  }
}

/** Canonical hash of the fields that must not change between identical runs. */
export function fingerprint(runs) {
  const lines = runs.map(run => [
    run.scenario,
    run.strategy,
    run.seed,
    run.failed ? 'failed' : run.outcome,
    run.duration,
    run.lusitanianDead,
    run.romanDead,
    run.withdrawnMen,
    run.fledMen,
    run.escapedMen,
    run.firstEngagement,
    run.firstDetection,
    run.stuckGroups,
  ].join('|')).sort();
  return createHash('sha256').update(lines.join('\n')).digest('hex');
}

/**
 * Run a suite and measure wall time and memory. Memory is sampled every 100
 * runs; Node's RSS is a coarse signal, not a precise allocation profile.
 */
export function runSuite(adapter, { scenarioIds, seeds, strategies: strategyList, onProgress = null }) {
  const before = memorySnapshot();
  let peakRss = before.rss;
  const started = nowMs();
  const runs = [];
  const total = scenarioIds.length * strategyList.length * seeds.length;

  for (const scenarioId of scenarioIds) {
    for (const strategy of strategyList) {
      for (const seed of seeds) {
        runs.push(runOne(adapter, scenarioId, seed, strategy));
        if (runs.length % 100 === 0 || runs.length === total) {
          const snapshot = memorySnapshot();
          peakRss = Math.max(peakRss, snapshot.rss);
          onProgress?.({ done: runs.length, total, snapshot });
        }
      }
    }
  }

  const elapsedMs = nowMs() - started;
  const after = memorySnapshot();
  return {
    runs,
    elapsedMs,
    runsPerSecond: elapsedMs > 0 ? runs.length / (elapsedMs / 1000) : null,
    memory: { before, after, peakRss: Math.max(peakRss, after.rss) },
    fingerprint: fingerprint(runs),
  };
}

/** Compare two suites run with the same scenarios, seeds and strategies. */
export function compareSuites(aRuns, bRuns) {
  const key = run => `${run.scenario}|${run.strategy}|${run.seed}`;
  const bByKey = new Map(bRuns.map(run => [key(run), run]));
  const differences = [];
  const byField = {};
  const missing = [];
  const fields = [
    'failed', 'outcome', 'duration', 'lusitanianDead', 'romanDead',
    'withdrawnMen', 'fledMen', 'escapedMen', 'firstEngagement', 'firstDetection', 'stuckGroups',
  ];

  for (const a of aRuns) {
    const b = bByKey.get(key(a));
    if (!b) {
      missing.push(key(a));
      continue;
    }
    for (const field of fields) {
      if (a[field] !== b[field]) {
        byField[field] = (byField[field] || 0) + 1;
        differences.push({ key: key(a), field, a: a[field], b: b[field] });
      }
    }
  }

  return {
    compared: aRuns.length,
    identical: differences.length === 0 && missing.length === 0,
    differenceCount: differences.length,
    differences: differences.slice(0, 200),
    byField,
    missing,
  };
}
