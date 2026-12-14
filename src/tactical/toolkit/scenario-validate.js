// Scenario validation (P5). Checks a scenario spec — or an already compiled one — for the failures that make a map
// unplayable or unfair: unreachable objectives, blocked entrances, wrong navigation, overlapping structures,
// inaccessible extraction points, terrain/collision mismatches and impossible elevation changes.
// Pure and deterministic: it reads the baked map and the navigation grid, and never changes them.
import { normalizeScenario, compileScenario, SCENARIO_ID_PATTERN } from './scenario-format.js';
import { OBJECT_KINDS, OBJECT_ID_PATTERN } from './scenario-objects.js';

/** Every validation finding carries one of these codes. */
export const VALIDATION_CODES = Object.freeze({
  FORMAT: 'FORMAT',
  SCENARIO_ID: 'SCENARIO_ID',
  UNKNOWN_KIND: 'UNKNOWN_KIND',
  INVALID_ID: 'INVALID_ID',
  DUPLICATE_ID: 'DUPLICATE_ID',
  OUT_OF_BOUNDS: 'OUT_OF_BOUNDS',
  BLOCKED_ENTRANCE: 'BLOCKED_ENTRANCE',
  UNREACHABLE_OBJECTIVE: 'UNREACHABLE_OBJECTIVE',
  UNREACHABLE_DISCOVERY: 'UNREACHABLE_DISCOVERY',
  INACCESSIBLE_EXTRACTION: 'INACCESSIBLE_EXTRACTION',
  OVERLAPPING_OBJECTS: 'OVERLAPPING_OBJECTS',
  TERRAIN_COLLISION: 'TERRAIN_COLLISION',
  BLOCKED_PATH: 'BLOCKED_PATH',
  INVALID_ELEVATION: 'INVALID_ELEVATION',
  ROUTE_DETOUR: 'ROUTE_DETOUR',
  ROUTE_IN_WATER: 'ROUTE_IN_WATER',
  NO_ROUTES: 'NO_ROUTES',
  NO_METADATA: 'NO_METADATA',
  COMPILE_ERROR: 'COMPILE_ERROR',
});

export const ELEVATION_LIMIT = 1.15;   // m of climb per metre travelled on an authored route
const TAU16 = 6.283185307179586;

const finding = (code, message, at) => ({ code, message, ...(at ? { at: { x: Math.round(at.x * 10) / 10, y: Math.round(at.y * 10) / 10 } } : {}) });
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

/** The nearest passable point to `p`, searching rings in a fixed order, or null. */
export function nearestPassable(nav, p, radius = 20) {
  if (nav.passable(p.x, p.y)) return { x: p.x, y: p.y };
  for (let r = 2; r <= radius; r += 2) for (let k = 0; k < 16; k++) {
    const a = (k / 16) * TAU16, x = p.x + r * Math.cos(a), y = p.y + r * Math.sin(a);
    if (nav.passable(x, y)) return { x, y };
  }
  return null;
}

/** True when a group of `men` can walk between two points on this map. */
export function canReach(nav, from, to, men = 5) {
  const a = nearestPassable(nav, from), b = nearestPassable(nav, to);
  if (!a || !b) return false;
  return nav.findPath(a, b, men) !== null;
}

