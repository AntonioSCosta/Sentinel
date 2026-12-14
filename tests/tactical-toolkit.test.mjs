// Tactical terrain & scenario toolkit v2: composition tools, the four experimental layouts, scenario object identity,
// validation of the failures P5 names, campaign map selection (P4) and the Godot/art export.
// Pure checks: no browser, no rendering, no campaign state.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { composeTerrain, riverBanks } from '../src/tactical/toolkit/terrain-composition.js';
import { SCENARIO_FORMAT, compileScenario, scenarioHash, serializeScenario } from '../src/tactical/toolkit/scenario-format.js';
import { objectId, OBJECT_ID_PATTERN, OBJECT_KINDS, OBJECT_KIND_IDS } from '../src/tactical/toolkit/scenario-objects.js';
import { validateScenario, VALIDATION_CODES } from '../src/tactical/toolkit/scenario-validate.js';
import { selectScenario } from '../src/tactical/toolkit/scenario-select.js';
import { exportScenario, KIND_PALETTE } from '../src/tactical/toolkit/export.js';
import { SCENARIO_TEMPLATES, templateById } from '../src/tactical/toolkit/templates/index.js';
import { exportGodot2D, GODOT2D } from '../src/tactical/toolkit/godot2d-export.js';

const codes = report => new Set(report.errors.map(e => e.code));

// --- composition tools ---

test('a composition is deterministic: same data, same height and kind grid', () => {
  const spec = {
    id: 'determinism', size: { w: 80, h: 60 }, seed: 9, cell: 2, margin: 16,
    terrain: {
      relief: { base: 4, roughness: 0.6, hills: [{ x: 40, y: 30, r: 24, height: 9 }] },
      rivers: [{ id: 'stream', pts: [{ x: 0, y: 30 }, { x: 40, y: 34 }, { x: 80, y: 28 }], width: { start: 3, end: 6 }, depth: 1, fords: [{ along: 40, halfWidth: 7 }] }],
      roads: [{ id: 'road', pts: [{ x: 0, y: 50 }, { x: 80, y: 46 }], width: 4 }],
      forests: [{ kind: 'souto', poly: [{ x: 4, y: 4 }, { x: 30, y: 4 }, { x: 30, y: 22 }, { x: 4, y: 22 }], threshold: 0.4 }],
      rocks: [{ id: 'tors', area: { circle: { x: 60, y: 14, r: 14 } }, count: 5, radius: [1.5, 3] }],
    },
  };
  const a = composeTerrain(spec), b = composeTerrain(spec);
  assert.equal(scenarioHash({ map: a.map }), scenarioHash({ map: b.map }));
  assert.ok(a.map.kindNameAt(40, 34) !== undefined);
  const kinds = new Set(a.map.grid.kind);
  assert.ok(kinds.size >= 4, `composition paints several kinds (${kinds.size})`);
});

test('rivers vary in width, curve their banks and keep a natural ford', () => {
  const spec = {
    id: 'river', size: { w: 120, h: 90 }, seed: 4, cell: 2, margin: 20,
    terrain: {
      rivers: [{ id: 'river', pts: [{ x: 0, y: 20 }, { x: 40, y: 40 }, { x: 80, y: 30 }, { x: 120, y: 50 }], width: { start: 4, end: 9 }, depth: 1.4, fords: [{ along: 60, halfWidth: 8 }] }],
      roads: [{ id: 'road', pts: [{ x: 20, y: 0 }, { x: 30, y: 90 }], width: 4 }],
    },
  };
  const { meta, map } = composeTerrain(spec);
  const river = meta.rivers[0];
  assert.ok(river.widthAt(20) > 0 && river.widthAt(110) > river.widthAt(20), 'the river widens downstream');
  assert.ok(river.banks.left.length > 4 && river.banks.right.length === river.banks.left.length, 'bank lines curve along the river');
  const widthAtStart = river.widthAt(2), widthAtEnd = river.widthAt(118);
  assert.notEqual(widthAtStart, widthAtEnd);
  assert.ok(meta.fords.length >= 1, 'a declared ford exists');
  assert.ok(meta.fords.some(f => map.kindNameAt(f.x, f.y) === 'vau'), 'the ford is painted as a crossing');
  const banks = riverBanks(river.pts, river.widthAt, 4);
  assert.ok(banks.left.some(p => p.y !== river.pts[0].y), 'bank points leave the centre line');
});

