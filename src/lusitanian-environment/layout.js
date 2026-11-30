// Layout of the 60 × 60 m Lusitanian environment prototype.
//
// Pure data and maths: no Three.js, no DOM. The presentation page draws it, and heightfield() exports the same ground
// and placements for a Blender staging or a design review without duplicating the layout.
//
// The scene is a tactical diorama, not a battlefield: a dirt road crossing a granite rise, a dense cork-oak wood, a
// sparse Iberian-oak grove, heather and bracken in the clearings, and a Roman draft team with soldiers for scale.

export const SCENE = {
  size: 60,
  seed: 20261130,
  // Winding dirt road, south-west to north-east. Points are metres from the scene centre.
  road: [
    { x: -62, z: -52 }, { x: -44, z: -38 }, { x: -32, z: -30 }, { x: -23, z: -22 }, { x: -16, z: -12 }, { x: -10, z: -3 },
    { x: -3, z: 3 }, { x: 5, z: 7 }, { x: 12, z: 12 }, { x: 17, z: 20 }, { x: 21, z: 30 }, { x: 30, z: 44 },
  ],
  groves: [
    { id: 'wood', x: 13, z: 7, r: 15, cork: 18, iberian: 11, understory: 1.0 },
    { id: 'copse', x: -18, z: -9, r: 10, cork: 5, iberian: 3, understory: 0.55 },
    { id: 'edge', x: 20, z: -20, r: 8, cork: 3, iberian: 2, understory: 0.4 },
    { id: 'south', x: -19, z: -22, r: 9, cork: 5, iberian: 3, understory: 0.7 },
  ],
  ridge: { x: -17, z: 5, r: 11, height: 5.0 },
  knoll: { x: 19, z: -17, r: 6.5, height: 1.8 },
  roadClear: 5.0,
  // The three tactical framings of O Vau (src/roman-logistics): 54° / 36° / 17° pitch, 38° lens. O Vau frames a
  // whole valley at 110 m; this diorama is 60 m, so Distant is pulled in to 78 m to fill the frame with the play area.
  cameras: {
    distant: { dist: 78, elev: 0.95, az: -0.30, target: [0, 1.6, 0] },
    medium: { dist: 45, elev: 0.63, az: -0.62, target: [4, 1.4, 5] },
    close: { dist: 15, elev: 0.30, az: -1.12, target: [3.0, 1.3, 5.6] },
  },
};

const hash = (x, y) => {
  const s = Math.sin(x * 127.1 + y * 311.7) * 43758.5453;
  return s - Math.floor(s);
};

function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

export const fbm = (x, y) => vnoise(x, y) * 0.55 + vnoise(x * 2.13, y * 2.13) * 0.28 + vnoise(x * 4.7, y * 4.7) * 0.17;

const smoothstep = (a, b, x) => {
  const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};

/** Ground before the road is cut into it: a shallow valley, one granite rise and a low knoll. */
export function baseHeight(x, z) {
  let h = 1.25 * Math.sin((x - 6) * 0.055) * Math.cos((z + 4) * 0.048);
  h += 0.85 * (fbm(x * 0.075 + 8, z * 0.075 - 3) - 0.5);
  h += 0.32 * (fbm(x * 0.22 - 4, z * 0.22 + 6) - 0.5);
  // granite rise in the north-west: a shallow dome, steeper on its south face
  const ridge = Math.hypot((x - SCENE.ridge.x) * 0.9, (z - SCENE.ridge.z) * 1.15);
  h += SCENE.ridge.height * Math.exp(-(ridge * ridge) / (2 * SCENE.ridge.r * SCENE.ridge.r));
  const knoll = Math.hypot(x - SCENE.knoll.x, z - SCENE.knoll.z);
  h += SCENE.knoll.height * Math.exp(-(knoll * knoll) / (2 * SCENE.knoll.r * SCENE.knoll.r));
  // the cork-oak wood stands on its own gentle rise, so the road runs through a shallow valley
  const wood = Math.hypot(x - 13, z - 7);
  h += 1.9 * Math.exp(-(wood * wood) / (2 * 20 * 20));
  return h;
}

