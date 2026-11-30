// Markdown baseline report. It only formats the JSON produced by the runner;
// it never recomputes or changes simulation results.
import { CONVOY_METRICS_SCHEMA, SUCCESS_GRADES } from './g15b.mjs';

const f = (value, digits = 1) => {
  if (value === null || value === undefined || Number.isNaN(value)) return '—';
  return Number(value).toFixed(digits);
};

const pct = value => (value === null || value === undefined ? '—' : `${(value * 100).toFixed(1)}%`);

const table = (headers, rows) => [
  `| ${headers.join(' | ')} |`,
  `| ${headers.map(() => '---').join(' | ')} |`,
  ...rows.map(row => `| ${row.join(' | ')} |`),
].join('\n');

const outcomeCells = summary => [
  summary.runs,
  summary.outcomes.vitoria,
  summary.outcomes.derrota,
  summary.outcomes.retirada,
  summary.outcomes.escapou,
  summary.outcomes.tempo,
  summary.failed,
  summary.incomplete,
  summary.abnormal,
];

const shortHash = hash => (hash ? hash.slice(0, 12) : '—');

const versionBlock = (label, adapter) => {
  const version = adapter?.version || {};
  return [
    `**${label}**`,
    '',
    `- Checkout: \`${version.root || '—'}\``,
    `- Branch / HEAD: \`${version.branch || '—'}\` / \`${shortHash(version.head)}\``,
    `- Last change to \`src/tactical/sim.js\`: \`${shortHash(version.simCommit)}\` (${version.simCommitDate || '—'})`,
    `- \`sim.js\` SHA-256: \`${version.simSha256 || '—'}\``,
    `- \`data.js\` / \`combat.js\` / \`scenarios.js\`: \`${shortHash(version.dataSha256)}\` / \`${shortHash(version.combatSha256)}\` / \`${shortHash(version.scenariosSha256)}\``,
    `- \`proto/session.js\`: \`${shortHash(version.protoSessionSha256)}\``,
  ].join('\n');
};

function scenarioConfig(result, scenarioId) {
  const descriptor = result.scenarios[scenarioId];
  const lines = [
    `### ${descriptor.label}`,
    '',
    `- Kind: \`${descriptor.kind}\``,
    `- Field: ${descriptor.field ? `${descriptor.field.w} × ${descriptor.field.h} m` : '—'}`,
    `- Sides: ${descriptor.sides ? `${descriptor.sides.lusitanos} Lusitanians / ${descriptor.sides.romanos} Romans` : '—'}`,
    `- Groups: ${descriptor.groups ? `${descriptor.groups.lusitanos} Lusitanian / ${descriptor.groups.romanos} Roman` : '—'}`,
  ];
  const capabilities = descriptor.capabilities || {};
  lines.push(`- Capabilities: detection ${capabilities.detection ? 'yes' : 'no'}, Roman AI ${capabilities.romanAI ? 'yes' : 'no'}, cover ${capabilities.cover ? 'yes' : 'no'}, cargo ${capabilities.cargo ? 'yes' : 'no'}`);
  lines.push('');
  for (const note of descriptor.notes || []) lines.push(`- ${note}`);
  return lines.join('\n');
}

