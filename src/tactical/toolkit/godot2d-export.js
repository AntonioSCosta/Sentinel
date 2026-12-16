// Godot 2D scenario export (compatibility branch). Turns a `sentinel.scenario/1` spec into the tile grid, props, exits
// and preparation anchors that the active Godot 2D tactical project already consumes (EaglesRoadMap, Nav2D,
// G4Planner2D, MapRenderer2D, BattleSim2D). Data only: this module invents no renderer, combat or campaign rules.
//
// The Godot battle is a 64 × 40 tile map at 16 px per tile. The scenario is a larger field in metres, so the export
// resamples it: terrain by majority of nine samples per tile, roads and trails by stamping their polylines.
import { compileScenario } from './scenario-format.js';
import { len } from '../terrain.js';

export const GODOT2D = Object.freeze({
  format: 'sentinel.godot2d.scenario/1',
  export: 'sentinel.godot2d.export/1',
  w: 64,
  h: 40,
  tilePx: 16,
});

/** Scenario ground kind -> Godot tile kind. */
export const GODOT_TILE_OF = Object.freeze({
  prado: 'GRASS', seco: 'MEADOW', urze: 'HEATHER', souto: 'FOREST_FLOOR', sobreiral: 'FOREST_FLOOR',
  granito: 'CRAG', agua: 'WATER', vau: 'FORD', estrada: 'ROAD', trilho: 'GOAT_TRAIL', socalco: 'HIGH_GRASS', clareira: 'MEADOW',
});

/** Movement cost and cover per Godot tile, following the existing Eagles' Road values. */
const TILE_RULES = Object.freeze({
  GRASS: { cost: 1.0, cover: 0.0, elev: 1 },
  MEADOW: { cost: 1.05, cover: 0.05, elev: 1 },
  HEATHER: { cost: 1.08, cover: 0.18, elev: 1 },
  FOREST_FLOOR: { cost: 1.15, cover: 0.78, elev: 1 },
  HIGH_GRASS: { cost: 1.08, cover: 0.08, elev: 2 },
  ROAD: { cost: 0.85, cover: 0.0, elev: 1 },
  ROAD_COBBLE: { cost: 0.85, cover: 0.0, elev: 1 },
  GOAT_TRAIL: { cost: 0.92, cover: 0.1, elev: 1 },
  FORD: { cost: 1.65, cover: 0.0, elev: 0 },
  BRIDGE: { cost: 0.9, cover: 0.0, elev: 1 },
  STAIRS: { cost: 1.25, cover: 0.0, elev: 1 },
  WATER: { cost: 0.0, cover: 0.0, elev: 0 },
  CLIFF_TOP: { cost: 1.15, cover: 0.1, elev: 2 },
  CLIFF_FACE: { cost: 0.0, cover: 0.0, elev: 1 },
  CLIFF_BASE: { cost: 1.1, cover: 0.08, elev: 1 },
  CRAG: { cost: 0.0, cover: 0.0, elev: 1 },
});

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const hash01 = (x, y, s) => {
  let h = (Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(s | 0, 1274126177)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177); h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
};
const px = (x, y, w, h, tilePx) => [Math.round(x / w * GODOT2D.w * tilePx * 10) / 10, Math.round(y / h * GODOT2D.h * tilePx * 10) / 10];

function pointAlong(pts, t) {
  const total = pts.slice(1).reduce((sum, p, i) => sum + len(p.x - pts[i].x, p.y - pts[i].y), 0);
  let target = clamp(t, 0, 1) * total, acc = 0;
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i], seg = len(b.x - a.x, b.y - a.y);
    if (acc + seg >= target || i === pts.length - 1) {
      const u = seg ? (target - acc) / seg : 0;
      return { x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u };
    }
    acc += seg;
  }
  return { ...pts[0] };
}
/**
 * Export one scenario for the Godot 2D project.
 * `spec` is a `sentinel.scenario/1` object. Returns plain JSON: grid, props, road, exits, preparation anchors,
 * objectives, spawns, Roman column and battle settings.
 */
// Start points moved by the Godot side after playtests (Hybrid Combat V3, HYBRID_V3_HANDOFF.md): a band that started
// beside a Roman maniple died in the first tenth of a second. Pixel positions in the Godot export; the authored
// scenario keeps its own, and the export records where each point came from (snapped_from).
const GODOT2D_START_FIXES = {
  'mountain-pass-ambush': {
    spawns: { boars: [552, 400], bears: [558.5, 248], slingers: [472, 376] },
    anchors: { 'mountain-pass-ambush.barricade.west-verge': [465.5, 304] },
  },
};