// Road as a dense polyline: arc length, tangent and a smoothed centre height.
const ROAD_SAMPLES = (() => {
  const pts = [];
  const curve = SCENE.road;
  for (let i = 0; i < curve.length - 1; i++) {
    const a = curve[i], b = curve[i + 1];
    const n = Math.max(2, Math.ceil(Math.hypot(b.x - a.x, b.z - a.z) / 0.5));
    for (let k = 0; k < n; k++) {
      const t = k / n;
      pts.push({ x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t });
    }
  }
  pts.push({ ...curve[curve.length - 1] });
  // heights along the centreline, smoothed so the road runs as a graded track instead of following every bump
  const raw = pts.map((p) => baseHeight(p.x, p.z));
  const h = raw.map((_, i) => {
    let s = 0, n = 0;
    for (let k = -8; k <= 8; k++) {
      const j = Math.min(raw.length - 1, Math.max(0, i + k));
      s += raw[j]; n++;
    }
    return s / n;
  });
  let s = 0;
  return pts.map((p, i) => {
    if (i) s += Math.hypot(p.x - pts[i - 1].x, p.z - pts[i - 1].z);
    return { x: p.x, z: p.z, y: h[i], s };
  });
})();
export const ROAD_LENGTH = ROAD_SAMPLES[ROAD_SAMPLES.length - 1].s;

/** Nearest point on the road: distance, arc length, road height and tangent yaw. */
export function roadNearest(x, z) {
  let best = { d: Infinity, s: 0, y: 0, x: 0, z: 0, yaw: 0 };
  for (let i = 1; i < ROAD_SAMPLES.length; i++) {
    const a = ROAD_SAMPLES[i - 1], b = ROAD_SAMPLES[i];
    const vx = b.x - a.x, vz = b.z - a.z;
    const l2 = vx * vx + vz * vz || 1;
    const t = Math.max(0, Math.min(1, ((x - a.x) * vx + (z - a.z) * vz) / l2));
    const px = a.x + vx * t, pz = a.z + vz * t;
    const d = Math.hypot(x - px, z - pz);
    if (d < best.d) {
      best = {
        d, s: a.s + Math.sqrt(l2) * t, x: px, z: pz,
        y: a.y + (b.y - a.y) * t, yaw: Math.atan2(vx, vz),
      };
    }
  }
  return best;
}

/** Terrain with the road cut in: flat across the carriageway, blended out over ~4 m. */
export function heightAt(x, z) {
  const r = roadNearest(x, z);
  const k = smoothstep(4.2, 1.9, r.d);
  return baseHeight(x, z) * (1 - k) + r.y * k;
}

export function roadAt(s) {
  const q = Math.max(0, Math.min(ROAD_LENGTH, s));
  let i = 1;
  while (i < ROAD_SAMPLES.length - 1 && ROAD_SAMPLES[i].s < q) i++;
  const a = ROAD_SAMPLES[i - 1], b = ROAD_SAMPLES[i];
  const t = (q - a.s) / Math.max(1e-6, b.s - a.s);
  return {
    x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t, y: a.y + (b.y - a.y) * t,
    yaw: Math.atan2(b.x - a.x, b.z - a.z),
  };
}

