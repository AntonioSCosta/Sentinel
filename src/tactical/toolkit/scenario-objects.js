// Data-driven scenario objects (P2). Every object is a plain record with a persistent identifier and interaction
// metadata. The catalogue holds authoring facts only (footprint, cover, sight, what a player may interact with).
// It holds no combat or campaign rules: combat owns damage, the campaign owns consequences.
//
// Instance shape: { kind, id, at: {x, y}, rotation?, state?, meta? }
// Persistent id: "<scenario-id>.<kind>.<slug>", for example "mountain-pass-ambush.barricade.north-gap".
// Interaction durations are integer simulation ticks at 10 Hz (DT = 0.1 s), like the convoy rules.

/** Interaction metadata. `requires` lists tools, people or prior interactions; nothing here runs them. */
const interaction = (action, label, ticks, requires = []) => ({ action, label, durationTicks: ticks, requires });

/** Every reusable scenario object. `visual` is a hint for a neutral placeholder mesh, not final art. */
export const OBJECT_KINDS = Object.freeze({
  bridge: {
    label: 'Bridge', radius: 6, blocksMovement: false, traversable: true, cover: 0, conceal: 0, blocksLos: false,
    interactions: [interaction('cross', 'Cross the bridge', 0), interaction('cut', 'Cut the bridge', 60, ['tools'])],
    states: { intact: {}, collapsed: { blocksMovement: true, traversable: false } },
    defaultState: 'intact', padRadius: 5, visual: { form: 'deck', height: 1.2, colour: [0.42, 0.38, 0.31] },
  },
  gate: {
    label: 'Gate', radius: 3, blocksMovement: false, traversable: true, cover: 0.3, conceal: 0, blocksLos: false,
    interactions: [interaction('open', 'Open the gate', 15), interaction('bar', 'Bar the gate', 25), interaction('breach', 'Breach the gate', 80, ['tools'])],
    states: { closed: {}, open: {}, barred: {} }, defaultState: 'closed',
    visual: { form: 'gate', height: 3.4, colour: [0.35, 0.28, 0.22] },
  },
  barricade: {
    label: 'Barricade', radius: 3.5, blocksMovement: true, traversable: false, cover: 0.6, conceal: 0.1, blocksLos: false,
    interactions: [interaction('dismantle', 'Dismantle the barricade', 40, ['tools']), interaction('burn', 'Burn the barricade', 50, ['fire'])],
    visual: { form: 'wall', height: 1.6, colour: [0.34, 0.27, 0.19] },
  },
  roundhouse: {
    label: 'Roundhouse', radius: 6, blocksMovement: true, traversable: false, cover: 0.8, conceal: 0.2, blocksLos: true,
    interactions: [interaction('search', 'Search the roundhouse', 40), interaction('burn', 'Burn the roundhouse', 70, ['fire'])],
    visual: { form: 'hut', height: 4, colour: [0.37, 0.3, 0.23] }, padRadius: 8,
  },
  watchtower: {
    label: 'Watchtower', radius: 3, blocksMovement: true, traversable: false, cover: 0.5, conceal: 0, blocksLos: false,
    sightRange: 60, interactions: [interaction('climb', 'Climb the watchtower', 20), interaction('burn', 'Burn the watchtower', 60, ['fire'])],
    visual: { form: 'tower', height: 7, colour: [0.32, 0.28, 0.23] }, padRadius: 4,
  },
  'supply-depot': {
    label: 'Supply depot', radius: 4, blocksMovement: false, traversable: true, cover: 0.2, conceal: 0, blocksLos: false,
    interactions: [interaction('search', 'Search the depot', 30), interaction('burn', 'Burn the depot', 45, ['fire']), interaction('carry', 'Carry supplies', 25)],
    visual: { form: 'crates', height: 1.4, colour: [0.45, 0.36, 0.24] },
  },
  'prisoner-enclosure': {
    label: 'Prisoner enclosure', radius: 6, blocksMovement: true, traversable: false, cover: 0.2, conceal: 0, blocksLos: false,
    interactions: [interaction('free', 'Free the prisoners', 50), interaction('guide', 'Guide the prisoners out', 60)],
    encloses: 'prisoners', visual: { form: 'fence', height: 2.4, colour: [0.36, 0.3, 0.2] }, padRadius: 7,
  },
  'abandoned-equipment': {
    label: 'Abandoned equipment', radius: 2, blocksMovement: false, traversable: true, cover: 0.15, conceal: 0.15, blocksLos: false,
    interactions: [interaction('salvage', 'Salvage equipment', 30), interaction('inspect', 'Inspect equipment', 20)],
    visual: { form: 'debris', height: 0.7, colour: [0.38, 0.33, 0.27] },
  },
  'rock-formation': {
    label: 'Rock formation', radius: 3.5, blocksMovement: true, traversable: false, cover: 0.8, conceal: 0.3, blocksLos: true,
    interactions: [interaction('climb', 'Climb the rocks', 25)],
    visual: { form: 'rock', height: 3.2, colour: [0.34, 0.34, 0.33] },
  },
  'trap-site': {
    label: 'Trap preparation site', radius: 3, blocksMovement: false, traversable: true, cover: 0, conceal: 0.2, blocksLos: false,
    interactions: [interaction('prepare-trap', 'Prepare a trap', 35, ['tools']), interaction('disarm-trap', 'Disarm the trap', 25)],
    visual: { form: 'ground-mark', height: 0.1, colour: [0.3, 0.26, 0.2] },
  },
  concealment: {
    label: 'Concealment area', radius: 5, blocksMovement: false, traversable: true, cover: 0.1, conceal: 0.5, blocksLos: false,
    interactions: [interaction('hide', 'Hide the band', 0), interaction('watch', 'Watch from cover', 0)],
    visual: { form: 'brush', height: 1.1, colour: [0.24, 0.3, 0.19] },
  },
  'extraction-point': {
    label: 'Extraction point', radius: 3, blocksMovement: false, traversable: true, cover: 0, conceal: 0, blocksLos: false,
    interactions: [interaction('extract', 'Leave the field', 0)],
    visual: { form: 'marker', height: 1.8, colour: [0.55, 0.45, 0.25] },
  },
  campfire: {
    label: 'Campfire', radius: 2, blocksMovement: false, traversable: true, cover: 0, conceal: 0, blocksLos: false,
    interactions: [interaction('light', 'Light the fire', 20, ['fire']), interaction('douse', 'Douse the fire', 15)],
    states: { cold: {}, lit: {} }, defaultState: 'cold',
    visual: { form: 'fire', height: 0.6, colour: [0.6, 0.35, 0.15] },
  },
});

