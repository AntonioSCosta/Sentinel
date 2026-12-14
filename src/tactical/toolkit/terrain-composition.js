// Tactical terrain composition tools (SENTINEL — tactical terrain & scenario toolkit v2).
// Builds a terrain definition for `terrain.js` from plain JSON data: ridges, variable-width rivers with curved banks
// and fords, organic cliffs, mountain paths, forest density variation, rocky scatter, terraces and object pads.
// Pure: no DOM, no Three.js, no wall-clock time. The same data always gives the same grid, and the height maths uses
// only exact IEEE operations (+ − × ÷, sqrt, floor) so a browser, Node and the Godot export agree.
import { bakeMap, fbm, noise, smooth, lineDist, len, bump, pointAlong, lineLength, inPoly } from '../terrain.js';

/** Integer hash in [0, 1). Used only for deterministic scatter, never for gameplay draws. */
function hash01(a, b, c = 0) {
  let h = (Math.imul(a | 0, 374761393) + Math.imul(b | 0, 668265263) + Math.imul(c | 0, 1274126177)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177); h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}
const clamp01 = v => Math.max(0, Math.min(1, v));
const round1 = v => Math.round(v * 10) / 10;

/** A polyline resampled every `step` metres: stable vertex count for banks and cliff outlines. */
export function resampleLine(pts, step = 4) {
  const total = lineLength(pts), n = Math.max(1, Math.ceil(total / step));
  return Array.from({ length: n + 1 }, (_, i) => {
    const p = pointAlong(pts, (i / n) * total);
    return { x: p.x, y: p.y };
  });
}

/** A copy of `pts` moved sideways by `offset` metres (positive = left of the walking direction). */
export function offsetPolyline(pts, offset) {
  return pts.map((p, i) => {
    const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
    const dx = b.x - a.x, dy = b.y - a.y, l = len(dx, dy) || 1;
    return { x: p.x - (dy / l) * offset, y: p.y + (dx / l) * offset };
  });
}

/** Left and right bank lines of a river, with the width that belongs to each metre along it. */
export function riverBanks(pts, widthAt, step = 6) {
  const line = resampleLine(pts, step), total = lineLength(pts);
  const left = [], right = [];
  for (let i = 0; i < line.length; i++) {
    const p = line[i], b = line[Math.min(line.length - 1, i + 1)], a = line[Math.max(0, i - 1)];
    const dx = b.x - a.x, dy = b.y - a.y, l = len(dx, dy) || 1;
    const half = widthAt((i / (line.length - 1)) * total) / 2;
    left.push({ x: round1(p.x - (dy / l) * half), y: round1(p.y + (dx / l) * half) });
    right.push({ x: round1(p.x + (dy / l) * half), y: round1(p.y - (dx / l) * half) });
  }
  return { left, right };
}

/** A band around a polyline whose two edges wander by ±`jag`: organic cliff and rock-wall outlines. */
export function organicRibbon(pts, { width = 8, jag = 2.5, step = 4, seed = 1 } = {}) {
  const line = resampleLine(pts, step), outer = [], inner = [];
  for (let i = 0; i < line.length; i++) {
    const p = line[i], b = line[Math.min(line.length - 1, i + 1)], a = line[Math.max(0, i - 1)];
    const dx = b.x - a.x, dy = b.y - a.y, l = len(dx, dy) || 1;
    const left = width / 2 + jag * (noise(i * step / 9, 1.7, seed) - 0.5) * 2;
    const right = width / 2 + jag * (noise(i * step / 9, 8.3, seed) - 0.5) * 2;
    outer.push({ x: p.x - (dy / l) * left, y: p.y + (dx / l) * left });
    inner.push({ x: p.x - (dy / l) * -right, y: p.y + (dx / l) * -right });
  }
  return [...outer, ...inner.reverse()];
}

/** Deterministic scatter inside a circle or polygon area, keeping clear of `avoid` and of each other. */
export function scatter(area, { count = 8, radius = [2, 5], seed = 1, spacing = 2, avoid = null } = {}) {
  const inside = (x, y) => area.circle ? len(x - area.circle.x, y - area.circle.y) <= area.circle.r : inPoly(x, y, area.poly);
  const bbox = area.circle
    ? { x0: area.circle.x - area.circle.r, x1: area.circle.x + area.circle.r, y0: area.circle.y - area.circle.r, y1: area.circle.y + area.circle.r }
    : { x0: Math.min(...area.poly.map(p => p.x)), x1: Math.max(...area.poly.map(p => p.x)), y0: Math.min(...area.poly.map(p => p.y)), y1: Math.max(...area.poly.map(p => p.y)) };
  const out = [];
  for (let i = 0; i < count * 50 && out.length < count; i++) {
    const x = bbox.x0 + (bbox.x1 - bbox.x0) * hash01(i, seed, 1);
    const y = bbox.y0 + (bbox.y1 - bbox.y0) * hash01(i, seed, 2);
    const r = radius[0] + (radius[1] - radius[0]) * hash01(i, seed, 3);
    if (!inside(x, y) || (avoid && avoid(x, y, r))) continue;
    if (out.some(o => len(o.x - x, o.y - y) < o.r + r + spacing)) continue;
    out.push({ x: round1(x), y: round1(y), r: round1(r) });
  }
  return out;
}

