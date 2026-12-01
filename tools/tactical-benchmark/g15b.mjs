// Optional G1.5b convoy metrics interface.
//
// The accessible simulator has no cargo model. This module defines the shape a
// future convoy scenario must expose, validates it, and adapts the M3
// battle → campaign contract (`cargo: [{id, disposition}]`, `objectiveEvidence`,
// `groups[].withdrawn`) into the same shape. It deliberately implements no
// convoy mechanics and makes no balance judgement.

export const CONVOY_METRICS_VERSION = 1;

export const CARGO_DISPOSITIONS = ['captured', 'escaped', 'destroyed', 'unclaimed'];

export const SUCCESS_GRADES = ['decisive', 'clear', 'marginal', 'failure', 'unknown'];

export const CONVOY_METRICS_SCHEMA = {
  version: 'integer (1)',
  available: 'boolean',
  cargoExtracted: 'non-negative integer — cargo taken by the band',
  cargoDestroyed: 'non-negative integer — cargo destroyed in the fighting',
  cargoDelivered: 'non-negative integer — cargo that reached the Roman destination',
  cargoUnclaimed: 'non-negative integer — cargo left on the field',
  convoyDelaySeconds: 'non-negative number — delay imposed on the convoy',
  orderlyWithdrawals: '{ groups: non-negative integer, men: non-negative integer }',
  tacticalSuccessGrade: SUCCESS_GRADES.join(' | '),
  cargo: '[{ id: string, initial: non-negative integer, disposition: captured|escaped|destroyed|unclaimed }]',
  objective: '{ code: string, targetRef?: string, achieved: boolean } (optional)',
  source: '{ contractVersion, encounterId, rulesetId } (optional)',
  reason: 'string — required when available is false',
};

const isInt = value => Number.isSafeInteger(value) && value >= 0;
const isNumber = value => typeof value === 'number' && Number.isFinite(value) && value >= 0;

/**
 * The current simulator does not model cargo, so the honest answer is
 * "unavailable", never a row of zeroes.
 */
export function readConvoyMetrics() {
  return {
    available: false,
    version: CONVOY_METRICS_VERSION,
    reason:
      'The accessible tactical simulator has no cargo, convoy or delivery model. ' +
      'G1.5b metrics are defined but cannot be measured until a convoy scenario exists.',
  };
}

/** Validate a convoy metrics object. Returns { ok, errors }. */
export function validateConvoyMetrics(value) {
  const errors = [];
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return { ok: false, errors: ['metrics: expected an object'] };
  }
  if (typeof value.available !== 'boolean') errors.push('available: expected a boolean');
  if (value.available === false) {
    if (typeof value.reason !== 'string' || !value.reason) errors.push('reason: required when available is false');
    return { ok: errors.length === 0, errors };
  }
  if (value.version !== CONVOY_METRICS_VERSION) errors.push(`version: expected ${CONVOY_METRICS_VERSION}`);
  for (const field of ['cargoExtracted', 'cargoDestroyed', 'cargoDelivered', 'cargoUnclaimed']) {
    if (!isInt(value[field])) errors.push(`${field}: expected a non-negative integer`);
  }
  if (!isNumber(value.convoyDelaySeconds)) errors.push('convoyDelaySeconds: expected a non-negative number');
  if (!value.orderlyWithdrawals || !isInt(value.orderlyWithdrawals.groups) || !isInt(value.orderlyWithdrawals.men)) {
    errors.push('orderlyWithdrawals: expected { groups, men } non-negative integers');
  }
  if (!SUCCESS_GRADES.includes(value.tacticalSuccessGrade)) {
    errors.push(`tacticalSuccessGrade: expected one of ${SUCCESS_GRADES.join(', ')}`);
  }
  if (value.cargo !== undefined) {
    if (!Array.isArray(value.cargo)) {
      errors.push('cargo: expected an array');
    } else {
      let initialTotal = 0;
      for (const [index, item] of value.cargo.entries()) {
        if (!item || typeof item.id !== 'string' || !item.id) errors.push(`cargo[${index}].id: expected a non-empty string`);
        if (!isInt(item?.initial)) errors.push(`cargo[${index}].initial: expected a non-negative integer`);
        else initialTotal += item.initial;
        if (!CARGO_DISPOSITIONS.includes(item?.disposition)) {
          errors.push(`cargo[${index}].disposition: expected one of ${CARGO_DISPOSITIONS.join(', ')}`);
        }
      }
      const classified = ['cargoExtracted', 'cargoDestroyed', 'cargoDelivered', 'cargoUnclaimed']
        .reduce((total, field) => total + (isInt(value[field]) ? value[field] : 0), 0);
      if (isInt(value.cargoExtracted) && classified > initialTotal) {
        errors.push(`cargo: classified total ${classified} exceeds initial total ${initialTotal}`);
      }
    }
  }
  if (value.objective !== undefined) {
    if (!value.objective || typeof value.objective.code !== 'string' || typeof value.objective.achieved !== 'boolean') {
      errors.push('objective: expected { code: string, achieved: boolean }');
    }
  }
  return { ok: errors.length === 0, errors };
}

