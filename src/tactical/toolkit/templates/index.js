// The four experimental layouts. Each is a plain scenario spec: no functions, no engine state.
// Provisional terrain only — the environment art pass will replace the shapes, not the format.
import mountainPassAmbush from './mountain-pass-ambush.js';
import lusitanianSettlementDefence from './lusitanian-settlement-defence.js';
import romanOutpost from './roman-outpost.js';
import abandonedSettlement from './abandoned-settlement.js';

export const SCENARIO_TEMPLATES = Object.freeze([mountainPassAmbush, lusitanianSettlementDefence, romanOutpost, abandonedSettlement]);
export const SCENARIO_TEMPLATE_IDS = Object.freeze(SCENARIO_TEMPLATES.map(t => t.id));
export { mountainPassAmbush, lusitanianSettlementDefence, romanOutpost, abandonedSettlement };

/** One template by id, or throw with the known ids. */
export function templateById(id) {
  const found = SCENARIO_TEMPLATES.find(t => t.id === id);
  if (!found) throw new Error(`Unknown scenario: ${id} (known: ${SCENARIO_TEMPLATE_IDS.join(', ')})`);
  return found;
}