function resultsForScenario(result, scenarioId) {
  const scenario = result.summary.scenarios[scenarioId];
  const strategies = Object.entries(scenario.strategies);

  const outcomes = table(
    ['Strategy', 'Runs', 'Victories', 'Defeats', 'Retreats', 'Escaped', 'Timeout', 'Failed', 'Incomplete', 'Abnormal'],
    strategies.map(([name, summary]) => [name, ...outcomeCells(summary)]),
  );

  const casualties = table(
    ['Strategy', 'Friendly dead mean', 'median', 'p90', 'Enemy dead mean', 'median', 'p90', 'Friendly ratio', 'Enemy ratio', 'Duration mean', 'median'],
    strategies.map(([name, s]) => [
      name,
      f(s.lusitanianDead.mean), f(s.lusitanianDead.median), f(s.lusitanianDead.p90),
      f(s.romanDead.mean), f(s.romanDead.median), f(s.romanDead.p90),
      pct(s.lusitanianCasualtyRatio.mean), pct(s.romanCasualtyRatio.mean),
      f(s.duration.mean), f(s.duration.median),
    ]),
  );

  const percentiles = table(
    ['Strategy', 'Friendly p10 / p50 / p90', 'Enemy p10 / p50 / p90', 'Duration p10 / p50 / p90'],
    strategies.map(([name, s]) => [
      name,
      `${f(s.lusitanianDead.p10)} / ${f(s.lusitanianDead.median)} / ${f(s.lusitanianDead.p90)}`,
      `${f(s.romanDead.p10)} / ${f(s.romanDead.median)} / ${f(s.romanDead.p90)}`,
      `${f(s.duration.p10)} / ${f(s.duration.median)} / ${f(s.duration.p90)}`,
    ]),
  );

  const withdrawal = table(
    ['Strategy', 'Withdrawal rate', 'Orderly share', 'Stuck groups', 'Battles with stuck', 'First engagement (median)', 'First detection (median)', 'Detection available', 'Roman reactions'],
    strategies.map(([name, s]) => [
      name,
      pct(s.withdrawalRate),
      pct(s.orderlyWithdrawalShare),
      s.stuckGroups,
      s.battlesWithStuck,
      f(s.firstEngagement.median),
      s.detectionAvailable ? f(s.firstDetection.median) : 'unavailable',
      s.detectionAvailable ? 'yes' : 'no',
      s.romanReactions === null ? 'unavailable' : s.romanReactions,
    ]),
  );

  const audit = table(
    ['Strategy', 'Orders', 'Refused', 'Refusal rate', 'Signal at (median)', 'Attack orders', 'Attack targets', 'Retreat orders'],
    strategies.map(([name, s]) => [
      name,
      s.orders,
      s.refused,
      pct(s.refusalRate),
      f(s.signalAt.median),
      s.attackOrders,
      s.attackTargets.length ? s.attackTargets.join(', ') : '—',
      s.retreatOrders,
    ]),
  );

  const bestWorst = table(
    ['Strategy', 'Best seeds (seed: enemy dead − friendly dead)', 'Worst seeds'],
    strategies.map(([name, s]) => [
      name,
      s.bestSeeds.map(seed => `${seed.seed}: ${seed.score}`).join(', ') || '—',
      s.worstSeeds.map(seed => `${seed.seed}: ${seed.score}`).join(', ') || '—',
    ]),
  );

  return [
    scenarioConfig(result, scenarioId),
    '',
    '#### Outcome distribution',
    '',
    outcomes,
    '',
    '#### Casualties, ratios and duration',
    '',
    casualties,
    '',
    '#### Distributions (percentiles)',
    '',
    percentiles,
    '',
    '#### Withdrawals, stuck groups and timing',
    '',
    withdrawal,
    '',
    '#### Strategy command audit',
    '',
    audit,
    '',
    '#### Best and worst seeds',
    '',
    bestWorst,
  ].join('\n');
}

function auditDetails(result) {
  const lines = [];
  for (const [name, meta] of Object.entries(result.strategyMeta || {})) {
    lines.push(`### ${name} — ${meta.label}`);
    lines.push('');
    lines.push(`- Intent: ${meta.intent}`);
    lines.push(`- Commands: ${meta.commands}`);
    lines.push('- Weaknesses:');
    for (const weakness of meta.weaknesses) lines.push(`  - ${weakness}`);
    lines.push('');
  }
  return lines.join('\n');
}