test('terrain composition uses only the arithmetic the grid relies on', () => {
  const src = fs.readFileSync(new URL('../src/tactical/toolkit/terrain-composition.js', import.meta.url), 'utf8')
    .split('\n').filter(line => !/^\s*(\/\/|\*|\/\*\*)/.test(line)).join('\n');
  assert.doesNotMatch(src, /Math\.(hypot|exp|pow|log|sin|cos|tan)\b/);
});

// --- the four layouts ---

test('the four experimental layouts validate', () => {
  assert.equal(SCENARIO_TEMPLATES.length, 4);
  for (const template of SCENARIO_TEMPLATES) {
    const report = validateScenario(template);
    assert.equal(report.ok, true, `${template.id}: ${report.errors.map(e => `${e.code} ${e.message}`).join(' | ')}`);
    assert.equal(report.warnings.length, 0, `${template.id} has warnings: ${report.warnings.map(w => w.message).join(' | ')}`);
  }
});

test('the layouts are geographically different and each offers several routes', () => {
  const hashes = new Set(), sizes = new Set();
  for (const template of SCENARIO_TEMPLATES) {
    const compiled = compileScenario(template);
    hashes.add(scenarioHash(compiled));
    sizes.add(`${compiled.map.w}x${compiled.map.h}`);
    assert.ok(template.routes.length >= 3, `${template.id} has at least three authored routes`);
    assert.ok(template.objectives.length >= 2, `${template.id} has several objectives`);
    const kinds = new Set(compiled.map.grid.kind);
    assert.ok(kinds.size >= 6, `${template.id} mixes ${kinds.size} ground kinds`);
    // every authored route is walkable and finishes on the map
    for (const route of compiled.routes) {
      assert.ok(Number.isFinite(route.cost), `${template.id}/${route.id} is walkable`);
      assert.ok(route.length > 20, `${template.id}/${route.id} is a real route (${route.length} m)`);
    }
    assert.ok(compiled.terrainMeta.fords.length >= 1 || template.id === 'mountain-pass-ambush', `${template.id} has a river crossing`);
  }
  assert.equal(hashes.size, 4, 'each layout composes its own terrain');
  assert.ok(sizes.size >= 3, 'the layouts use different field sizes');
});

test('the layouts use every reusable scenario object at least once', () => {
  const used = new Set(SCENARIO_TEMPLATES.flatMap(t => t.objects.map(o => o.kind)));
  assert.deepEqual([...used].sort(), [...OBJECT_KIND_IDS].sort());
  const ids = SCENARIO_TEMPLATES.flatMap(t => t.objects.map(o => o.id));
  assert.equal(new Set(ids).size, ids.length, 'object ids are unique across layouts');
  for (const id of ids) assert.match(id, OBJECT_ID_PATTERN);
  assert.equal(objectId('roman-outpost', 'gate', 'West Gate'), 'roman-outpost.gate.west-gate');
});

test('scenario objects carry identity, interaction metadata and no combat or campaign rules', () => {
  for (const kind of Object.values(OBJECT_KINDS)) {
    assert.ok(kind.radius > 0 && Number.isFinite(kind.cover) && Number.isFinite(kind.conceal), 'footprint and terrain facts');
    for (const action of kind.interactions) {
      assert.ok(action.action && action.label && Number.isInteger(action.durationTicks), `${kind.label}/${action.action} metadata`);
      assert.ok(!('damage' in action) && !('reward' in action), 'no combat or campaign rule in an object');
    }
    assert.ok(!('hp' in kind) && !('cost' in kind), 'catalogue stays authoring data');
  }
});

test('objects resolve to their persistent id, state and height on the map', () => {
  const compiled = compileScenario(templateById('roman-outpost'));
  const gate = compiled.objects.find(o => o.kind === 'gate');
  assert.equal(gate.id, 'roman-outpost.gate.west-gate');
  assert.equal(gate.state, 'closed');
  assert.ok(Number.isFinite(gate.height));
  const bridge = compileScenario(templateById('abandoned-settlement')).objects.find(o => o.kind === 'bridge');
  assert.equal(bridge.blocksMovement, true, 'a collapsed bridge stops movement');
});

// --- validation failures (P5) ---

