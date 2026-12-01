// Scenario registry.
//
// Two scenarios are accessible in this checkout:
//   * legacy-patrol            — src/tactical/scenarios.js `ambush` (160 × 110 m, 14 vs 8)
//   * prototype-ribeiro        — src/tactical/proto/session.js (160 × 110 m, 15 vs 13)
//
// G1.5a "O Vau" (240 × 180 m, 35 Lusitanians vs 66 Romans) is NOT implemented
// in any accessible checkout. It is declared here only so the benchmark can
// state that clearly and refuse to pretend otherwise.
import { createLegacyDriver, createPrototypeDriver, createVauDriver, createConvoyDriver } from './driver.mjs';

export const SCENARIOS = {
  'legacy-patrol': {
    id: 'legacy-patrol',
    label: 'Legacy patrol — A curva do ribeiro (scenarios.ambush)',
    kind: 'legacy-patrol',
    available: true,
    field: { w: 160, h: 110, roadY: 55 },
    sides: { lusitanos: 14, romanos: 8 },
    groups: { lusitanos: 3, romanos: 2 },
    triggerX: 76,
    capabilities: {
      detection: false,
      romanAI: false,
      terrain: false,
      cover: false,
      lineOfSight: false,
      cargo: false,
    },
    create: (adapter, seed) => createLegacyDriver(adapter, seed),
    notes: [
      'Two groups of 5 warriors and 4 slingers ambush a patrol of 6 legionaries and 2 velites.',
      'The patrol marches east along y = 55 and leaves the field if it is not stopped.',
      'The simulator exposes no Roman detection or reaction in this scenario; those metrics are reported as unavailable, not as zero.',
    ],
  },

  'prototype-ribeiro': {
    id: 'prototype-ribeiro',
    label: 'M1.2 prototype — A curva do ribeiro (hidden pincer)',
    kind: 'prototype',
    available: true,
    field: { w: 160, h: 110 },
    sides: { lusitanos: 15, romanos: 13 },
    groups: { lusitanos: 4, romanos: 3 },
    triggerX: 76,
    placement: 'pincer',
    capabilities: {
      detection: true,
      romanAI: true,
      terrain: true,
      cover: true,
      lineOfSight: false,
      cargo: false,
    },
    create: (adapter, seed) => createPrototypeDriver(adapter, seed, { placement: 'pincer' }),
    notes: [
      'The playable M1.2 scenario: four band groups hidden in woods against a column of 5 + 3 + 5 Romans.',
      'Includes the provisional Roman stub (detection, support, pursuit, hold) from proto/roman-stub.js.',
      'The hidden pincer means the column may never spot the band; a null first-detection time is a legitimate "not detected", not missing data.',
    ],
  },

  'prototype-ribeiro-exposed': {
    id: 'prototype-ribeiro-exposed',
    label: 'M1.2 prototype — exposed band (detection probe)',
    kind: 'prototype',
    available: true,
    field: { w: 160, h: 110 },
    sides: { lusitanos: 15, romanos: 13 },
    groups: { lusitanos: 4, romanos: 3 },
    triggerX: 76,
    placement: 'exposed',
    capabilities: {
      detection: true,
      romanAI: true,
      terrain: true,
      cover: true,
      lineOfSight: false,
      cargo: false,
    },
    create: (adapter, seed) => createPrototypeDriver(adapter, seed, { placement: 'exposed' }),
    notes: [
      'Same battle as prototype-ribeiro but the band starts on an exposed line near the road.',
      'Used only to exercise the Roman detection and reaction metrics that the simulator exposes.',
    ],
  },

  'o-vau': {
    id: 'o-vau',
    label: 'G1.5a O Vau — guerrilla ambush (240 × 180 m)',
    kind: 'g1.5a',
    available: true,
    field: { w: 240, h: 180 },
    sides: { lusitanos: 35, romanos: 66 },
    groups: { lusitanos: 7, romanos: 10 },
    triggerX: 110,
    capabilities: {
      detection: true,
      romanAI: true,
      terrain: true,
      cover: true,
      lineOfSight: true,
      cargo: false,
    },
    create: (adapter, seed) => createVauDriver(adapter, seed),
    notes: [
      'G1.5a O Vau: 7 band groups (35 men) ambush a Roman column of 10 groups (66 men).',
      'Roman scouts and horn alerts are part of the simulation.',
    ],
  },

  'convoy-vau': {
    id: 'convoy-vau',
    label: 'G1.5b O Vau convoy (cargo raid)',
    kind: 'g1.5b',
    available: true,
    field: { w: 240, h: 180 },
    sides: { lusitanos: 35, romanos: 66 },
    groups: { lusitanos: 7, romanos: 10 },
    triggerX: 110,
    capabilities: {
      detection: true,
      romanAI: true,
      terrain: true,
      cover: true,
      lineOfSight: true,
      cargo: true,
    },
    create: (adapter, seed) => createConvoyDriver(adapter, seed),
    notes: [
      'G1.5b O Vau convoy: 3 carts with 6 bundles.',
      'Convoy commands: immobilise, pickup, destroy, drop.',
      'convoyResult() provides the G1.5b metrics contract.',
    ],
  },
};

export const SCENARIO_IDS = Object.keys(SCENARIOS);
export const AVAILABLE_SCENARIO_IDS = SCENARIO_IDS.filter(id => SCENARIOS[id].available);
export const DEFAULT_SCENARIO = 'legacy-patrol';

/** Resolve `all` (or a comma-separated list) to known scenario ids. */
export function resolveScenarios(value = DEFAULT_SCENARIO) {
  if (!value || value === 'all') return [...AVAILABLE_SCENARIO_IDS];
  const ids = value.split(',').map(s => s.trim()).filter(Boolean);
  const unknown = ids.filter(id => !SCENARIOS[id]);
  if (unknown.length) throw new Error(`cenário desconhecido: ${unknown.join(', ')}`);
  return ids;
}
