// Scenario format v1 (P1–P3): a serialisable description of one tactical map — terrain composition, scenario objects,
// routes, objectives, entrances, spawns and campaign metadata. `compileScenario` turns it into the pure tactical
// structures the existing simulation, navigation and rendering already read: a baked map and `makeNav`.
// The format is data only. Nothing here runs combat or campaign rules.
import { makeNav } from '../nav.js';
import { composeTerrain } from './terrain-composition.js';
import { compileObject, objectObstacles, OBJECT_KINDS } from './scenario-objects.js';

export const SCENARIO_FORMAT = 'sentinel.scenario/1';
export const SCENARIO_ID_PATTERN = /^[a-z0-9][a-z0-9-]{1,48}$/;

const isPoint = p => p && Number.isFinite(p.x) && Number.isFinite(p.y);
const arr = v => (Array.isArray(v) ? v : []);

/** Fill defaults and reject a structurally unusable scenario. Terrain checks happen in `validateScenario`. */
export function normalizeScenario(input) {
  if (!input || typeof input !== 'object') throw new TypeError('Scenario must be an object');
  const spec = structuredClone(input);
  spec.format = spec.format ?? SCENARIO_FORMAT;
  if (spec.format !== SCENARIO_FORMAT) throw new Error(`Unsupported scenario format: ${spec.format}`);
  if (!SCENARIO_ID_PATTERN.test(spec.id ?? '')) throw new Error(`Invalid scenario id: ${spec.id}`);
  if (!spec.size || !(spec.size.w > 0) || !(spec.size.h > 0)) throw new Error('Scenario needs size {w, h} in metres');
  spec.seed = Number.isSafeInteger(spec.seed) ? spec.seed : 1;
  spec.cell = spec.cell ?? 2;
  spec.margin = spec.margin ?? Math.round(Math.max(spec.size.w, spec.size.h) * 0.3);
  spec.title = spec.title ?? spec.id;
  spec.terrain = spec.terrain ?? {};
  spec.objects = arr(spec.objects);
  spec.routes = arr(spec.routes);
  spec.objectives = arr(spec.objectives);
  spec.extractions = arr(spec.extractions);
  spec.entrances = arr(spec.entrances);
  spec.spawns = arr(spec.spawns);
  spec.discoveries = arr(spec.discoveries);
  spec.exploration = spec.exploration ?? null;
  spec.metadata = spec.metadata ?? {};
  spec.discoveries.forEach((discovery, i) => {
    discovery.id = discovery.id ?? `${spec.id}.discovery.${i + 1}`;
    if (!isPoint(discovery.at)) throw new Error(`discoveries.${discovery.id} needs a position`);
  });
  for (const [name, list] of [['objectives', spec.objectives], ['routes', spec.routes], ['extractions', spec.extractions], ['entrances', spec.entrances], ['spawns', spec.spawns]]) {
    list.forEach((item, i) => {
      if (!item.id) item.id = `${name}-${i + 1}`;
      if (!isPoint(item.at ?? item.pts?.[0])) throw new Error(`${name}.${item.id} needs a position`);
    });
  }
  for (const object of spec.objects) {
    if (!OBJECT_KINDS[object.kind]) throw new Error(`Unknown object kind: ${object.kind}`);
    if (!isPoint(object.at)) throw new Error(`Object ${object.id ?? object.kind} needs at {x, y}`);
  }
  return spec;
}

const bridgeDeck = object => {
  if (object.kind !== 'bridge' || object.blocksMovement) return null;
  const half = object.radius;
  const c = Math.cos(object.rotation), s = Math.sin(object.rotation);
  return { kind: 'estrada', line: { pts: [{ x: object.at.x - c * half, y: object.at.y - s * half }, { x: object.at.x + c * half, y: object.at.y + s * half }], width: 4 } };
};

/**
 * Compile a scenario spec into `{ spec, map, nav, objects, ... }`. The map is baked from the terrain composition plus
 * the footprints of blocking objects; navigation is the same `makeNav` the tactical simulation uses.
 */
export function compileScenario(input) {
  const spec = normalizeScenario(input);
  const objects = spec.objects.map((object, i) => compileObject(object, spec.id, i));
  const pads = objects.filter(o => o.padRadius > 0).map(o => ({ x: o.at.x, y: o.at.y, r: o.padRadius, id: o.id }));
  const ground = objects.map(bridgeDeck).filter(Boolean);
  const { def, map, meta } = composeTerrain(spec, { obstacles: objectObstacles(objects), pads, ground });
  for (const object of objects) object.height = Math.round(map.heightAt(object.at.x, object.at.y) * 100) / 100;
  const nav = makeNav(map);
  const routes = spec.routes.map(route => ({
    ...route, side: route.side ?? 'lusitanos',
    length: Math.round(route.pts.slice(1).reduce((sum, p, i) => sum + Math.hypot(p.x - route.pts[i].x, p.y - route.pts[i].y), 0) * 10) / 10,
    cost: nav.polyCost(route.pts),
  }));
  const at = item => ({ x: item.at.x, y: item.at.y, height: Math.round(map.heightAt(item.at.x, item.at.y) * 100) / 100 });
  const objectives = spec.objectives.map(o => ({ ...o, ...at(o), kind: o.kind ?? 'reach', requires: arr(o.requires) }));
  const extractions = spec.extractions.map(e => ({ ...e, ...at(e) }));
  const entrances = spec.entrances.map(e => ({ ...e, ...at(e) }));
  const spawns = spec.spawns.map(s => ({ ...s, ...at(s), side: s.side ?? 'lusitanos', men: s.men ?? 5 }));
  return { format: spec.format, spec, map, nav, objects, routes, objectives, extractions, entrances, spawns, terrainMeta: meta, metadata: spec.metadata };
}

/** A stable grid fingerprint (terrain only), so tests can compare compositions across runs and engines. */
export function scenarioHash(compiled) {
  const { height, kind } = compiled.map.grid;
  let h = 2166136261;
  const add = v => { h = Math.imul(h ^ (v & 255), 16777619); };
  for (let i = 0; i < height.length; i++) {
    const v = Math.round(height[i] * 100);
    add(v); add(v >> 8); add(kind[i]);
  }
  return (h >>> 0).toString(16).padStart(8, '0');
}

/** JSON text for saving, exporting or diffing a scenario. */
export function serializeScenario(spec, spacing = 2) {
  return JSON.stringify({ ...spec, format: SCENARIO_FORMAT }, null, spacing);
}