function anomalies(result) {
  const failed = result.runs.filter(run => run.failed);
  const incomplete = result.runs.filter(run => !run.failed && run.incomplete);
  const abnormal = result.runs.filter(run => !run.failed && !run.incomplete && run.abnormal);
  const accounting = result.runs.filter(run => !run.failed && !run.incomplete && run.accountingOk === false);
  const stuck = result.runs.filter(run => (run.stuckGroups || 0) > 0);
  const timeouts = result.runs.filter(run => run.timeout);

  const lines = [];
  lines.push(`- Failed runs: ${failed.length}`);
  lines.push(`- Incomplete runs: ${incomplete.length}`);
  lines.push(`- Abnormal outcomes: ${abnormal.length}`);
  lines.push(`- Accounting failures: ${accounting.length}`);
  lines.push(`- Timeouts (\`tempo\`): ${timeouts.length}`);
  lines.push(`- Runs with at least one stuck group: ${stuck.length}`);
  lines.push('');

  const list = (title, runs, detail) => {
    if (!runs.length) return;
    lines.push(`**${title}**`);
    lines.push('');
    for (const run of runs.slice(0, 20)) {
      lines.push(`- \`${run.scenario}\` seed ${run.seed} / ${run.strategy}: ${detail(run)}`);
    }
    if (runs.length > 20) lines.push(`- … and ${runs.length - 20} more`);
    lines.push('');
  };

  list('Failed', failed, run => (run.error || '').split('\n')[0]);
  list('Incomplete', incomplete, run => `ended at t = ${f(run.duration)} without an outcome`);
  list('Abnormal', abnormal, run => `outcome = ${run.outcome}`);
  list('Accounting failures', accounting, run => `lusitanos conserved=${run.accounting?.lusitanos?.conserved}, romanos conserved=${run.accounting?.romanos?.conserved}`);

  if (stuck.length) {
    const aggregate = new Map();
    for (const run of stuck) {
      for (const group of run.stuckDetails) {
        const key = `${group.side}/${group.group} (${group.order})`;
        const entry = aggregate.get(key) || { key, occurrences: 0, maxSeconds: 0 };
        entry.occurrences++;
        entry.maxSeconds = Math.max(entry.maxSeconds, group.seconds);
        aggregate.set(key, entry);
      }
    }
    lines.push(`**Stuck groups** — ${stuck.length} runs, aggregated by group and order`);
    lines.push('');
    for (const entry of [...aggregate.values()].sort((a, b) => b.occurrences - a.occurrences).slice(0, 15)) {
      lines.push(`- \`${entry.key}\`: ${entry.occurrences} occurrences, longest ${f(entry.maxSeconds)} s without progress`);
    }
    lines.push('');
    lines.push('Examples:');
    for (const run of stuck.slice(0, 5)) {
      lines.push(`- \`${run.scenario}\` seed ${run.seed} / ${run.strategy}: ${run.stuckDetails.map(group => `${group.group} (${group.order}, ${f(group.seconds)} s)`).join(', ')}`);
    }
    if (stuck.length > 5) lines.push(`- … and ${stuck.length - 5} more runs`);
    lines.push('');
  }

  if (!failed.length && !incomplete.length && !abnormal.length && !accounting.length && !stuck.length) {
    lines.push('No failed, incomplete, abnormal, accounting or stuck-group runs were found.');
  }
  return lines.join('\n');
}

