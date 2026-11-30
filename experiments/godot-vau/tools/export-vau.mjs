// Exports everything Godot needs from the CURRENT Three.js game, using the game's own modules (read-only):
//  · the baked 240 x 180 m terrain grid (heights + terrain kinds) and the road/stream/trail/tor polylines,
//  · the ground, water, road and trail meshes exactly as flora.js builds them (positions, normals, vertex colours),
//  · every vegetation / rock / wall instance (matrices, colours) and the near/far geometries they use,
//  · the baked troop variants (body + outfit kit, skinned) and their skeleton,
//  · a deterministic replay of a full battle from the real simulator (createVauSession), at 5 Hz.
// Output: data/vau.json (manifest) + data/vau.bin (little-endian arrays) + data/replay.json. Usage: node tools/export-vau.mjs [--seed N]
import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';
import { makeVau } from '../../../src/tactical/maps/vau.js';
import { vauField } from '../../../src/tactical/maps/vau-field.js';
import { buildLandscape } from '../../../src/tactical/proto/flora.js';
import { loadTroops, OUTFITS } from '../../../src/tactical/proto/troops.js';
import { KINDS } from '../../../src/tactical/terrain.js';
import { createVauSession } from '../../../src/tactical/proto/session-vau.js';

const OUT = new URL('../data/', import.meta.url).pathname;
fs.mkdirSync(OUT, { recursive: true });
const seed = Number(process.argv[process.argv.indexOf('--seed') + 1]) || 1;

// ── binary container ──
const chunks = []; let size = 0;
const put = (arr) => {
  const pad = (4 - (size % 4)) % 4; if (pad) { chunks.push(Buffer.alloc(pad)); size += pad; }
  const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength); const e = { off: size, n: arr.length, t: arr.constructor.name }; chunks.push(b); size += b.length; return e;
};
const attr = (a, comps) => { const out = new Float32Array(a.count * comps); for (let i = 0; i < a.count; i++) for (let k = 0; k < comps; k++) out[i * comps + k] = k < a.itemSize ? a.array ? a.getComponent(i, k) : 0 : 1; return out; };

const manifest = { seed, fig: 1.15, files: { bin: 'vau.bin' } };

// ── terrain ──
const map = makeVau('240'), field = vauField();
manifest.terrain = { w: map.w, h: map.h, cell: map.cell, margin: map.margin, x0: map.x0, y0: map.y0, nx: map.nx, ny: map.ny, height: put(map.grid.height), kind: put(map.grid.kind) };
const d = map.def, pl = a => a.map(p => [p.x, p.y]);
manifest.kinds = Object.fromEntries(Object.entries(KINDS).map(([k, v]) => [k, v.id]));
manifest.def = { road: pl(d.road), stream: pl(d.stream), ford: [d.ford.x, d.ford.y], trails: d.trails.map(pl), ridge: pl(d.ridge), tors: d.tors.map(t => [t.x, t.y, t.r]), terraces: pl(d.terraces), fordAlong: d.fordAlong };
{ const t = d.terraces, cx = t.reduce((s, p) => s + p.x, 0) / t.length, cy = t.reduce((s, p) => s + p.y, 0) / t.length;
  manifest.roundhouse = { x: cx + 4, y: cy, z: map.heightAt(cx + 4, cy) - 0.2, rotY: 0.6, scale: 0.5 }; }

// ── landscape (the same call as view-vau.js) ──
const land = buildLandscape(map, { seed: 7 });
const geoCache = new Map(); manifest.geos = [];
const geoEntry = geo => {
  if (geoCache.has(geo.uuid)) return geoCache.get(geo.uuid);
  const pos = geo.attributes.position, idx = geo.index;
  const e = { verts: pos.count, pos: put(attr(pos, 3)), nor: put(attr(geo.attributes.normal, 3)), col: geo.attributes.color ? put(attr(geo.attributes.color, 3)) : null, idx: idx ? put(Uint32Array.from(idx.array)) : null };
  const id = manifest.geos.push(e) - 1; geoCache.set(geo.uuid, id); return id;
};
manifest.meshes = [];
for (const c of land.group.children) if (!c.isInstancedMesh && c.geometry) {
  const m = c.material;
  manifest.meshes.push({ name: c.name, geo: geoEntry(c.geometry), roughness: m.roughness, opacity: m.opacity, transparent: !!m.transparent, emissive: m.emissive ? m.emissive.getHex() : 0, emissiveIntensity: m.emissiveIntensity ?? 0, shadow: !!c.castShadow, receive: !!c.receiveShadow });
}
manifest.scatters = land.scatters.map(s => ({ name: s.name, n: s.n, radius: s.radius, cull: s.cull === Infinity ? 1e9 : s.cull, thin: s.thin, shadow: !!s.meshes[0]?.castShadow,
  near: s.meshes[0] ? geoEntry(s.meshes[0].geometry) : null, far: s.meshes[1] ? geoEntry(s.meshes[1].geometry) : null, mats: put(s.mats), cols: put(s.cols) }));
