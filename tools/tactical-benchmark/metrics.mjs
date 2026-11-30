// Descriptive statistics and per-strategy summaries.
import { OUTCOMES } from './runner.mjs';

const finite = value => typeof value === 'number' && Number.isFinite(value);

/** Linear-interpolated percentile over an ascending array. `p` is 0..1. */
export function percentile(sorted, p) {
  if (!sorted.length) return null;
  if (sorted.length === 1) return sorted[0];
  const index = (sorted.length - 1) * p;
  const low = Math.floor(index);
  const high = Math.ceil(index);
  if (low === high) return sorted[low];
  return sorted[low] + (sorted[high] - sorted[low]) * (index - low);
}

export function stats(values) {
  const list = values.filter(finite).sort((a, b) => a - b);
  if (!list.length) {
    return {
      n: 0, mean: null, stdev: null, min: null, max: null,
      p10: null, p25: null, median: null, p75: null, p90: null, p95: null, p99: null,
    };
  }
  const mean = list.reduce((total, value) => total + value, 0) / list.length;
  const variance = list.reduce((total, value) => total + (value - mean) ** 2, 0) / list.length;
  return {
    n: list.length,
    mean,
    stdev: Math.sqrt(variance),
    min: list[0],
    max: list[list.length - 1],
    p10: percentile(list, 0.10),
    p25: percentile(list, 0.25),
    median: percentile(list, 0.50),
    p75: percentile(list, 0.75),
    p90: percentile(list, 0.90),
    p95: percentile(list, 0.95),
    p99: percentile(list, 0.99),
  };
}

const pickSeed = run => ({
  seed: run.seed,
  outcome: run.outcome,
  lusitanianDead: run.lusitanianDead,
  romanDead: run.romanDead,
  duration: run.duration,
  score: run.score,
});

function summarizeStrategy(runs, scenario) {
  const successful = runs.filter(run => !run.failed && !run.incomplete);
  const failed = runs.filter(run => run.failed);
  const incomplete = runs.filter(run => !run.failed && run.incomplete);

  const outcomes = Object.fromEntries(OUTCOMES.map(outcome => [outcome, 0]));
  for (const run of successful) {
    if (run.outcome in outcomes) outcomes[run.outcome]++;
    else outcomes.unknown = (outcomes.unknown || 0) + 1;
  }
  const outcomeRates = Object.fromEntries(
    Object.entries(outcomes).map(([outcome, count]) => [outcome, successful.length ? count / successful.length : null]),
  );

  const withdrawnMen = successful.reduce((total, run) => total + (run.withdrawnMen || 0), 0);
  const fledMen = successful.reduce((total, run) => total + (run.fledMen || 0), 0);
  const orders = successful.reduce((total, run) => total + (run.orders || 0), 0);
  const refused = successful.reduce((total, run) => total + (run.refused || 0), 0);

  const detectionAvailable = !!scenario?.capabilities?.detection;
  const detectionTimes = successful.map(run => run.firstDetection).filter(finite);
  const engagementTimes = successful.map(run => run.firstEngagement).filter(finite);

  const sortedByScore = [...successful].sort((a, b) => b.score - a.score || a.seed - b.seed);

  return {
    runs: runs.length,
    successful: successful.length,
    failed: failed.length,
    incomplete: incomplete.length,
    outcomes,
    outcomeRates,
    duration: stats(successful.map(run => run.duration)),
    lusitanianDead: stats(successful.map(run => run.lusitanianDead)),
    romanDead: stats(successful.map(run => run.romanDead)),
    lusitanianCasualtyRatio: stats(successful.map(run => run.lusitanianCasualtyRatio)),
    romanCasualtyRatio: stats(successful.map(run => run.romanCasualtyRatio)),
    withdrawalRate: successful.length
      ? successful.filter(run => run.orderlyWithdrawal).length / successful.length
      : null,
    orderlyWithdrawalShare: withdrawnMen + fledMen > 0 ? withdrawnMen / (withdrawnMen + fledMen) : null,
    withdrawnMen,
    fledMen,
    firstEngagement: stats(engagementTimes),
    firstDetection: stats(detectionTimes),
    detectionAvailable,
    detectionCount: detectionAvailable
      ? successful.reduce((total, run) => total + (run.detectionCount || 0), 0)
      : null,
    battlesWithDetection: detectionAvailable ? detectionTimes.length : null,
    detectionReason: detectionAvailable ? null : 'The simulator does not expose Roman detection in this scenario.',
    firstBlood: stats(successful.map(run => run.firstBlood).filter(finite)),
    firstCharge: stats(successful.map(run => run.firstCharge).filter(finite)),
    firstVolley: stats(successful.map(run => run.firstVolley).filter(finite)),
    romanReactions: detectionAvailable
      ? successful.reduce((total, run) => total + (run.romanReactions || 0), 0)
      : null,
    stuckGroups: successful.reduce((total, run) => total + (run.stuckGroups || 0), 0),
    battlesWithStuck: successful.filter(run => run.stuckGroups > 0).length,
    timeouts: successful.filter(run => run.timeout).length,
    abnormal: successful.filter(run => run.abnormal).length,
    accountingFailures: successful.filter(run => !run.accountingOk).length,
    orders,
    refused,
    refusalRate: orders ? refused / orders : null,
    signalAt: stats(successful.map(run => run.signalAt).filter(finite)),
    attackOrders: successful.reduce((total, run) => total + (run.attackOrders || 0), 0),
    retreatOrders: successful.reduce((total, run) => total + (run.retreatOrders || 0), 0),
    attackTargets: [...new Set(successful.flatMap(run => run.attackTargets || []))].sort(),
    bestSeeds: sortedByScore.slice(0, 5).map(pickSeed),
    worstSeeds: sortedByScore.slice(-5).reverse().map(pickSeed),
  };
}