function balanceObservations(result) {
  const lines = [];
  for (const [scenarioId, scenario] of Object.entries(result.summary.scenarios)) {
    const s = scenario.strategies;
    const noAttack = s['no-attack'];
    const full = s['full-ambush'];
    const concentrated = s['concentrated-attack'];
    const selective = s['selective-engagement'];
    const early = s['early-retreat'];
    if (!noAttack || !full) continue;

    lines.push(`### ${scenario.label}`);
    lines.push('');
    lines.push(`- \`no-attack\`: ${pct(noAttack.outcomeRates.vitoria)} victories, ${f(noAttack.lusitanianDead.mean)} friendly dead on average. This is the cost of doing nothing in this scenario.`);
    lines.push(`- \`full-ambush\`: ${pct(full.outcomeRates.vitoria)} victories, ${f(full.lusitanianDead.mean)} friendly and ${f(full.romanDead.mean)} enemy dead on average.`);
    if (concentrated) lines.push(`- \`concentrated-attack\`: ${pct(concentrated.outcomeRates.vitoria)} victories, ${f(concentrated.lusitanianDead.mean)} friendly and ${f(concentrated.romanDead.mean)} enemy dead on average.`);
    if (selective) lines.push(`- \`selective-engagement\`: ${pct(selective.outcomeRates.vitoria)} victories, ${f(selective.lusitanianDead.mean)} friendly and ${f(selective.romanDead.mean)} enemy dead on average; it is a screen-clearing plan, not a battle-winning one.`);
    if (early) lines.push(`- \`early-retreat\`: ${pct(early.outcomeRates.retirada)} retreats, ${f(early.lusitanianDead.mean)} friendly dead on average.`);
    lines.push('');
    lines.push('These are diagnostic signals from six scripted plans on a fixed seed range. They are not a balance verdict and no combat value was changed.');
    lines.push('');
  }
  return lines.join('\n');
}

function limitations(result) {
  return [
    '### Baseline scope',
    '',
    '- The accessible baseline is the legacy patrol (`src/tactical/scenarios.js`, 160 × 110 m, 14 Lusitanians vs 8 Romans) and the M1.2 prototype (`src/tactical/proto/session.js`, 160 × 110 m, 15 vs 13).',
    '- **G1.5a O Vau (240 × 180 m, 35 Lusitanians vs 66 Romans) is not implemented in any accessible checkout.** No result in this report is a G1.5a result and no compatibility is claimed.',
    '- The legacy patrol has no Roman detection, reaction or AI. Detection and reaction metrics are reported as `unavailable`, never as zero.',
    '- The M1.2 prototype uses the provisional Roman stub (`proto/roman-stub.js`), not the final tactical AI.',
    '',
    '### Benchmark scope',
    '',
    '- The six strategies are scripted, with fixed kill-zone triggers and fixed retreat delays. They are comparable with each other, not with a skilled human player.',
    '- The seed range is a sample; results are deterministic for the listed seeds but not a proof about all seeds.',
    '- Wall time and RSS come from Node.js, not from a browser, GPU or Steam Deck. They are useful for relative comparisons only.',
    '- The legacy scenario has no terrain cover or line-of-sight model; the prototype uses the hand-drawn M1.2 field.',
    '- Cargo, convoy objectives and tactical success grades are defined in the G1.5b interface but cannot be measured yet.',
  ].join('\n');
}

function g15bSection(result) {
  const schemaRows = Object.entries(CONVOY_METRICS_SCHEMA).map(([field, description]) => [`\`${field}\``, description]);
  return [
    '### Interface',
    '',
    table(['Field', 'Meaning'], schemaRows),
    '',
    '### Current availability',
    '',
    `\`readConvoyMetrics()\` returns \`available: false\`: ${result.convoy.current.reason}`,
    '',
    '### Mapping from the M3 battle → campaign contract',
    '',
    '- `cargo[].disposition`: `captured` → `cargoExtracted`; `escaped` → `cargoDelivered`; `destroyed` → `cargoDestroyed`; `unclaimed` → `cargoUnclaimed`.',
    '- `groups[].withdrawn` → `orderlyWithdrawals` (groups with a positive `withdrawn` count; men summed).',
    '- `ticksElapsed × DT` is used as `convoyDelaySeconds` only when the contract does not provide an explicit delay.',
    '- `objectiveEvidence[0]` → `objective` (`code`, optional `targetRef`, `achieved`).',
    `- \`outcome\` → provisional \`tacticalSuccessGrade\` (${SUCCESS_GRADES.map(grade => `\`${grade}\``).join(', ')}). The mapping is documented in \`g15b.mjs\` and is not a balance judgement.`,
    '',
    '### Coordination with the Codex design proposal',
    '',
    '- The field names follow the existing M3 contract (`cargo`, `objectiveEvidence`, `groups[].withdrawn`) rather than inventing a parallel vocabulary.',
    '- The campaign design already treats `assaltos a colunas` as `comboios`; the G1.5b scenario should reuse that encounter type and the M3 cargo manifest.',
    '- No convoy mechanics, cargo spawning, escort AI or delivery rules are implemented here. The interface is ready for the G1.5b implementation to fill.',
  ].join('\n');
}