function structural(spec) {
  const errors = [], warnings = [];
  if (spec.format !== 'sentinel.scenario/1') errors.push(finding(VALIDATION_CODES.FORMAT, `Expected format sentinel.scenario/1, found ${spec.format}`));
  if (!SCENARIO_ID_PATTERN.test(spec.id ?? '')) errors.push(finding(VALIDATION_CODES.SCENARIO_ID, `Invalid scenario id: ${spec.id}`));
  if (!Array.isArray(spec.objects)) return { errors, warnings };
  const ids = new Set(), { w, h } = spec.size;
  for (const object of spec.objects) {
    if (!OBJECT_KINDS[object.kind]) {
      errors.push(finding(VALIDATION_CODES.UNKNOWN_KIND, `Unknown object kind: ${object.kind}`, object.at));
      continue;
    }
    if (!object.id || !OBJECT_ID_PATTERN.test(object.id)) errors.push(finding(VALIDATION_CODES.INVALID_ID, `Object id must look like "<scenario>.<kind>.<slug>": ${object.id ?? '(missing)'}`, object.at));
    else if (ids.has(object.id)) errors.push(finding(VALIDATION_CODES.DUPLICATE_ID, `Duplicate object id: ${object.id}`, object.at));
    ids.add(object.id);
    if (object.at.x < 0 || object.at.y < 0 || object.at.x > w || object.at.y > h) errors.push(finding(VALIDATION_CODES.OUT_OF_BOUNDS, `${object.id} lies outside the ${w} × ${h} m field`, object.at));
    else if (object.at.x < 2 || object.at.y < 2 || object.at.x > w - 2 || object.at.y > h - 2) warnings.push(finding(VALIDATION_CODES.OUT_OF_BOUNDS, `${object.id} touches the field edge`, object.at));
  }
  for (const [name, list] of [['objectives', spec.objectives], ['routes', spec.routes], ['extractions', spec.extractions], ['entrances', spec.entrances], ['spawns', spec.spawns]]) {
    const seen = new Set();
    for (const item of list ?? []) {
      if (seen.has(item.id)) errors.push(finding(VALIDATION_CODES.DUPLICATE_ID, `Duplicate ${name} id: ${item.id}`, item.at ?? item.pts?.[0]));
      seen.add(item.id);
    }
  }
  for (const discovery of spec.discoveries ?? []) {
    if (!OBJECT_ID_PATTERN.test(discovery.id ?? '')) errors.push(finding(VALIDATION_CODES.INVALID_ID, `Discovery id must look like "<scenario>.discovery.<slug>": ${discovery.id ?? '(missing)'}`, discovery.at));
    else if (ids.has(discovery.id)) errors.push(finding(VALIDATION_CODES.DUPLICATE_ID, `Duplicate discovery id: ${discovery.id}`, discovery.at));
    if (discovery.at.x < 0 || discovery.at.y < 0 || discovery.at.x > w || discovery.at.y > h) errors.push(finding(VALIDATION_CODES.OUT_OF_BOUNDS, `${discovery.id} lies outside the ${w} × ${h} m field`, discovery.at));
    if (discovery.object_id && !ids.has(discovery.object_id)) errors.push(finding(VALIDATION_CODES.INVALID_ID, `${discovery.id} names unknown object ${discovery.object_id}`, discovery.at));
    ids.add(discovery.id);
  }
  if (!spec.routes?.length) warnings.push(finding(VALIDATION_CODES.NO_ROUTES, 'No authored routes: tactical options cannot be reviewed'));
  if (!spec.metadata || !Object.keys(spec.metadata).length) warnings.push(finding(VALIDATION_CODES.NO_METADATA, 'No campaign metadata: the campaign cannot select this map (P4)'));
  return { errors, warnings };
}

/** Validate a scenario spec. Compiles it too, so terrain, navigation and object placement are checked together. */
export function validateScenario(input) {
  let spec;
  try {
    spec = normalizeScenario(input);
  } catch (error) {
    const code = /Unknown object kind/.test(error.message) ? VALIDATION_CODES.UNKNOWN_KIND
      : /format/i.test(error.message) ? VALIDATION_CODES.FORMAT
        : /scenario id/i.test(error.message) ? VALIDATION_CODES.SCENARIO_ID
          : VALIDATION_CODES.COMPILE_ERROR;
    return report([finding(code, error.message)], []);
  }
  const { errors, warnings } = structural(spec);
  if (errors.length) return report(errors, warnings);
  let compiled;
  try {
    compiled = compileScenario(spec);
  } catch (error) {
    return report([...errors, finding(VALIDATION_CODES.COMPILE_ERROR, error.message)], warnings);
  }
  const terrain = validateCompiled(compiled);
  return report([...errors, ...terrain.errors], [...warnings, ...terrain.warnings], compiled);
}