manifest.stats = land.stats;

// ── troops: every baked outfit variant, skinned ──
const tr = await loadTroops();
const bones = []; let boneNames = null;
manifest.variants = {};
for (const [name, outfit] of Object.entries(OUTFITS)) {
  manifest.variants[name] = [];
  for (let i = 0; i < outfit.tunics.length; i++) {
    const s = tr.make(name, i); let mesh = null; s.object.updateMatrixWorld(true);
    s.object.traverse(o => { if (o.isSkinnedMesh) mesh = o; }); mesh.skeleton.update();
    const g = mesh.geometry, n = g.attributes.position.count, p = new Float32Array(n * 3), nm = new Float32Array(n * 3), v = new THREE.Vector3(), nmat = new THREE.Matrix3().getNormalMatrix(mesh.matrixWorld);
    for (let k = 0; k < n; k++) { mesh.getVertexPosition(k, v).applyMatrix4(mesh.matrixWorld); p.set([v.x, v.y, v.z], k * 3); v.fromBufferAttribute(g.attributes.normal, k).applyMatrix3(nmat).normalize(); nm.set([v.x, v.y, v.z], k * 3); }
    const names = mesh.skeleton.bones.map(b => b.name);
    if (!boneNames) {
      boneNames = names;
      const q = new THREE.Quaternion(), pp = new THREE.Vector3(), sc = new THREE.Vector3();
      manifest.skeleton = mesh.skeleton.bones.map((b, k) => {
        const parent = b.parent && b.parent.isBone ? mesh.skeleton.bones.indexOf(b.parent) : -1;
        if (parent < 0) b.matrixWorld.decompose(pp, q, sc); else { pp.copy(b.position); q.copy(b.quaternion); sc.copy(b.scale); }
        return { name: b.name, parent, t: pp.toArray(), q: q.toArray(), s: sc.toArray(), world: Array.from(b.matrixWorld.elements) };
      });
    } else if (names.join() !== boneNames.join()) throw new Error('skeleton differs between variants');
    const e = { verts: n, pos: put(p), nor: put(nm), col: put(attr(g.attributes.color, 3)), idx: put(Uint32Array.from(g.index.array)), bones: put(Uint16Array.from(g.attributes.skinIndex.array)), weights: put(Float32Array.from(g.attributes.skinWeight.array)) };
    manifest.variants[name].push(e);
  }
}
manifest.outfits = Object.fromEntries(Object.entries(OUTFITS).map(([k, o]) => [k, { side: o.side, tunics: o.tunics }]));

// ── a deterministic battle from the real simulator ──
const outfitOf = (g, i) => g.side === 'lusitanos' ? (g.role === 'fundeiro' ? 'fundeiro' : g.id === 'lobos' && i === 0 ? 'chefe' : ['lanceiro', 'espadeiro', 'guerreiro'][(i + g.id.length) % 3])
  : g.role === 'velite' ? 'velite' : g.id === 'vanguarda' && i === 0 ? 'centuriao' : 'legionario';
const placement = field.defaultBand();
const session = createVauSession({ seed, placement, field });
const b = session.battle, ids = b.groups.map(g => g.id), ST = ['ativo', 'debandada', 'fora'];
const groups = b.groups.map(g => ({ id: g.id, side: g.side, role: g.role, men: g.men, men_list: Array.from({ length: g.men }, (_, i) => { const o = outfitOf(g, i); return [o, (i + g.id.length) % OUTFITS[o].tunics.length]; }) }));
const frames = [], events = [];
const states = new Map(); const code = s => { if (!states.has(s)) states.set(s, states.size); return states.get(s); };
const visMask = () => { const v = session.visibleIds(); return b.groups.reduce((m, g, i) => m | (v.includes(g.id) ? 1 << i : 0), 0); };
const snap = () => frames.push([Math.round(b.t * 10) / 10, visMask(), ...b.groups.map(g => [Math.round(g.x * 100) / 100, Math.round(g.y * 100) / 100, Math.round((g.facing ?? 0) * 1000) / 1000, g.men, code(g.state), (g.hidden ? 1 : 0) | (g.engaged ? 2 : 0) | (g.left !== null ? 4 : 0) | (g.alerted ? 8 : 0) | (g.rough ? 16 : 0), g.order?.type === 'mover' ? (g.order.pace === 'furtivo' ? 2 : 1) : g.order?.type === 'atacar' ? 3 : 0])]);
let signalled = false; snap();
for (let step = 0; step < 4200 && !b.over; step++) {
  const ev = session.tick();
  for (const e of ev) if (['corneta', 'sinal', 'carga', 'salva', 'baixas', 'quebrou', 'revelado', 'descoberto', 'avistado'].includes(e.type)) events.push([Math.round(b.t * 10) / 10, e.type, e.group ?? '', e.x ?? null, e.y ?? null]);
  const vis = session.visibleIds();
  if (!signalled && vis.includes('vanguarda')) { session.order({ type: 'sinal' }); signalled = true; events.push([Math.round(b.t * 10) / 10, 'sinal-jogador', '', null, null]); }
  if (signalled && step % 20 === 0) for (const g of b.groups) if (g.side === 'lusitanos' && g.left === null && g.state === 'ativo') {
    const foes = b.groups.filter(o => o.side === 'romanos' && o.left === null && o.state === 'ativo' && vis.includes(o.id));
    const t = foes.sort((a, c) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(c.x - g.x, c.y - g.y))[0];
    if (t) session.order({ group: g.id, type: 'atacar', target: t.id });
  }
  if (step % 2 === 1) snap();
}
const rep = session.report({ language: 'en' }).data;
fs.writeFileSync(path.join(OUT, 'replay.json'), JSON.stringify({ seed, dt: 0.2, frame_layout: ['t', 'visMask', 'group[x,y,facing,men,stateCode,flags(1 hidden,2 engaged,4 left,8 alerted,16 rough),orderCode(0 none,1 march,2 sneak,3 attack)]...'], groups, states: [...states.keys()], frames, events, outcome: rep.outcome, duration: b.t, lusitanians: rep.lusitanians, romans: rep.romans }));