/** First crossing between two polylines, with the distance along each, or null. */
export function crossingOf(a, b) {
  for (let i = 1; i < a.length; i++) for (let j = 1; j < b.length; j++) {
    const p = a[i - 1], r = { x: a[i].x - p.x, y: a[i].y - p.y }, q = b[j - 1], s = { x: b[j].x - q.x, y: b[j].y - q.y };
    const den = r.x * s.y - r.y * s.x;
    if (!den) continue;
    const t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / den, u = ((q.x - p.x) * r.y - (q.y - p.y) * r.x) / den;
    if (t < 0 || t > 1 || u < 0 || u > 1) continue;
    return { x: p.x + t * r.x, y: p.y + t * r.y, alongA: lineLength([...a.slice(0, i), { x: p.x + t * r.x, y: p.y + t * r.y }]), alongB: lineLength([...b.slice(0, j), { x: q.x + u * s.x, y: q.y + u * s.y }]) };
  }
  return null;
}

const sampleProfile = (pts, sample, step, halfWindow, downstream, pins = []) => {
  const total = lineLength(pts), n = Math.ceil(total / step) + 1, raw = [];
  for (let i = 0; i < n; i++) { const p = pointAlong(pts, i * step); raw.push(sample(p.x, p.y)); }
  let sm = raw.map((_, i) => {
    let s = 0, c = 0;
    for (let k = Math.max(0, i - halfWindow); k <= Math.min(n - 1, i + halfWindow); k++) { s += raw[k]; c++; }
    return s / c;
  });
  if (downstream) for (let i = 1; i < n; i++) sm[i] = Math.min(sm[i], sm[i - 1] - 0.01);
  for (const pin of pins) for (let i = 0; i < n; i++) {
    const d = Math.abs(i * step - pin.at);
    if (d < pin.span) sm[i] += (pin.z - sm[i]) * smooth(pin.span, pin.span * 0.3, d);
  }
  return { at: a => { const f = Math.max(0, Math.min(n - 1.001, a / step)), i = Math.floor(f), u = f - i; return sm[i] * (1 - u) + sm[i + 1] * u; } };
};

/**
 * Compose a tactical map from a serialisable spec.
 * `spec` = { id, size: {w,h}, seed, cell?, margin?, terrain: { relief, rivers, roads, paths, forests, patches,
 * cliffs, rocks, terraces, base } }. `options` = { obstacles: [{ kind, circle|poly }], pads: [{ x, y, r }],
 * ground: [{ kind, poly|circle|line }] }.
 * Returns `{ def, map, meta }`: `def` goes to `bakeMap`, `map` is the baked grid, `meta` holds banks, fords and rocks.
 */