const mulberry = (seed) => () => {
  seed |= 0; seed = (seed + 0x6D2B79F5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

/** Trees, shrubs, rocks, grass, figures and the draft team — deterministic for the scene seed. */
export function buildLayout() {
  const rnd = mulberry(SCENE.seed);
  const layout = { trees: [], shrubs: [], rocks: [], grass: [], figures: [], team: null };
  const placed = [];
  const farFrom = (x, z, list, min) => list.every((p) => Math.hypot(p.x - x, p.z - z) >= min);
  const clearOfRoad = (x, z, margin) => roadNearest(x, z).d >= margin;

  const plantTree = (id, grove) => {
    for (let tries = 0; tries < 120; tries++) {
      const a = rnd() * Math.PI * 2;
      const d = Math.sqrt(rnd()) * grove.r * 0.92;
      const x = grove.x + Math.cos(a) * d;
      const z = grove.z + Math.sin(a) * d;
      if (!clearOfRoad(x, z, SCENE.roadClear + 1.5)) continue;
      if (!farFrom(x, z, placed, id === 'cork_oak' ? 2.7 : 2.4)) continue;
      placed.push({ x, z });
      layout.trees.push({
        asset: id, x, z, yaw: rnd() * Math.PI * 2,
        scale: (id === 'cork_oak' ? 0.60 : 0.68) + rnd() * 0.62,
        y: heightAt(x, z),
      });
      return;
    }
  };
  for (const g of SCENE.groves) {
    for (let i = 0; i < g.cork; i++) plantTree('cork_oak', g);
    for (let i = 0; i < g.iberian; i++) plantTree('iberian_oak', g);
  }

  // Ground cover: thicker inside the groves and around the granite, thin in the open meadows.
  const coverage = (x, z) => {
    let v = 0.12;
    for (const g of SCENE.groves) {
      const d = Math.hypot(x - g.x, z - g.z);
      v = Math.max(v, g.understory * (1 - smoothstep(g.r * 0.35, g.r * 1.15, d)));
    }
    const ridge = Math.hypot(x - SCENE.ridge.x, z - SCENE.ridge.z);
    return Math.min(1, v + 0.55 * (1 - smoothstep(2, SCENE.ridge.r * 1.4, ridge)));
  };
  const scatter = (list, count, minScale, maxScale) => {
    let tries = 0;
    while (list.length < count && tries++ < count * 40) {
      const x = (rnd() - 0.5) * (SCENE.size - 4);
      const z = (rnd() - 0.5) * (SCENE.size - 4);
      if (!clearOfRoad(x, z, 3.4)) continue;
      if (rnd() > coverage(x, z)) continue;
      const s = minScale + rnd() * (maxScale - minScale);
      list.push({ x, z, y: heightAt(x, z), yaw: rnd() * Math.PI * 2, scale: s });
      // heather grows in patches: 1–2 companions within a metre read as a clump at tactical distance
      for (let k = 0; k < (rnd() < 0.55 ? 1 : 0); k++) {
        const ox = x + (rnd() - 0.5) * 1.6, oz = z + (rnd() - 0.5) * 1.6;
        if (!clearOfRoad(ox, oz, 3.4)) continue;
        list.push({ x: ox, z: oz, y: heightAt(ox, oz), yaw: rnd() * Math.PI * 2, scale: s * (0.7 + rnd() * 0.4) });
      }
    }
  };
  scatter(layout.shrubs, 700, 0.95, 1.7);
  layout.shrubs.sort((a, b) => a.y - b.y);
  // heather and fern share the shrub list; the renderer splits them alternately with a seeded pattern
  layout.shrubs = layout.shrubs.map((s, i) => ({ ...s, asset: i % 5 < 3 ? 'heather' : 'fern' }));

  for (let i = 0; i < 26; i++) {
    const a = rnd() * Math.PI * 2;
    const d = Math.sqrt(rnd()) * SCENE.ridge.r * 1.15;
    const x = SCENE.ridge.x + Math.cos(a) * d, z = SCENE.ridge.z + Math.sin(a) * d;
    if (!clearOfRoad(x, z, 3.0)) continue;
    layout.rocks.push({ asset: 'granite_boulder', x, z, y: heightAt(x, z), yaw: rnd() * Math.PI * 2, scale: 0.55 + rnd() * 0.75 });
  }
  for (let i = 0; i < 8; i++) {
    const a = rnd() * Math.PI * 2;
    const d = Math.sqrt(rnd()) * SCENE.knoll.r * 0.9;
    const x = SCENE.knoll.x + Math.cos(a) * d, z = SCENE.knoll.z + Math.sin(a) * d;
    layout.rocks.push({ asset: 'granite_boulder', x, z, y: heightAt(x, z), yaw: rnd() * Math.PI * 2, scale: 0.5 + rnd() * 0.5 });
  }
  for (const [x, z, yaw, scale] of [[-18.4, 8.2, 0.4, 1.0], [-22.2, 2.6, 2.2, 0.8], [-13.2, 9.4, 4.1, 0.62], [19.0, -15.4, 1.2, 0.55]]) {
    layout.rocks.push({ asset: 'granite_outcrop', x, z, y: heightAt(x, z), yaw, scale });
  }

  // Scattered oaks in the open: the dehesa/montado reading, and silhouettes in the empty meadow.
  for (const [x, z, s] of [[-6, -26, 1.05], [30, -9, 0.95], [4, -31, 0.8], [-31, 21, 1.0], [34, 19, 0.85], [-5, -10, 0.72], [24, 27, 0.9]]) {
    if (!clearOfRoad(x, z, SCENE.roadClear + 1.5)) continue;
    layout.trees.push({ asset: 'cork_oak', x, z, yaw: rnd() * Math.PI * 2, scale: s, y: heightAt(x, z) });
  }

  for (let i = 0; i < 2200; i++) {
    const x = (rnd() - 0.5) * (SCENE.size - 2);
    const z = (rnd() - 0.5) * (SCENE.size - 2);
    if (!clearOfRoad(x, z, 2.2)) continue;
    if (rnd() > coverage(x, z) * 0.9 + 0.22) continue;
    layout.grass.push({ x, z, y: heightAt(x, z), yaw: rnd() * Math.PI * 2, scale: 0.8 + rnd() * 0.9 });
  }

  // The Roman draft team on the road, halted while the escort closes up: cart, yoke and two oxen.
  // Pinned to the arc nearest the scene centre, so extending the track past the diorama does not move it.
  let teamS = 0;
  let bestTeam = Infinity;
  for (const p of ROAD_SAMPLES) {
    const d = Math.hypot(p.x + 1, p.z - 2);
    if (d < bestTeam) { bestTeam = d; teamS = p.s; }
  }
  const teamP = roadAt(teamS);
  layout.team = { x: teamP.x, z: teamP.z, y: teamP.y, yaw: teamP.yaw, s: teamS };

  // Romans on the road behind the cart, Lusitanians in the cover of the wood and the granite.
  const romanSpots = [[-4.0, -0.9], [-4.6, 0.4], [-6.0, -0.3], [2.2, 1.2], [2.8, 2.4]];
  for (const [back, side] of romanSpots) {
    const p = roadAt(teamS - 4.2 - back * 0.9);
    const x = p.x + Math.cos(p.yaw) * side, z = p.z - Math.sin(p.yaw) * side;
    layout.figures.push({ kind: 'roman', x, z, y: heightAt(x, z), yaw: p.yaw + Math.PI * 0.92, pose: 'guard' });
  }
  const lusitanianSpots = [
    [11.9, 6.2, 0.35], [13.1, 7.4, 0.2], [11.2, 8.6, -0.1], [14.6, 6.0, 0.5],
    [-12.4, 12.2, 0.1], [-15.6, 15.4, -0.3], [19.6, -11.4, 0.6],
  ];
  for (const [x, z, yaw] of lusitanianSpots) {
    layout.figures.push({ kind: 'lusitanian', x, z, y: heightAt(x, z), yaw, pose: 'crouch' });
  }

  return layout;
}

/** Heightfield for staging and documentation: rows south → north, columns west → east. */
export function heightfield(step = 0.5) {
  const n = Math.round(SCENE.size / step) + 1;
  const rows = [];
  for (let j = 0; j < n; j++) {
    const row = [];
    for (let i = 0; i < n; i++) {
      row.push(+heightAt(-SCENE.size / 2 + i * step, -SCENE.size / 2 + j * step).toFixed(3));
    }
    rows.push(row);
  }
  return { size: SCENE.size, step, rows };
}