function gradeFor(outcome, extracted, delivered) {
  if (outcome === 'vitoria') return delivered === 0 && extracted > 0 ? 'decisive' : 'clear';
  if (outcome === 'retirada' || outcome === 'tempo') return 'marginal';
  if (outcome === 'derrota' || outcome === 'escapou') return 'failure';
  return 'unknown';
}

/**
 * Adapt a future G1.5b battle → campaign contract result to convoy metrics.
 * This is a pure mapping; it does not run or change any convoy simulation.
 *
 * @param {object} contract result with `outcome`, `ticksElapsed`, `cargo`,
 *   `groups`, and optional `objectiveEvidence`, `convoyDelaySeconds`, `source`
 * @param {{ dt?: number }} [options] `dt` is used only when the contract does
 *   not provide `convoyDelaySeconds`
 */
export function convoyMetricsFromContract(contract, { dt = 0.1 } = {}) {
  if (!contract || !Array.isArray(contract.cargo) || contract.cargo.length === 0) {
    return readConvoyMetrics();
  }

  const stateToDisposition = state => {
    const kind = typeof state === 'string' ? state : state?.kind;
    // Authoritative G1.5b contract: disposition reflects terminal outcome, not transient state.
    if (kind === 'secured') return 'captured';          // band secured the cargo (extracted)
    if (kind === 'destroyed') return 'destroyed';       // destroyed in the fighting
    if (kind === 'delivered') return 'escaped';        // reached the Roman destination
    // carried, romanHeld, romanRecovered, onCart, dropped, unclaimed: not yet terminal
    return 'unclaimed';
  };

  const cargo = contract.cargo.map(item => ({
    id: String(item.id),
    initial: isInt(item.initial) ? item.initial : (isInt(item.quantity) ? item.quantity : 0),
    disposition: CARGO_DISPOSITIONS.includes(item.disposition) ? item.disposition : stateToDisposition(item.state),
  }));

  const sum = disposition => cargo
    .filter(item => item.disposition === disposition)
    .reduce((total, item) => total + item.initial, 0);

  const cargoExtracted = sum('captured');
  const cargoDestroyed = sum('destroyed');
  const cargoDelivered = sum('escaped');
  const cargoUnclaimed = sum('unclaimed');

  const groups = Array.isArray(contract.groups) ? contract.groups : [];
  const withdrawnGroups = groups.filter(group =>
    (isInt(group.withdrawn) && group.withdrawn > 0) || (typeof group.exitId === 'string' && group.exitId && group.side === 'lusitanos'),
  );
  const orderlyWithdrawals = {
    groups: withdrawnGroups.length,
    men: withdrawnGroups.reduce((total, group) =>
      total + (isInt(group.withdrawn) && group.withdrawn > 0 ? group.withdrawn : (isInt(group.survivors) ? group.survivors : 0)), 0),
  };

  const ticks = isNumber(contract.convoyDelaySeconds) ? null
    : isNumber(contract.ticksElapsed) ? contract.ticksElapsed
    : isNumber(contract.finishTick) ? contract.finishTick : null;
  const delay = isNumber(contract.convoyDelaySeconds)
    ? contract.convoyDelaySeconds
    : ticks !== null ? ticks * dt : 0;

  const objectiveEvidence = Array.isArray(contract.objectiveEvidence) ? contract.objectiveEvidence[0] : null;

  const metrics = {
    available: true,
    version: CONVOY_METRICS_VERSION,
    cargoExtracted,
    cargoDestroyed,
    cargoDelivered,
    cargoUnclaimed,
    convoyDelaySeconds: delay,
    orderlyWithdrawals,
    tacticalSuccessGrade: contract.grade ? ({ triunfo: 'decisive', saque: 'clear', negado: 'marginal', fracasso: 'failure', withdrawal: 'marginal' }[contract.grade] || 'unknown') : gradeFor(contract.outcome, cargoExtracted, cargoDelivered),
    cargo,
    ...(objectiveEvidence ? {
      objective: {
        code: String(objectiveEvidence.code),
        ...(objectiveEvidence.targetRef ? { targetRef: String(objectiveEvidence.targetRef) } : {}),
        achieved: !!objectiveEvidence.achieved,
      },
    } : {}),
    ...(contract.source ? { source: contract.source } : {}),
  };

  const validation = validateConvoyMetrics(metrics);
  return { ...metrics, validation };
}