export function composeTerrain(spec, options = {}) {
  const { w, h } = spec.size;
  const seed = spec.seed ?? 1;
  const T = spec.terrain ?? {};
  const R = T.relief ?? {};
  const cell = spec.cell ?? 2;
  const margin = spec.margin ?? Math.round(Math.max(w, h) * 0.3);
  const roughness = R.roughness ?? 0.7;

  // --- raw relief: hills, ridges, cliff walls, a general slope and two noise octaves ---
  const baseHeight = (x, y) => {
    let z = R.base ?? 4;
    for (const hill of R.hills ?? []) z += (hill.height ?? 10) * bump(len(x - hill.x, y - hill.y) / (hill.r ?? 30));
    for (const ridge of R.ridges ?? []) z += (ridge.height ?? 12) * bump(lineDist(x, y, ridge.pts).d / (ridge.width ?? 20));
    for (const wall of R.walls ?? []) z += (wall.height ?? 14) * bump(lineDist(x, y, wall.pts).d / (wall.width ?? 10));
    for (const slope of R.slopes ?? []) {
      const v = slope.axis === 'y' ? y / h : x / w;
      z += (slope.drop ?? 8) * smooth(slope.from ?? 0.1, slope.to ?? 0.9, v);
    }
    z += (fbm(x / 42, y / 42, seed) - 0.5) * roughness * 8 + (noise(x / 9, y / 9, seed + 1) - 0.5) * roughness * 1.2;
    const out = len(Math.max(0, -x, x - w), Math.max(0, -y, y - h));   // diorama slopes outside the playable field
    if (out > 0) z += out * 0.25 * (1 + out * 0.01) + fbm(x / 20, y / 20, seed + 2) * out * 0.06;
    return z;
  };

  // --- rivers: smoothed, monotonic downstream level, variable width, fords ---
  const rivers = (T.rivers ?? []).map((river, i) => {
    const step = 2, total = lineLength(river.pts);
    const prof = sampleProfile(river.pts, baseHeight, step, Math.round((river.smooth ?? 26) / step / 2), river.downstream !== false);
    const widthSpec = typeof river.width === 'number' ? { start: river.width, end: river.width } : { start: river.width?.start ?? 4, end: river.width?.end ?? 6 };
    const widthAt = a => {
      const t = clamp01(a / (total || 1));
      const base = widthSpec.start + (widthSpec.end - widthSpec.start) * t;
      return river.vary === false ? base : base * (0.82 + 0.36 * noise(a / 18, 5.5, seed + i * 7));
    };
    return {
      id: river.id ?? `river-${i + 1}`, pts: river.pts, total, widthAt, levelAt: prof.at,
      bank: river.bank ?? 7, depth: river.depth ?? 1.2,
      fords: (river.fords ?? []).map((ford, k) => ({ id: ford.id ?? `${river.id ?? `river-${i + 1}`}-ford-${k + 1}`, along: ford.along, halfWidth: ford.halfWidth ?? 8, depth: ford.depth ?? 0.25 })),
      meta: { smooth: river.smooth, width: widthSpec },
    };
  });

  // --- roads: flattened profile, pinned to the water level where they cross a river (a natural ford) ---
  const roads = (T.roads ?? []).map((road, i) => {
    const total = lineLength(road.pts);
    const width = road.width ?? 5, shoulder = road.shoulder ?? 4;
    const pins = [];
    for (const river of rivers) {
      const cross = crossingOf(road.pts, river.pts);
      if (!cross) continue;
      const existing = river.fords.find(f => Math.abs(f.along - cross.alongB) < 14);
      if (!existing) river.fords.push({ id: `${river.id}-ford-${river.fords.length + 1}`, along: cross.alongB, halfWidth: Math.max(7, river.widthAt(cross.alongB) * 0.7 + 2), depth: road.fordDepth ?? 0.25, auto: true });
      pins.push({ at: cross.alongA, z: river.levelAt(cross.alongB) + (road.fordRise ?? 0.35), span: road.pinSpan ?? 22 });
    }
    return { id: road.id ?? `road-${i + 1}`, pts: road.pts, width, shoulder, total, levelAt: sampleProfile(road.pts, baseHeight, 2, Math.round((road.smooth ?? 20) / 2 / 2), false, pins).at };
  });

  // --- height: river bed and banks, road bed, terraces; object pads settle buildings on the slope ---
  const terraces = (T.terraces ?? []).map(t => ({ poly: t.poly, step: t.step ?? 1.3 }));
  const surface = (x, y) => {
    let z = baseHeight(x, y);
    for (const river of rivers) {
      const s = lineDist(x, y, river.pts), half = river.widthAt(s.along) / 2;
      if (s.d > half + river.bank) continue;
      const level = river.levelAt(s.along);
      const ford = river.fords.find(f => Math.abs(f.along - s.along) <= f.halfWidth);
      const depth = ford ? ford.depth : river.depth;
      const bed = level - depth, shelf = level + Math.min(1.1, river.bank * 0.16);
      const t = smooth(half, half + river.bank, s.d);
      z = z * t + Math.min(z, bed + (shelf - bed) * smooth(half * 0.5, half + river.bank, s.d)) * (1 - t);
    }
    for (const road of roads) {
      const s = lineDist(x, y, road.pts), half = road.width / 2;
      if (s.d > half + road.shoulder) continue;
      z += (road.levelAt(s.along) - z) * (1 - smooth(half, half + road.shoulder, s.d));
    }
    for (const t of terraces) if (inPoly(x, y, t.poly)) { const q = Math.floor(z / t.step) * t.step; z = q + smooth(0.75, 1, (z - q) / t.step) * t.step; }
    return z;
  };
  const pads = (options.pads ?? []).map(pad => {
    const samples = [[0, 0], [0.5, 0], [-0.5, 0], [0, 0.5], [0, -0.5]].map(([dx, dy]) => surface(pad.x + dx * pad.r, pad.y + dy * pad.r));
    return { ...pad, z: Math.max(...samples) + (pad.lift ?? 0.4) };
  });
  const height = (x, y) => {
    let z = surface(x, y);
    for (const pad of pads) {
      const d = len(x - pad.x, y - pad.y);
      if (d < pad.r) z += (pad.z - z) * (1 - smooth(pad.r * 0.55, pad.r, d));
    }
    return z;
  };

  // --- ground kinds: base bands, then painted regions in order (last wins) ---
  const base = (x, y) => {
    const z = baseHeight(x, y), heath = fbm(x / 22, y / 22, seed + 41), dry = fbm(x / 30, y / 30, seed + 42);
    if (z > (R.heathAbove ?? 10) && heath > 0.5) return 'urze';
    if (dry > (T.dryThreshold ?? 0.58)) return 'seco';
    return T.base ?? 'prado';
  };
  const regions = [];
  (T.forests ?? []).forEach((forest, i) => {
    const scale = forest.scale ?? 16, threshold = forest.threshold ?? 0.42;
    regions.push({ kind: forest.kind ?? 'souto', poly: forest.poly, mask: (x, y) => fbm(x / scale, y / scale, seed + 21 + i) > threshold });
  });
  for (const patch of T.patches ?? []) {
    const mask = patch.density ? (x, y) => fbm(x / (patch.scale ?? 20), y / (patch.scale ?? 20), seed + (patch.noise ?? 61)) > patch.density : patch.mask;
    regions.push({ kind: patch.kind, poly: patch.poly, circle: patch.circle, line: patch.line, mask });
  }
  for (const t of terraces) regions.push({ kind: 'socalco', poly: t.poly });
  (T.cliffs ?? []).forEach((cliff, i) => {
    regions.push({ kind: 'granito', poly: organicRibbon(cliff.pts, { width: cliff.width ?? 8, jag: cliff.jag ?? 2.5, seed: seed + 70 + i }) });
  });
  const rocks = [];
  (T.rocks ?? []).forEach((field, i) => {
    const avoid = (x, y, r) => roads.some(road => lineDist(x, y, road.pts).d < road.width / 2 + r + 3)
      || (T.paths ?? []).some(path => lineDist(x, y, path.pts).d < (path.width ?? 2) / 2 + r + 2)
      || rocks.some(o => len(o.x - x, o.y - y) < o.r + r + 1);
    rocks.push(...scatter(field.area, { count: field.count ?? 6, radius: field.radius ?? [2, 4], seed: seed + 100 + i, spacing: field.spacing ?? 2, avoid }));
  });
  for (const rock of rocks) regions.push({ kind: 'granito', circle: rock });
  for (const g of options.ground ?? []) regions.push(g);
  for (const path of T.paths ?? []) regions.push({ kind: 'trilho', line: { pts: path.pts, width: path.width ?? 1.8 } });
  for (const road of roads) regions.push({ kind: 'estrada', line: { pts: road.pts, width: road.width } });
  for (const river of rivers) {
    regions.push({ kind: 'agua', line: { pts: river.pts, widthAt: river.widthAt } });
    for (const ford of river.fords) {
      const p = pointAlong(river.pts, ford.along);
      regions.push({ kind: 'vau', circle: { x: p.x, y: p.y, r: ford.halfWidth + 1.5 } });
    }
  }
  for (const obstacle of options.obstacles ?? []) regions.push({ kind: 'granito', poly: obstacle.poly, circle: obstacle.circle });

  const def = { id: spec.id, w, h, cell, margin, height, regions, base };
  const map = bakeMap(def);
  const meta = {
    rivers: rivers.map(river => ({
      id: river.id, pts: river.pts, widthAt: river.widthAt, levelAt: river.levelAt,
      banks: riverBanks(river.pts, river.widthAt),
      fords: river.fords.map(ford => { const p = pointAlong(river.pts, ford.along); return { ...ford, x: round1(p.x), y: round1(p.y) }; }),
    })),
    roads: roads.map(road => ({ id: road.id, pts: road.pts, width: road.width, total: road.total })),
    fords: rivers.flatMap(river => river.fords.map(ford => { const p = pointAlong(river.pts, ford.along); return { river: river.id, ...ford, x: round1(p.x), y: round1(p.y) }; })),
    rocks: rocks.map(r => ({ x: r.x, y: r.y, r: r.r })),
    cliffs: (T.cliffs ?? []).map((cliff, i) => ({ id: cliff.id ?? `cliff-${i + 1}`, pts: cliff.pts, width: cliff.width ?? 8 })),
    pads,
  };
  return { def, map, meta };
}

/** Height of the terrain at a point, from the baked grid (metres). */
export const heightOf = (map, x, y) => map.heightAt(x, y);