function totalsFor(runs) {
  const successful = runs.filter(run => !run.failed && !run.incomplete);
  return {
    runs: runs.length,
    successful: successful.length,
    failed: runs.filter(run => run.failed).length,
    incomplete: runs.filter(run => !run.failed && run.incomplete).length,
    timeouts: successful.filter(run => run.timeout).length,
    abnormal: successful.filter(run => run.abnormal).length,
    accountingFailures: successful.filter(run => !run.accountingOk).length,
    stuckGroups: successful.reduce((total, run) => total + (run.stuckGroups || 0), 0),
    lusitanianDead: successful.reduce((total, run) => total + (run.lusitanianDead || 0), 0),
    romanDead: successful.reduce((total, run) => total + (run.romanDead || 0), 0),
  };
}

/**
 * Summarise a flat list of run records.
 * @param {object[]} runs
 * @param {Record<string, object>} scenarioDescriptors
 */
export function summarizeRuns(runs, scenarioDescriptors = {}) {
  const scenarios = {};
  for (const run of runs) {
    const scenarioId = run.scenario;
    if (!scenarios[scenarioId]) {
      const descriptor = scenarioDescriptors[scenarioId] || { id: scenarioId, label: scenarioId, capabilities: null };
      scenarios[scenarioId] = {
        id: scenarioId,
        label: descriptor.label,
        available: descriptor.available ?? null,
        capabilities: descriptor.capabilities ?? null,
        field: descriptor.field ?? null,
        sides: descriptor.sides ?? null,
        strategies: {},
        totals: null,
      };
    }
    if (!scenarios[scenarioId].strategies[run.strategy]) scenarios[scenarioId].strategies[run.strategy] = [];
    scenarios[scenarioId].strategies[run.strategy].push(run);
  }

  for (const scenario of Object.values(scenarios)) {
    for (const [strategy, strategyRuns] of Object.entries(scenario.strategies)) {
      scenario.strategies[strategy] = summarizeStrategy(strategyRuns, scenario);
    }
    scenario.totals = totalsFor(runs.filter(run => run.scenario === scenario.id));
  }

  return { scenarios, totals: totalsFor(runs) };
}