export function exportGodot2D(spec, { tilePx = GODOT2D.tilePx } = {}) {
  const compiled = compileScenario(spec);
  const { map } = compiled;
  const isExploration = Boolean(spec.exploration);
  const { w: mw, h: mh } = spec.size;
  const n = GODOT2D.w * GODOT2D.h;
  const kinds = new Array(n), elev = new Array(n), cost = new Array(n), cover = new Array(n), sourceKinds = new Array(n), heights = new Array(n);
  const tile = (tx, ty) => clamp(ty, 0, GODOT2D.h - 1) * GODOT2D.w + clamp(tx, 0, GODOT2D.w - 1);

  for (let ty = 0; ty < GODOT2D.h; ty++) for (let tx = 0; tx < GODOT2D.w; tx++) {
    const votes = {};
    let centre = null;
    for (const ox of [-0.3, 0, 0.3]) for (const oy of [-0.3, 0, 0.3]) {
      const x = (tx + 0.5 + ox) / GODOT2D.w * mw, y = (ty + 0.5 + oy) / GODOT2D.h * mh;
      const kind = map.kindNameAt(x, y);
      if (ox === 0 && oy === 0) centre = kind;
      votes[kind] = (votes[kind] ?? 0) + 1;
    }
    let best = centre, bestVotes = -1;
    for (const [kind, count] of Object.entries(votes)) if (count > bestVotes) { best = kind; bestVotes = count; }
    // Thin 9 m walls can lose a majority vote. Three rock samples out of nine keep a wall continuous.
    if ((votes.granito ?? 0) >= 3) best = 'granito';
    const height = map.heightAt((tx + 0.5) / GODOT2D.w * mw, (ty + 0.5) / GODOT2D.h * mh);
    const tileKind = GODOT_TILE_OF[best] ?? 'GRASS';
    const rules = TILE_RULES[tileKind];
    kinds[tile(tx, ty)] = tileKind;
    sourceKinds[tile(tx, ty)] = best;
    cost[tile(tx, ty)] = rules.cost;
    cover[tile(tx, ty)] = best === 'sobreiral' ? 0.55 : best === 'souto' ? 0.78 : rules.cover;
    heights[tile(tx, ty)] = height;
  }

  // Elevation: water is 0; passable ground above the upper height band is ridge (2). Ridge gives more cover and
  // costs more to cross, so high ground matters without a new combat rule.
  const highSample = (spec.elevationHigh ?? 10);
  const passableHeights = [];
  for (let i = 0; i < n; i++) if (cost[i] > 0) passableHeights.push(heights[i]);
  passableHeights.sort((a, b) => a - b);
  const highThreshold = Number.isFinite(spec.elevationHigh) && spec.elevationHigh !== undefined
    ? highSample
    : passableHeights.length ? passableHeights[Math.floor(passableHeights.length * 0.78)] : highSample;
  for (let i = 0; i < n; i++) {
    if (kinds[i] === 'WATER' || kinds[i] === 'FORD') { elev[i] = 0; continue; }
    const high = heights[i] >= highThreshold;
    elev[i] = high ? 2 : 1;
    if (high && cost[i] > 0 && !['ROAD', 'GOAT_TRAIL', 'BRIDGE'].includes(kinds[i])) {
      cost[i] = Math.max(cost[i], 1.12);
      cover[i] = Math.max(cover[i], 0.16);
    }
  }

  const setTile = (tx, ty, kind, source) => {
    if (tx < 0 || ty < 0 || tx >= GODOT2D.w || ty >= GODOT2D.h) return;
    const i = tile(tx, ty);
    if (kinds[i] === 'CLIFF_FACE') return;
    const rules = TILE_RULES[kind];
    kinds[i] = kind; sourceKinds[i] = source; cost[i] = rules.cost; cover[i] = rules.cover; elev[i] = rules.elev;
  };
  const stamp = (pts, kind, source) => {
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1], b = pts[i], steps = Math.max(1, Math.ceil(len(b.x - a.x, b.y - a.y) / (Math.min(mw / GODOT2D.w, mh / GODOT2D.h) * 0.4)));
      for (let s = 0; s <= steps; s++) {
        const t = s / steps, x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t;
        setTile(Math.floor(x / mw * GODOT2D.w), Math.floor(y / mh * GODOT2D.h), kind, source);
      }
    }
  };
  const T = spec.terrain ?? {};
  for (const road of T.roads ?? []) stamp(road.pts, 'ROAD', 'estrada');
  for (const path of T.paths ?? []) stamp(path.pts, 'GOAT_TRAIL', 'trilho');
  if (isExploration && spec.exploration?.plaza) {
    const plaza = spec.exploration.plaza, centre = plaza.at ?? { x: mw / 2, y: mh / 2 }, radius = plaza.radius_m ?? 10;
    for (let ty = 0; ty < GODOT2D.h; ty++) for (let tx = 0; tx < GODOT2D.w; tx++) {
      const x = (tx + 0.5) / GODOT2D.w * mw, y = (ty + 0.5) / GODOT2D.h * mh;
      if (Math.hypot(x - centre.x, y - centre.y) <= radius) setTile(tx, ty, 'ROAD', 'estrada');
    }
  }

  // Object footprints are CRAG in the baked map. Keep them out of the cliff-band pass and the boulder scatter.
  const objectTiles = new Set();
  for (const object of compiled.objects) {
    if (!object.blocksMovement) continue;
    const cx = object.at.x / mw * GODOT2D.w, cy = object.at.y / mh * GODOT2D.h, rr = object.radius / mw * GODOT2D.w;
    for (let ty = Math.floor(cy - rr); ty <= Math.ceil(cy + rr); ty++) for (let tx = Math.floor(cx - rr); tx <= Math.ceil(cx + rr); tx++) {
      if (Math.hypot(tx + 0.5 - cx, ty + 0.5 - cy) <= rr) objectTiles.add(tile(tx, ty));
    }
  }

  // Rock walls: connected components of impassable crag. A long band with open ground below becomes one
  // continuous cliff (top, face, base); round crag clusters stay boulders. This keeps walls joined instead of
  // turning each column into a separate rock lump.
  const adapted = new Set();
  const visited = new Set();
  const isCrag = i => kinds[i] === 'CRAG' && cost[i] === 0;
  for (let ty = 0; ty < GODOT2D.h; ty++) for (let tx = 0; tx < GODOT2D.w; tx++) {
    const seed = tile(tx, ty);
    if (!isCrag(seed) || visited.has(seed)) continue;
    const cells = [], stack = [seed];
    visited.add(seed);
    while (stack.length) {
      const i = stack.pop();
      cells.push(i);
      const x = i % GODOT2D.w, y = Math.floor(i / GODOT2D.w);
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= GODOT2D.w || ny >= GODOT2D.h) continue;
        const ni = tile(nx, ny);
        if (!visited.has(ni) && isCrag(ni)) { visited.add(ni); stack.push(ni); }
      }
    }
    if (isExploration && cells.some(i => objectTiles.has(i))) continue;
    const xs = cells.map(i => i % GODOT2D.w), ys = cells.map(i => Math.floor(i / GODOT2D.w));
    const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys), maxY = Math.max(...ys);
    const width = maxX - minX + 1, height = maxY - minY + 1;
    let bottomOpen = 0;
    for (let x = minX; x <= maxX; x++) {
      let bottom = -1;
      for (const i of cells) if (i % GODOT2D.w === x && Math.floor(i / GODOT2D.w) > bottom) bottom = Math.floor(i / GODOT2D.w);
      if (bottom >= 0 && bottom + 1 < GODOT2D.h && cost[tile(x, bottom + 1)] > 0) bottomOpen++;
    }
    const wall = width >= 3 && height >= 2 && bottomOpen >= Math.max(1, Math.ceil(width * 0.45));
    if (!wall) continue;
    const columns = new Map();
    for (const i of cells) {
      const x = i % GODOT2D.w;
      if (!columns.has(x)) columns.set(x, []);
      columns.get(x).push(Math.floor(i / GODOT2D.w));
    }
    for (const col of columns.values()) col.sort((a, b) => a - b);
    // One band per wall: the dominant top and bottom rows. Equal bands on every column let the renderer join
    // them into a continuous wall instead of a row of 16 px rock slabs.
    const mode = values => {
      const counts = {};
      for (const value of values) counts[value] = (counts[value] ?? 0) + 1;
      return Number(Object.entries(counts).sort((a, b) => b[1] - a[1])[0][0]);
    };
    const top = mode([...columns.values()].map(col => col[0]));
    const bottom = mode([...columns.values()].map(col => col[col.length - 1]));
    if (bottom - top < 1) continue;
    for (let x = minX; x <= maxX; x++) {
      if (!columns.has(x)) continue;
      let crossed = false;
      for (let y = top; y <= bottom; y++) {
        if (['ROAD', 'GOAT_TRAIL', 'FORD', 'WATER', 'BRIDGE'].includes(kinds[tile(x, y)])) { crossed = true; break; }
      }
      if (crossed) continue;
      for (let y = top; y <= bottom; y++) {
        setTile(x, y, 'CLIFF_FACE', 'granito');
        adapted.add(tile(x, y));
      }
    }
  }

  // --- props (existing art ids only) ---
  let props = [];
  const addProp = (kind, tx, ty, canopy = false) => props.push({ kind, tile: [tx, ty], px: [(tx + 0.5) * tilePx, (ty + 0.5) * tilePx], canopy });
  let boulders = 0;
  for (let ty = 0; ty < GODOT2D.h; ty++) for (let tx = 0; tx < GODOT2D.w; tx++) {
    const i = tile(tx, ty), kind = kinds[i], h = hash01(tx, ty, 147);
    if (kind === 'FOREST_FLOOR') {
      const density = sourceKinds[i] === 'souto' ? 0.64 : 0.45;
      if (h < density) addProp(h < density * 0.55 ? 'tree_cork_oak' : 'tree_pine', tx, ty, true);
    } else if (kind === 'HEATHER' && h < 0.2) addProp('bush_heather', tx, ty);
    else if (kind === 'GRASS' && h < 0.012) addProp('bush_heather', tx, ty);
    else if (kind === 'MEADOW' && h < 0.008) addProp('tree_pine', tx, ty, true);
    else if (kind === 'CRAG' && !adapted.has(i) && !(isExploration && objectTiles.has(i)) && boulders < 90) {
      const open = cost[tile(tx + 1, ty)] > 0 || cost[tile(tx - 1, ty)] > 0 || cost[tile(tx, ty + 1)] > 0 || cost[tile(tx, ty - 1)] > 0;
      if (open && h < 0.5) { addProp('boulder_granite', tx, ty); boulders++; }
    }
  }
  for (const object of compiled.objects) {
    const tx = clamp(Math.floor(object.at.x / mw * GODOT2D.w), 0, GODOT2D.w - 1);
    const ty = clamp(Math.floor(object.at.y / mh * GODOT2D.h), 0, GODOT2D.h - 1);
    const prop = (kind, extra = {}) => ({ kind, tile: [tx, ty], px: [(tx + 0.5) * tilePx, (ty + 0.5) * tilePx], canopy: false, ...extra });
    if (isExploration) {
      // Provisional ruin silhouettes use existing Vau textures. Astra replaces them with the final ruin set.
      if (object.kind === 'roundhouse') props.push(prop(object.meta?.condition === 'standing' ? 'ruin_hut' : 'ruin_footing'));
      else if (object.kind === 'watchtower') props.push(prop('ruin_tower'));
      else if (object.kind === 'barricade') props.push(prop('ruin_wall', { rot: object.rotation ?? 0 }));
      else if (object.kind === 'gate') props.push(prop('ruin_gate', { rot: object.rotation ?? 0 }));
      else if (object.kind === 'campfire') props.push(prop('ruin_hearth'));
      else if (object.kind === 'concealment') props.push(prop('bush_heather'));
      else if (object.kind === 'supply-depot' || object.kind === 'abandoned-equipment') props.push(prop('jar'));
    } else if (object.kind === 'roundhouse') props.push(prop('roundhouse'));
    else if (object.kind === 'abandoned-equipment') props.push(prop('jar'));
  }

  const roadMetres = T.roads?.[0]?.pts ?? [];
  const roadWaypoints = roadMetres.map(p => px(p.x, p.y, mw, mh, tilePx));
  const trails = (T.paths ?? []).map(path => path.pts.map(p => px(p.x, p.y, mw, mh, tilePx))).filter(run => run.length > 1);

  const exits = compiled.extractions.map(exit => {
    const [cx, cy] = px(exit.at.x, exit.at.y, mw, mh, tilePx);
    const halfW = 3.5 * tilePx, halfH = 3 * tilePx;
    const x = clamp(cx - halfW, 0, GODOT2D.w * tilePx - halfW * 2), y = clamp(cy - halfH, 0, GODOT2D.h * tilePx - halfH * 2);
    return { id: exit.id, name: exit.id.replace(/-/g, ' '), rect: [x, y, halfW * 2, halfH * 2], center: [cx, cy] };
  });
  const openTile = (tx, ty) => tx >= 0 && ty >= 0 && tx < GODOT2D.w && ty < GODOT2D.h && cost[tile(tx, ty)] > 0;
  const nearestOpenTile = (tx, ty) => {
    if (openTile(tx, ty)) return { tx, ty };
    for (let r = 1; r <= 8; r++) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
      if (Math.max(Math.abs(dx), Math.abs(dy)) === r && openTile(tx + dx, ty + dy)) return { tx: tx + dx, ty: ty + dy };
    }
    return { tx, ty };
  };
  const objectives = compiled.objectives.map(objective => {
    const rawTile = [Math.floor(objective.at.x / mw * GODOT2D.w), Math.floor(objective.at.y / mh * GODOT2D.h)];
    const snapped = nearestOpenTile(rawTile[0], rawTile[1]);
    const moved = snapped.tx !== rawTile[0] || snapped.ty !== rawTile[1];
    return {
      id: objective.id, kind: objective.kind, label: objective.label,
      px: [(snapped.tx + 0.5) * tilePx, (snapped.ty + 0.5) * tilePx],
      tile: [snapped.tx, snapped.ty],
      ...(moved ? { snapped_from: rawTile } : {}),
    };
  });

  // Discoveries are metadata with stable ids. Nothing here awards them; a local scene or the campaign does that.
  const discoveries = (spec.discoveries ?? []).map(discovery => {
    const rawTile = [Math.floor(discovery.at.x / mw * GODOT2D.w), Math.floor(discovery.at.y / mh * GODOT2D.h)];
    const snapped = nearestOpenTile(rawTile[0], rawTile[1]);
    const moved = snapped.tx !== rawTile[0] || snapped.ty !== rawTile[1];
    return {
      id: discovery.id, kind: discovery.kind ?? 'trace', label: discovery.label ?? discovery.id,
      object_id: discovery.object_id ?? null, find: discovery.find ?? null, note: discovery.note ?? '',
      px: [(snapped.tx + 0.5) * tilePx, (snapped.ty + 0.5) * tilePx],
      tile: [snapped.tx, snapped.ty],
      ...(moved ? { snapped_from: rawTile } : {}),
    };
  });

  const exploration = spec.exploration ? (() => {
    const spawnAt = spec.exploration.spawn_at ?? spec.spawns?.[0]?.at ?? { x: mw / 2, y: mh * 0.85 };
    const focusAt = spec.exploration.camera_focus ?? { x: mw / 2, y: mh / 2 };
    const spawnTile = [clamp(Math.floor(spawnAt.x / mw * GODOT2D.w), 0, GODOT2D.w - 1), clamp(Math.floor(spawnAt.y / mh * GODOT2D.h), 0, GODOT2D.h - 1)];
    return {
      location: spec.exploration.location ?? { id: compiled.spec.id, kind: 'ruin' },
      spawn: [(spawnTile[0] + 0.5) * tilePx, (spawnTile[1] + 0.5) * tilePx],
      spawn_tile: spawnTile,
      camera_focus: px(focusAt.x, focusAt.y, mw, mh, tilePx),
      camera_zoom: spec.exploration.camera_zoom ?? 1.8,
      direct_control: spec.exploration.direct_control ?? 'pending',
      notes: spec.exploration.notes ?? '',
    };
  })() : null;

  // --- preparation anchors: objects the Godot G4 planner already understands ---
  const anchors = [], unsupported = [];
  for (const object of compiled.objects) {
    const pos = px(object.at.x, object.at.y, mw, mh, tilePx);
    let anchor = null;
    if (object.kind === 'barricade') anchor = { kind: 'obstruction', cost: 3, radius: 34, effect: { stall_s: 14, speed_factor: 0.5 }, desc: 'Blocks carts and slows the column.' };
    else if (object.kind === 'trap-site') anchor = { kind: 'obstruction', cost: 2, radius: 26, effect: { stall_s: 8, speed_factor: 0.65 }, desc: 'A prepared trap line on the approach.' };
    else if (object.kind === 'concealment') anchor = { kind: 'screen', cost: 1, radius: 52, effect: { sight_factor: 0.45 }, desc: 'Conceals the band from the road.' };
    else if (object.kind === 'extraction-point') {
      const nearest = exits.reduce((best, exit) => (len(exit.center[0] - pos[0], exit.center[1] - pos[1]) < len(best.center[0] - pos[0], best.center[1] - pos[1]) ? exit : best), exits[0]);
      anchor = { kind: 'withdrawalMark', cost: 2, radius: 58, lane_end: nearest?.center ?? pos, effect: { speed_factor: 1.35 }, desc: 'Marked escape lane.' };
    } else if (!['rock-formation'].includes(object.kind)) unsupported.push(object.kind);
    if (anchor) anchors.push({ id: object.id, name: object.label, pos, ...anchor });
  }
  const fixes = GODOT2D_START_FIXES[compiled.spec.id] ?? {};
  for (const anchor of anchors) {
    const at = fixes.anchors?.[anchor.id];
    if (at) Object.assign(anchor, { pos: at, snapped_from: anchor.pos });
  }
  const byKind = kind => anchors.filter(a => a.kind === kind).map(a => a.id);
  const presets = [
    { name: 'Road Block', ids: [...byKind('obstruction').slice(0, 2)] },
    { name: 'Hidden Line', ids: [...byKind('screen').slice(0, 1), ...byKind('obstruction').slice(0, 1)] },
    { name: 'Break Contact', ids: [...byKind('screen').slice(0, 1), ...byKind('withdrawalMark').slice(0, 1)] },
  ].filter(preset => preset.ids.length >= 2).map(preset => ({ ...preset, ids: preset.ids.slice(0, 3) }));

  const spawns = compiled.spawns.map((spawn, index) => {
    const roles = [];
    for (let i = 0; i < spawn.men; i++) roles.push(spawn.role === 'fundeiro' ? 'fundeiro' : index === 0 && i === 0 ? 'viriato' : 'espadeiro');
    return { id: index + 1, name: spawn.id, role_label: spawn.role === 'fundeiro' ? 'Slingers' : index === 0 ? 'Viriato & Blades' : 'Spearmen', roles, px: px(spawn.at.x, spawn.at.y, mw, mh, tilePx), heading: 0.0 };
  }).slice(0, 5);
  for (const spawn of spawns) {
    const at = fixes.spawns?.[spawn.name];
    if (at) Object.assign(spawn, { px: at, snapped_from: spawn.px });
  }
  const fractions = [0.95, 0.86, 0.78, 0.70];
  const romanColumn = fractions.map((fraction, index) => {
    const point = roadMetres.length ? pointAlong(roadMetres, fraction) : { x: mw * 0.9, y: mh * 0.5 };
    const scouts = index === 0 || index === 2;
    const roles = [];
    for (let i = 0; i < (scouts ? 4 : 8); i++) roles.push(scouts ? 'velite' : 'legionario');
    return { id: 101 + index, name: ['Vanguard Scouts', 'First Maniple', 'Skirmish Screen', 'Rearguard Maniple'][index], roles, px: px(point.x, point.y, mw, mh, tilePx), scout: scouts, officer: !scouts, ai: 'raider' };
  });

  // Keep small clearings at spawn points, preparation sites, objectives and exits, and keep the road corridor open,
  // so soldiers are not drawn under a canopy. The trees around them still give cover.
  const clearings = [
    ...compiled.spawns.map(spawn => px(spawn.at.x, spawn.at.y, mw, mh, tilePx)),
    ...anchors.map(anchor => anchor.pos),
    ...objectives.map(objective => objective.px),
    ...exits.map(exit => exit.center),
    ...discoveries.map(discovery => discovery.px),
    ...(isExploration ? trails.flat() : []),
    ...(isExploration ? compiled.objects.map(object => px(object.at.x, object.at.y, mw, mh, tilePx)) : []),
    ...(isExploration ? compiled.objects.filter(object => ['watchtower', 'gate'].includes(object.kind)).flatMap(object => {
      const p = px(object.at.x, object.at.y, mw, mh, tilePx);
      const radii = object.kind === 'watchtower' ? [40, 80, 120] : [30, 60];
      return radii.flatMap(radius => Array.from({ length: 16 }, (_, i) => [p[0] + Math.cos(Math.PI * 2 * i / 16) * radius, p[1] + Math.sin(Math.PI * 2 * i / 16) * radius]));
    }) : []),
    ...(exploration ? [exploration.camera_focus, ...[[72, 10], [110, 14], [148, 18]].flatMap(([radius, count]) => Array.from({ length: count }, (_, i) => [
      exploration.camera_focus[0] + Math.cos(Math.PI * 2 * i / count) * radius,
      exploration.camera_focus[1] + Math.sin(Math.PI * 2 * i / count) * radius,
    ]))] : []),
  ];
  const roadSamples = [];
  for (let i = 1; i < roadMetres.length; i++) {
    const a = roadMetres[i - 1], b = roadMetres[i];
    const steps = Math.max(1, Math.ceil(len(b.x - a.x, b.y - a.y) / 16));
    for (let s = 0; s <= steps; s++) roadSamples.push(px(a.x + (b.x - a.x) * s / steps, a.y + (b.y - a.y) * s / steps, mw, mh, tilePx));
  }
  props = props.filter(p => {
    if (!p.canopy) return true;
    if (clearings.some(q => len(q[0] - p.px[0], q[1] - p.px[1]) < 40)) return false;
    return !roadSamples.some(q => len(q[0] - p.px[0], q[1] - p.px[1]) < 30);
  });

  const focus = objectives.find(o => o.kind === 'hold') ?? objectives[0];
  const battle = isExploration ? {
    id: compiled.spec.id,
    type: 'exploration',
    title: compiled.spec.title,
    subtitle: 'An abandoned settlement. No column, no battle. Read what remains.',
    briefing: compiled.spec.notes,
    camera_focus: exploration?.camera_focus ?? focus?.px ?? [GODOT2D.w * tilePx * 0.5, GODOT2D.h * tilePx * 0.5],
    camera_zoom: exploration?.camera_zoom ?? 1.8,
    prep_min_x: 0.0,
    allow_extract_victory: false,
    time_limit_s: 0.0,
    relief_eta_s: 0.0,
  } : {
    id: compiled.spec.id,
    type: 'ambush',
    title: compiled.spec.title,
    subtitle: 'A Roman column enters the pass. Break it from cover, then leave by the high track.',
    briefing: compiled.spec.notes,
    camera_focus: focus?.px ?? [GODOT2D.w * tilePx * 0.5, GODOT2D.h * tilePx * 0.5],
    camera_zoom: 2.0,
    prep_min_x: 0.0,
    allow_extract_victory: true,
    time_limit_s: 240.0,
    relief_eta_s: 0.0,
  };

  return {
    format: GODOT2D.format,
    export: GODOT2D.export,
    id: compiled.spec.id,
    title: compiled.spec.title,
    seed: compiled.spec.seed,
    source: { scenario_format: compiled.spec.format, size_m: spec.size },
    tile_px: tilePx,
    grid: { w: GODOT2D.w, h: GODOT2D.h, kinds, elev, cost, cover },
    props,
    road: { waypoints: roadWaypoints },
    trails,
    exits,
    prep_anchors: isExploration ? [] : anchors,
    presets: isExploration ? [] : presets,
    objectives,
    spawns,
    roman_column: isExploration ? [] : romanColumn,
    battle,
    ...(discoveries.length || exploration ? { discoveries, exploration } : {}),
    metadata: compiled.metadata,
    mapping: {
      metres_per_tile: [Math.round(mw / GODOT2D.w * 100) / 100, Math.round(mh / GODOT2D.h * 100) / 100],
      tiles: GODOT_TILE_OF,
      adapted: ['rock bands with open ground to the south become CLIFF_TOP / CLIFF_FACE / CLIFF_BASE', 'roads and trails are stamped after sampling', 'other rock stays CRAG with boulder props'],
      unsupported: [...new Set(unsupported)].map(kind => `${kind}: no Godot 2D interactive counterpart; exported as metadata or prop only`),
      objectives: 'metadata only: the Godot battle has no objective runtime; markers on rock are snapped to the nearest open tile',
      ...(exploration ? {
        exploration: 'location, spawn, camera and stable discovery ids; no exploration runtime is added',
        discoveries: 'persistent metadata; find indexes match the location visit finds, nothing is awarded here',
        ruin_props: 'provisional silhouettes reuse granite, logs, bluff, hut and jar textures; final ruin art is pending',
      } : {}),
    },
  };
}