/** Validate an already compiled scenario (useful in tests and in the editor tool). */
export function validateCompiled(compiled) {
  const { nav, map, objects, routes, objectives, extractions, entrances, spawns } = compiled;
  const errors = [], warnings = [];
  const entryPoints = [...entrances, ...spawns];
  const entry = entryPoints.length ? entryPoints : [{ at: { x: map.w / 2, y: map.h / 2 }, id: 'field-centre' }];
  const pointOf = item => item.at ?? item;

  // --- entrances: an entrance must open onto passable ground ---
  for (const entrance of entrances) {
    const exit = nearestPassable(nav, entrance.at, 10);
    if (!exit || dist(exit, entrance.at) > 8) errors.push(finding(VALIDATION_CODES.BLOCKED_ENTRANCE, `${entrance.id} has no passable exit within 8 m`, entrance.at));
    else if (entryPoints.length > 1 && !canReach(nav, exit, pointOf(entryPoints.find(e => e !== entrance)) ?? exit)) warnings.push(finding(VALIDATION_CODES.BLOCKED_ENTRANCE, `${entrance.id} is cut off from the other approach points`, entrance.at));
  }

  // --- objectives: on passable ground and reachable from at least one entrance or spawn ---
  for (const objective of objectives) {
    if (!nearestPassable(nav, objective.at, 12)) { errors.push(finding(VALIDATION_CODES.UNREACHABLE_OBJECTIVE, `${objective.id} stands on impassable ground`, objective.at)); continue; }
    if (!entry.some(from => canReach(nav, pointOf(from), objective.at))) errors.push(finding(VALIDATION_CODES.UNREACHABLE_OBJECTIVE, `${objective.id} cannot be reached from any entrance or spawn`, objective.at));
  }

  // --- discoveries: on passable ground and reachable from an entrance or spawn ---
  for (const discovery of compiled.spec.discoveries ?? []) {
    if (!nearestPassable(nav, discovery.at, 12)) { errors.push(finding(VALIDATION_CODES.UNREACHABLE_DISCOVERY, `${discovery.id} stands on impassable ground`, discovery.at)); continue; }
    if (!entry.some(from => canReach(nav, pointOf(from), discovery.at))) errors.push(finding(VALIDATION_CODES.UNREACHABLE_DISCOVERY, `${discovery.id} cannot be reached from any entrance or spawn`, discovery.at));
  }
  const explorationSpawn = compiled.spec.exploration?.spawn_at;
  if (explorationSpawn && !nearestPassable(nav, explorationSpawn, 12)) errors.push(finding(VALIDATION_CODES.BLOCKED_ENTRANCE, `exploration spawn has no passable ground`, explorationSpawn));

  // --- extraction points: on passable ground and reachable ---
  for (const extraction of extractions) {
    if (!nearestPassable(nav, extraction.at, 12)) { errors.push(finding(VALIDATION_CODES.INACCESSIBLE_EXTRACTION, `${extraction.id} stands on impassable ground`, extraction.at)); continue; }
    if (!entry.some(from => canReach(nav, pointOf(from), extraction.at))) errors.push(finding(VALIDATION_CODES.INACCESSIBLE_EXTRACTION, `${extraction.id} cannot be reached from any entrance or spawn`, extraction.at));
    if (designedForBand(extraction) && !spawns.some(from => canReach(nav, from.at, extraction.at))) errors.push(finding(VALIDATION_CODES.INACCESSIBLE_EXTRACTION, `${extraction.id} is not reachable by the band`, extraction.at));
  }

  // --- objects: overlapping structures, impossible footing, intact bridges over deep water ---
  for (let i = 0; i < objects.length; i++) for (let j = i + 1; j < objects.length; j++) {
    const a = objects[i], b = objects[j], gap = a.radius + b.radius - dist(a.at, b.at);
    if (gap <= 0.5) continue;
    const bothBlock = a.blocksMovement && b.blocksMovement;
    const entryPoint = bothBlock ? errors : warnings;
    entryPoint.push(finding(VALIDATION_CODES.OVERLAPPING_OBJECTS, `${a.id} and ${b.id} overlap by ${gap.toFixed(1)} m`, { x: (a.at.x + b.at.x) / 2, y: (a.at.y + b.at.y) / 2 }));
  }
  for (const object of objects) {
    const kind = map.kindNameAt(object.at.x, object.at.y);
    if (object.blocksMovement && (kind === 'agua' || kind === 'vau') && object.kind !== 'bridge') {
      errors.push(finding(VALIDATION_CODES.TERRAIN_COLLISION, `${object.id} blocks movement but stands in water`, object.at));
    }
    if (object.kind === 'bridge' && !object.blocksMovement && !map.passable(object.at.x, object.at.y)) {
      errors.push(finding(VALIDATION_CODES.TERRAIN_COLLISION, `${object.id} is intact but its deck is not passable`, object.at));
    }
    if (!map.passable(object.at.x, object.at.y) && ['extraction-point', 'concealment', 'trap-site', 'campfire'].includes(object.kind)) {
      errors.push(finding(VALIDATION_CODES.TERRAIN_COLLISION, `${object.id} needs passable ground`, object.at));
    }
  }

  // --- routes: passable, not cut by structures, sane slopes, no long detours or deep-water crossings ---
  for (const route of routes) {
    const start = route.pts[0], end = route.pts[route.pts.length - 1];
    if (!Number.isFinite(route.cost)) {
      errors.push(finding(VALIDATION_CODES.BLOCKED_PATH, `${route.id} crosses impassable terrain`, start));
      continue;
    }
    for (let i = 1; i < route.pts.length; i++) {
      const a = route.pts[i - 1], b = route.pts[i], d = dist(a, b), steps = Math.max(1, Math.ceil(d / 2));
      let worst = 0, wet = 0, wetRun = 0;
      for (let s = 1; s <= steps; s++) {
        const t = s / steps, p = { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t };
        const z0 = map.heightAt(a.x + (b.x - a.x) * ((s - 1) / steps), a.y + (b.y - a.y) * ((s - 1) / steps));
        const slope = Math.abs(map.heightAt(p.x, p.y) - z0) / Math.max(0.5, d / steps);
        worst = Math.max(worst, slope);
        if (map.kindNameAt(p.x, p.y) === 'agua') { wetRun++; wet = Math.max(wet, wetRun); } else wetRun = 0;
      }
      if (worst > ELEVATION_LIMIT && dist(a, b) > 1) errors.push(finding(VALIDATION_CODES.INVALID_ELEVATION, `${route.id} climbs ${worst.toFixed(2)} m/m between two points (limit ${ELEVATION_LIMIT})`, a));
      if (wet >= 3) warnings.push(finding(VALIDATION_CODES.ROUTE_IN_WATER, `${route.id} enters deep water away from a ford`, a));
    }
    const direct = nav.findPath(start, end, 5);
    if (direct) {
      const directCost = nav.polyCost(direct);
      if (route.cost > directCost * 4 && route.length > 40) warnings.push(finding(VALIDATION_CODES.ROUTE_DETOUR, `${route.id} costs ${Math.round(route.cost)} against ${Math.round(directCost)} for the direct path`, start));
    }
    if (!nearestPassable(nav, start, 6)) warnings.push(finding(VALIDATION_CODES.BLOCKED_PATH, `${route.id} starts on impassable ground`, start));
  }

  return { errors, warnings };
}

const designedForBand = extraction => !extraction.side || extraction.side === 'lusitanos';

function report(errors, warnings, compiled = null) {
  return {
    ok: errors.length === 0,
    errors, warnings,
    scenario: compiled?.spec.id ?? null,
    compiled,
    summary: errors.length
      ? `${errors.length} error${errors.length === 1 ? '' : 's'}, ${warnings.length} warning${warnings.length === 1 ? '' : 's'}`
      : `valid, ${warnings.length} warning${warnings.length === 1 ? '' : 's'}`,
  };
}