// equivalent screenshot list for both engines: fixed cameras at t = 58 s plus the busiest melee moment of the replay
{
  let best = 0, bi = 0;
  frames.forEach((f, i) => { const n = f.slice(2).filter((g, k) => (g[5] & 2) && g[3] > 0 && b.groups[k].side === 'lusitanos').length; if (n > best) { best = n; bi = i; } });
  const f = frames[bi], eng = f.slice(2).map((g, k) => ({ g, k })).filter(({ g, k }) => (g[5] & 2) && g[3] > 0 && b.groups[k].side === 'lusitanos');
  const cx = eng.reduce((a, e) => a + e.g[0], 0) / eng.length, cy = eng.reduce((a, e) => a + e.g[1], 0) / eng.length;
  manifest.shots = [
    { name: 'distante', t: 58, cam: { tx: 120, ty: 92, dist: 225, yaw: 0.4, pitch: 1.0 } },
    { name: 'intermedia', t: 58, cam: { tx: 82, ty: 94, dist: 100, yaw: 0.4, pitch: 0.8 } },
    { name: 'proxima', t: 58, cam: { tx: 66, ty: 112, dist: 22, yaw: 0.8, pitch: 0.5 } },
    { name: 'melee', t: f[0], cam: { tx: Math.round(cx * 10) / 10, ty: Math.round(cy * 10) / 10, dist: 20, yaw: 0.8, pitch: 0.5 }, engagedGroups: eng.length },
    { name: 'melee-longe', t: f[0], cam: { tx: Math.round(cx * 10) / 10, ty: Math.round(cy * 10) / 10, dist: 70, yaw: 0.5, pitch: 0.75 } },
  ];
}
// reference paths of the game's deterministic A* (nav.js) for the navigation-determinism experiment
manifest.navpairs = [[[20,100],[220,80]],[[30,20],[210,160]],[[60,150],[200,30]],[[10,70],[230,90]],[[100,20],[100,165]],[[40,40],[45,150]],[[150,160],[170,10]],[[75,128],[160,60]]].map(([a, c]) => ({ a, b: c, js: field.nav.findPath({ x: a[0], y: a[1] }, { x: c[0], y: c[1] }, 5).map(q => [q.x, q.y]) }));
manifest.camera = { presets: { distante: { tx: 120, ty: 92, dist: 225, yaw: 0.4, pitch: 1.0 }, intermedia: { tx: 82, ty: 94, dist: 100, yaw: 0.4, pitch: 0.8 }, proxima: { tx: 66, ty: 112, dist: 22, yaw: 0.8, pitch: 0.5 } }, fov: 36 };
fs.writeFileSync(path.join(OUT, 'vau.bin'), Buffer.concat(chunks));
fs.writeFileSync(new URL('../bench/shots.json', import.meta.url), JSON.stringify(manifest.shots, null, 1) + '\n');   // the same cameras for the Three.js benchmark page
fs.writeFileSync(path.join(OUT, 'vau.json'), JSON.stringify(manifest));
console.log(`bin ${(size / 1e6).toFixed(1)} MB; geos ${manifest.geos.length}; scatters ${manifest.scatters.length}; instances ${manifest.scatters.reduce((a, s) => a + s.n, 0)}; variants ${Object.values(manifest.variants).flat().length}; frames ${frames.length}; events ${events.length}; outcome ${rep.outcome} at ${b.t.toFixed(1)} s`);