const baseScenario = (overrides = {}) => ({
  format: SCENARIO_FORMAT, id: 'test-map', size: { w: 120, h: 80 }, seed: 7, cell: 2, margin: 20,
  terrain: { relief: { base: 4, roughness: 0.2 }, roads: [{ id: 'road', pts: [{ x: 4, y: 40 }, { x: 116, y: 40 }], width: 5 }] },
  objects: [],
  routes: [{ id: 'main', pts: [{ x: 6, y: 40 }, { x: 116, y: 40 }] }],
  objectives: [{ id: 'goal', at: { x: 100, y: 40 } }],
  entrances: [{ id: 'west', side: 'romanos', at: { x: 4, y: 40 } }],
  spawns: [{ id: 'band', at: { x: 30, y: 52 } }],
  extractions: [{ id: 'out', side: 'lusitanos', at: { x: 10, y: 30 } }],
  metadata: { encounterTypes: ['test'] },
  ...overrides,
});
const wall = (x0 = 58, x1 = 70) => ({ kind: 'granito', poly: [{ x: x0, y: -40 }, { x: x1, y: -40 }, { x: x1, y: 120 }, { x: x0, y: 120 }] });
const withWall = (patch = {}) => baseScenario({
  terrain: { relief: { base: 4, roughness: 0.2 }, patches: [{ kind: 'granito', poly: wall().poly }] },   // no road: nothing paints over the wall
  ...patch,
});

test('validation: a wall without a gap makes the objective unreachable', () => {
  const report = validateScenario(withWall());
  assert.equal(report.ok, false);
  assert.ok(codes(report).has(VALIDATION_CODES.UNREACHABLE_OBJECTIVE));
  assert.ok(codes(report).has(VALIDATION_CODES.BLOCKED_PATH));
});

test('validation: an entrance that opens onto rock is blocked', () => {
  const report = validateScenario(baseScenario({
    terrain: { relief: { base: 4, roughness: 0.2 }, patches: [{ kind: 'granito', poly: wall(46, 74).poly }] },
    entrances: [{ id: 'rock', side: 'romanos', at: { x: 60, y: 40 } }],
    spawns: [], extractions: [],
  }));
  assert.ok(codes(report).has(VALIDATION_CODES.BLOCKED_ENTRANCE));
});

test('validation: an extraction point behind a wall is inaccessible', () => {
  const report = validateScenario(withWall({
    spawns: [], extractions: [{ id: 'cut-off', side: 'lusitanos', at: { x: 100, y: 20 } }], objectives: [],
  }));
  assert.ok(codes(report).has(VALIDATION_CODES.INACCESSIBLE_EXTRACTION));
});

test('validation: two blocking structures may not overlap', () => {
  const report = validateScenario(baseScenario({ objects: [
    { kind: 'roundhouse', id: 'test-map.roundhouse.one', at: { x: 80, y: 20 } },
    { kind: 'roundhouse', id: 'test-map.roundhouse.two', at: { x: 84, y: 22 } },
  ] }));
  assert.ok(codes(report).has(VALIDATION_CODES.OVERLAPPING_OBJECTS));
});

test('validation: a route that climbs a cliff face is rejected', () => {
  const report = validateScenario(baseScenario({
    terrain: { relief: { base: 2, roughness: 0.1, hills: [{ x: 60, y: 40, r: 14, height: 44 }] }, roads: [{ id: 'road', pts: [{ x: 4, y: 70 }, { x: 116, y: 70 }], width: 5 }] },
    routes: [{ id: 'over-hill', pts: [{ x: 40, y: 40 }, { x: 60, y: 40 }, { x: 80, y: 40 }] }],
    objectives: [{ id: 'goal', at: { x: 100, y: 70 } }],
  }));
  assert.ok(codes(report).has(VALIDATION_CODES.INVALID_ELEVATION));
});

test('validation: duplicate ids, unknown kinds, bad format and objects out of bounds are reported', () => {
  const duplicate = validateScenario(baseScenario({ objects: [
    { kind: 'campfire', id: 'test-map.campfire.one', at: { x: 60, y: 20 } },
    { kind: 'campfire', id: 'test-map.campfire.one', at: { x: 70, y: 20 } },
  ] }));
  assert.ok(codes(duplicate).has(VALIDATION_CODES.DUPLICATE_ID));

  const unknown = validateScenario(baseScenario({ objects: [{ kind: 'dragon', id: 'test-map.dragon.one', at: { x: 60, y: 20 } }] }));
  assert.ok(codes(unknown).has(VALIDATION_CODES.UNKNOWN_KIND));

  const format = validateScenario(baseScenario({ format: 'sentinel.scenario/0' }));
  assert.ok(codes(format).has(VALIDATION_CODES.FORMAT));

  const outside = validateScenario(baseScenario({ objects: [{ kind: 'campfire', id: 'test-map.campfire.edge', at: { x: 300, y: 20 } }] }));
  assert.ok(codes(outside).has(VALIDATION_CODES.OUT_OF_BOUNDS));
});