export function buildReport(result) {
  const baseline = result.adapters.baseline;
  const meta = result.meta;
  const scenarioIds = Object.keys(result.summary.scenarios);

  const lines = [];
  lines.push('# Tactical benchmark — baseline report');
  lines.push('');
  lines.push(`Generated: ${meta.generatedAt}`);
  lines.push('');
  lines.push('## 1. Baseline verification');
  lines.push('');
  lines.push(versionBlock('Baseline adapter', baseline));
  lines.push('');
  if (result.adapters.compare) {
    lines.push(versionBlock('Comparison adapter', result.adapters.compare));
    lines.push('');
  }

  lines.push('### Accessible scenarios');
  lines.push('');
  lines.push(table(
    ['Scenario', 'Available', 'Field', 'Lusitanians', 'Romans', 'Roman AI', 'Detection', 'Cargo'],
    Object.values(result.scenarios).map(scenario => [
      `\`${scenario.id}\``,
      scenario.available ? 'yes' : 'no',
      scenario.field ? `${scenario.field.w} × ${scenario.field.h} m` : '—',
      scenario.sides?.lusitanos ?? '—',
      scenario.sides?.romanos ?? '—',
      scenario.capabilities?.romanAI ? 'yes' : 'no',
      scenario.capabilities?.detection ? 'yes' : 'no',
      scenario.capabilities?.cargo ? 'yes' : 'no',
    ]),
  ));
  lines.push('');
  lines.push('### O Vau (G1.5a)');
  lines.push('');
  const oVau = result.scenarios['o-vau'];
  if (oVau) {
    if (oVau.available) {
      lines.push(`- Available: **yes** (G1.5a.1 checkpoint). Field ${oVau.field.w} × ${oVau.field.h} m, ${oVau.sides.lusitanos} Lusitanians vs ${oVau.sides.romanos} Romans, ${oVau.groups.lusitanos} + ${oVau.groups.romanos} groups.`);
      lines.push('- Capabilities: terrain, cover, line of sight, Roman scouts and horn alerts, tactical withdrawal, detection.');
      lines.push('- This is the real O Vau scenario, separate from the legacy patrol and the M1.2 prototype.');
    } else {
      lines.push(`- Expected: ${oVau.expected?.description ?? 'G1.5a O Vau, 240 × 180 m, 66 Romans and 35 Lusitanians'}.`);
      lines.push(`- Available: **no**. ${oVau.reason}`);
      lines.push('- The legacy patrol is 160 × 110 m with 14 Lusitanians and 8 Romans; it is not O Vau. The M1.2 prototype is also 160 × 110 m and is not O Vau.');
    }
  } else {
    lines.push('- O Vau was not part of this run.');
  }
  lines.push('');

  lines.push('## 2. Methodology');
  lines.push('');
  lines.push(`- Seeds: 1–${meta.seedCount} (${meta.seedCount} per strategy per scenario).`);
  lines.push(`- Strategies: ${meta.strategies.join(', ')}.`);
  lines.push(`- Scenarios: ${meta.scenarios.join(', ')}.`);
  lines.push('- Every strategy acts only through the simulator\'s `command()` path and only inspects `visibleEnemies()`; hidden enemy positions are not available to it.');
  lines.push('- A run that throws or never reaches an outcome is recorded as `failed` or `incomplete` and is excluded from outcome and casualty statistics.');
  lines.push('- Casualty accounting is checked per side: `start = alive + dead + fled + withdrawn + escaped`.');
  lines.push('- A group is "stuck" when it has an active order (`atacar`, `mover`, `retirar`), is not engaged, and makes no progress for 20 s.');
  lines.push('- Repeat, stress and same-version comparison are reported in section 9.');
  lines.push('');
  lines.push('Command used for this report:');
  lines.push('');
  lines.push('```');
  lines.push(meta.command);
  lines.push('```');
  lines.push('');

  lines.push('## 3. Results');
  lines.push('');
  for (const scenarioId of scenarioIds) {
    lines.push(resultsForScenario(result, scenarioId));
    lines.push('');
  }

  lines.push('## 4. Automated strategy audit');
  lines.push('');
  lines.push('All strategies use the same command restrictions as a human player. They never read hidden enemy groups, never push signals directly, and never mutate the battle state. The table above records the orders actually issued and refused.');
  lines.push('');
  lines.push(auditDetails(result));
  lines.push('');

  lines.push('## 5. Anomalies');
  lines.push('');
  lines.push(anomalies(result));
  lines.push('');

  lines.push('## 6. Suspected balance signals (diagnostic only)');
  lines.push('');
  lines.push(balanceObservations(result));
  lines.push('');

  lines.push('## 7. Limitations');
  lines.push('');
  lines.push(limitations(result));
  lines.push('');

  lines.push('## 8. G1.5b compatibility');
  lines.push('');
  lines.push(g15bSection(result));
  lines.push('');

  lines.push('## 9. Reproducibility and validation');
  lines.push('');
  lines.push(`- Result fingerprint (SHA-256): \`${meta.fingerprint}\`.`);
  lines.push(`- Wall time: ${f(meta.elapsedMs, 0)} ms for ${meta.runs} runs (${f(meta.runsPerSecond, 1)} runs/s).`);
  lines.push(`- RSS before / after / peak: ${f(meta.memory.before.rss / 1048576, 1)} / ${f(meta.memory.after.rss / 1048576, 1)} / ${f(meta.memory.peakRss / 1048576, 1)} MiB.`);
  if (meta.repeat) {
    lines.push(`- Repeat: ${meta.repeat.count} identical passes; ${meta.repeat.identical ? 'fingerprints match' : 'fingerprints differ'} (${meta.repeat.fingerprints.map(fp => shortHash(fp)).join(', ')}).`);
  }
  if (meta.stress) {
    lines.push(`- Stress: ${meta.stress.seedCount} seeds × ${meta.stress.strategies.length} strategies on \`${meta.stress.scenario}\`; ${f(meta.stress.elapsedMs, 0)} ms, ${f(meta.stress.runsPerSecond, 1)} runs/s, peak RSS ${f(meta.stress.memory.peakRss / 1048576, 1)} MiB, fingerprint \`${shortHash(meta.stress.fingerprint)}\`.`);
  }
  if (meta.comparison) {
    lines.push(`- Same-version comparison: ${meta.comparison.compared} runs compared; ${meta.comparison.identical ? 'zero differences' : `${meta.comparison.differenceCount} differences`}.`);
    if (!meta.comparison.identical) {
      lines.push(`  - By field: ${Object.entries(meta.comparison.byField).map(([field, count]) => `${field}=${count}`).join(', ')}.`);
      lines.push(`  - Missing keys: ${meta.comparison.missing.length}.`);
    }
  }
  lines.push('- Benchmark tests: `node --test tests/tactical-benchmark.test.mjs`.');
  lines.push('- Full regression: `node --test tests/*.test.mjs` (the `map-assets` test needs the optional `meshoptimizer` package, which is absent in this environment).');
  lines.push('- Smoke: `node tools/smoke.mjs`.');
  lines.push('');

  return `${lines.join('\n')}\n`;
}
