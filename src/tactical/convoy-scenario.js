import { radius } from './combat.js';
import { NAV } from './data.js';
import { vauField } from './maps/vau-field.js';
import { lineDist } from './terrain.js';

export const CONVOY_RULESET = 'g1.5b-vau-convoy-1';
const presentationAssets = Object.freeze({
  commit: 'b44d7dbe391c1a96d33472330f58b9ad27e6dbd1',
  manifestPath: 'assets/roman-logistics/manifest.json',
});
export const CONVOY_CART_FOOTPRINT = Object.freeze({ rear: 1.45, front: 3.65, width: 2 });
const slots = [
  ['forward', 2, ['provisions', 'provisions']],
  ['centre', 4, ['provisions', 'equipment']],
  ['rear', 6, ['equipment', 'equipment']],
];

export function freezeData(data) {
  if (data && typeof data === 'object' && !Object.isFrozen(data)) {
    Object.values(data).forEach(freezeData);
    Object.freeze(data);
  }
  return data;
}

export function createVauConvoySetup({ seed, encounterId, timings = {}, grades = {}, placement }) {
  if (!Number.isSafeInteger(seed) || seed < 1 || typeof encounterId !== 'string' || !encounterId.trim()) {
    throw new Error('A positive seed and encounter ID are required');
  }
  const field = vauField();
  const romans = field.column(seed, true);
  const expectedBand = field.defaultBand();
  const band = placement ?? expectedBand;
  if (band.length !== expectedBand.length || expectedBand.some(expected => {
    const group = band.find(g => g.id === expected.id);
    return !group || group.men !== expected.men || !['guerreiro', 'fundeiro'].includes(group.role)
      || !Number.isFinite(group.x) || !Number.isFinite(group.y) || !field.canPlace(group.x, group.y);
  })) throw new Error('Invalid O Vau convoy deployment');
  const atEntry = field.roadAt(0);
  const stationOf = group => group.x < atEntry.x
    ? (group.x - atEntry.x) * Math.cos(atEntry.facing) + (group.y - atEntry.y) * Math.sin(atEntry.facing)
    : lineDist(group.x, group.y, field.map.def.road).along;
  const footprint = CONVOY_CART_FOOTPRINT;
  const carts = slots.map(([id, index]) => {
    const ahead = romans[index], behind = romans[index + 1];
    const lower = stationOf(behind) + radius(behind.men) + footprint.rear + NAV.gap;
    const upper = stationOf(ahead) - radius(ahead.men) - footprint.front - NAV.gap;
    if (lower > upper) throw new Error(`Convoy slot does not fit: ${id}`);
    const station = (lower + upper) / 2;
    return { id, station, ...field.roadAt(station), footprint, escortIds: [ahead.id, behind.id] };
  });
  const manifest = slots.flatMap(([cartId, , types]) => types.map((type, index) => ({
    id: `${cartId}-${index + 1}`, cartId, type, quantity: 1,
  })));
  // Durations are integer simulation ticks at DT = 0.1 s.
  const timing = { immobilise: 40, pickup: 40, destroy: 30, secureCart: 40, recover: 40 };
  const thresholds = {
    limited: { bundles: 1, withdrawn: 1 },
    success: { bundles: 2, withdrawn: 18 },
    major: { bundles: 4, withdrawn: 24 },
    withdrawal: { withdrawn: 1 },
  };
  for (const [key, value] of Object.entries(timings)) {
    if (!Object.hasOwn(timing, key) || !Number.isSafeInteger(value) || value < 1) throw new Error('Invalid convoy duration');
    timing[key] = value;
  }
  for (const [grade, values] of Object.entries(grades)) {
    if (!Object.hasOwn(thresholds, grade)) throw new Error('Invalid convoy grade');
    for (const [key, value] of Object.entries(values)) {
      const max = key === 'bundles' ? manifest.length : 35;
      if (!Object.hasOwn(thresholds[grade], key) || !Number.isSafeInteger(value) || value < 1 || value > max) {
        throw new Error('Invalid convoy grade threshold');
      }
      thresholds[grade][key] = value;
    }
  }
  if (thresholds.limited.bundles > thresholds.success.bundles || thresholds.success.bundles > thresholds.major.bundles
    || thresholds.withdrawal.withdrawn > thresholds.limited.withdrawn
    || thresholds.limited.withdrawn > thresholds.success.withdrawn || thresholds.success.withdrawn > thresholds.major.withdrawn) {
    throw new Error('Convoy thresholds must be ordered by grade');
  }
  return freezeData({
    rulesetVersion: CONVOY_RULESET, encounterId, seed, battlefieldId: 'vau', routeId: 'vau-east',
    roster: [...romans.map(group => ({ ...group, side: 'romanos' })),
      ...band.map(({ id, role, men, x, y }) => ({ id, role, men, x, y, side: 'lusitanos' }))],
    exits: {
      delivery: field.exitGates.romanos.find(gate => gate.id === 'roman-east'),
      withdrawal: field.exitGates.lusitanos.map(gate => ({ ...gate })),
    },
    carts, manifest, presentationAssets, tuning: { timing, thresholds, carryingSpeed: 0.75 },
  });
}