test('validation: a valid map reports no errors and no warnings', () => {
  const report = validateScenario(baseScenario());
  assert.equal(report.ok, true, report.errors.map(e => e.message).join('; '));
  assert.equal(report.warnings.length, 0);
});

// --- campaign selection (P4) ---

test('selection: campaign criteria choose the layout that supports them', () => {
  const cases = [
    [{ encounterType: 'ambush', terrain: 'rocky', timeOfDay: 'dawn' }, 'mountain-pass-ambush'],
    [{ encounterType: 'defence', settlement: 'roundhouse-village' }, 'lusitanian-settlement-defence'],
    [{ encounterType: 'outpost-assault', objectives: ['rescue'] }, 'roman-outpost'],
    [{ encounterType: 'exploration', region: 'lusitania-ruins' }, 'abandoned-settlement'],
  ];
  for (const [query, expected] of cases) {
    const { selected, ranked } = selectScenario(SCENARIO_TEMPLATES, query);
    assert.ok(selected, JSON.stringify(query));
    assert.equal(selected.id, expected);
    assert.equal(ranked[0].id, expected);
    assert.equal(selectScenario(SCENARIO_TEMPLATES, query).selected.id, expected, 'deterministic');
  }
  assert.equal(selectScenario(SCENARIO_TEMPLATES, { encounterType: 'naval-battle' }).selected, null);
  assert.equal(selectScenario(SCENARIO_TEMPLATES, { objectives: ['rescue'] }).selected.id, 'roman-outpost');
});

// --- export ---