export const OBJECT_KIND_IDS = Object.freeze(Object.keys(OBJECT_KINDS));

/** Persistent object identifier: `<scenario>.<kind>.<slug>`. */
export const OBJECT_ID_PATTERN = /^[a-z0-9][a-z0-9-]{1,40}\.[a-z0-9-]{2,24}\.[a-z0-9-]{1,48}$/;

export function slugify(value) {
  return String(value ?? '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 48);
}

export function objectId(scenarioId, kind, slug) {
  return `${scenarioId}.${kind}.${slugify(slug)}`;
}

/**
 * Resolve one instance against the catalogue: merged state, footprint, interaction metadata and a persistent id.
 * `index` only names objects that arrive without an id, so authoring stays quick without giving up identity.
 */
export function compileObject(instance, scenarioId, index = 0) {
  const kind = OBJECT_KINDS[instance.kind];
  if (!kind) throw new Error(`Unknown object kind: ${instance.kind}`);
  const id = instance.id || objectId(scenarioId, instance.kind, instance.slug || `${index + 1}`);
  if (!OBJECT_ID_PATTERN.test(id)) throw new Error(`Invalid object id: ${id}`);
  const state = instance.state ?? kind.defaultState ?? null;
  const stateRules = (kind.states && state && kind.states[state]) || {};
  return {
    id, kind: instance.kind, label: kind.label,
    at: { x: instance.at.x, y: instance.at.y }, height: null,
    rotation: instance.rotation ?? 0, state,
    radius: kind.radius,
    blocksMovement: stateRules.blocksMovement ?? kind.blocksMovement,
    traversable: stateRules.traversable ?? kind.traversable ?? !kind.blocksMovement,
    cover: kind.cover, conceal: kind.conceal, blocksLos: kind.blocksLos,
    sightRange: kind.sightRange ?? 0,
    interactions: kind.interactions.map(i => ({ ...i, requires: [...i.requires] })),
    encloses: kind.encloses ?? null,
    padRadius: kind.padRadius ?? 0,
    visual: { ...kind.visual },
    meta: { ...(instance.meta ?? {}) },
  };
}

/** Objects that stop movement also stop navigation: their footprint becomes a terrain obstacle. */
export function objectObstacles(objects) {
  return objects.filter(o => o.blocksMovement).map(o => ({ id: o.id, circle: { x: o.at.x, y: o.at.y, r: o.radius } }));
}