test('export: JSON for Godot and the art pass has a grid, objects, routes and a palette', () => {
  const data = exportScenario(templateById('mountain-pass-ambush'), { cell: 4 });
  assert.equal(data.format, SCENARIO_FORMAT);
  assert.equal(data.export, 'sentinel.terrain-export/1');
  assert.equal(data.grid.heights.length, data.grid.nx * data.grid.ny);
  assert.equal(data.grid.kinds.length, data.grid.nx * data.grid.ny);
  assert.ok(data.grid.heights.every(h => Number.isFinite(h)));
  assert.ok(data.objects.some(o => o.kind === 'barricade'));
  assert.ok(data.routes.length >= 3);
  assert.ok(Object.keys(KIND_PALETTE).every(kind => data.palette[kind]?.length === 3));
  const json = JSON.stringify(data);
  assert.ok(!/=>|function|\[object/.test(json), 'export is plain JSON');
  assert.ok(json.length < 2_000_000, 'export stays small enough to ship with a demo');
});

test('the committed Godot exports match the current layouts', () => {
  for (const template of SCENARIO_TEMPLATES) {
    const expected = JSON.parse(JSON.stringify(exportScenario(template, { cell: 4 })));
    const file = new URL(`../art/tactical-terrain-v2-demo/data/${template.id}.json`, import.meta.url);
    assert.deepEqual(JSON.parse(fs.readFileSync(file, 'utf8')), expected, `${template.id} export is stale: run node tools/sentinel-map-tool.mjs export --cell 4`);
  }
});

test('godot2d: Mountain Pass exports a 64 x 40 tile scenario the 2D project can consume', () => {
  const data = exportGodot2D(templateById('mountain-pass-ambush'));
  assert.equal(data.format, GODOT2D.format);
  assert.equal(data.grid.w, 64);
  assert.equal(data.grid.h, 40);
  assert.equal(data.grid.kinds.length, 64 * 40);
  assert.equal(data.grid.cost.length, 64 * 40);
  assert.ok(new Set(data.grid.kinds).size >= 8);
  for (const kind of ['ROAD', 'FOREST_FLOOR', 'CLIFF_FACE', 'GRASS']) assert.ok(data.grid.kinds.includes(kind), kind);
  assert.ok(data.grid.cost.every(cost => Number.isFinite(cost) && cost >= 0));
  assert.ok(data.props.every(p => ['tree_cork_oak', 'tree_pine', 'bush_heather', 'boulder_granite', 'roundhouse', 'jar'].includes(p.kind)));
  assert.ok(data.props.every(p => p.tile[0] >= 0 && p.tile[0] < 64 && p.tile[1] >= 0 && p.tile[1] < 40));
  assert.equal(data.exits.length, 2);
  assert.equal(data.objectives.length, 3);
  assert.equal(data.spawns.length, 5);
  assert.equal(data.roman_column.length, 4);
  assert.equal(data.prep_anchors.length, 8);
  assert.deepEqual(data.prep_anchors.map(a => a.kind).sort(), ['obstruction', 'obstruction', 'obstruction', 'obstruction', 'screen', 'screen', 'withdrawalMark', 'withdrawalMark']);
  assert.ok(data.presets.length >= 1 && data.presets.every(p => p.ids.length <= 3));
  assert.ok(data.road.waypoints.length >= 4);
  assert.ok(data.trails.length >= 1 && data.trails.every(run => run.length > 1), 'authored trails are exported as polylines');
  assert.ok(data.grid.elev.includes(2) && data.grid.elev.includes(1), 'high ground and valley floor are distinct');
  const highIndex = data.grid.elev.findIndex((value, index) => value === 2 && data.grid.cost[index] > 0);
  assert.ok(highIndex >= 0 && data.grid.cover[highIndex] >= 0.16 && data.grid.cost[highIndex] >= 1.12, 'ridge gives cover and costs more to cross');
  assert.ok(data.mapping.unsupported.some(s => s.startsWith('watchtower')));
  // objectives sit on walkable tiles so the battle's navigation can reach them
  for (const objective of data.objectives) {
    const index = objective.tile[1] * 64 + objective.tile[0];
    assert.ok(data.grid.cost[index] > 0, `${objective.id} is on walkable ground`);
  }
  assert.ok(JSON.stringify(data).length < 1_000_000);
});

test('oxthraca: the exploration spec validates and exports discoveries, a location and no battle force', () => {
  const spec = JSON.parse(fs.readFileSync(new URL('../experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json', import.meta.url), 'utf8'));
  const report = validateScenario(spec);
  assert.equal(report.ok, true, report.errors.map(e => `${e.code} ${e.message}`).join(' | '));
  assert.equal(report.warnings.length, 0, report.warnings.map(w => w.message).join(' | '));
  assert.equal(spec.discoveries.length, 10);
  assert.equal(new Set(spec.discoveries.map(d => d.id)).size, 10);
  assert.ok(spec.discoveries.every(d => spec.objects.some(o => o.id === d.object_id)), 'every discovery names an authored object');
  assert.equal(spec.exploration.location.id, 'oxthraca');

  const data = exportGodot2D(spec);
  assert.equal(data.battle.type, 'exploration');
  assert.equal(data.roman_column.length, 0);
  assert.equal(data.prep_anchors.length, 0);
  assert.equal(data.discoveries.length, 10);
  assert.equal(data.exits.length, 3);
  assert.equal(data.exploration.location.id, 'oxthraca');
  assert.equal(data.exploration.spawn_tile.length, 2);
  assert.ok(data.props.some(p => p.kind === 'ruin_hut'));
  assert.ok(data.props.some(p => p.kind === 'ruin_footing'));
  assert.ok(data.props.some(p => p.kind === 'ruin_wall' && Number.isFinite(p.rot)));
  const committed = new URL('../experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.json', import.meta.url);
  assert.deepEqual(JSON.parse(fs.readFileSync(committed, 'utf8')), JSON.parse(JSON.stringify(data)), 'stale export: run node tools/sentinel-map-tool.mjs godot2d --in experiments/godot-sentinel-2d/data/scenarios/oxthraca-ruins.spec.json');
});

test('the committed Godot 2D scenario matches the current Mountain Pass layout', () => {
  const expected = JSON.parse(JSON.stringify(exportGodot2D(templateById('mountain-pass-ambush'))));
  const file = new URL('../experiments/godot-sentinel-2d/data/scenarios/mountain-pass-ambush.json', import.meta.url);
  assert.deepEqual(JSON.parse(fs.readFileSync(file, 'utf8')), expected, 'stale export: run node tools/sentinel-map-tool.mjs godot2d');
});

test('serialising a scenario keeps the format and reloads to the same terrain', () => {
  const template = templateById('abandoned-settlement');
  const json = serializeScenario(template);
  const reloaded = JSON.parse(json);
  assert.equal(reloadScenarioHash(reloaded), scenarioHash(compileScenario(template)));
});
const reloadScenarioHash = spec => scenarioHash(compileScenario(spec));
