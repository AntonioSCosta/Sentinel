// Benchmark of 46 soldiers, authored kit (Etapa 0) against the procedural kit it replaces.
//   node tools/soldier-bench.mjs [frames]
// Runs the whole game in Node with a stub renderer: this is CPU and software only — it measures the simulation and
// the per-frame rig work (pose, mixer, cloth), not the GPU, and not draw calls. Triangle and material counts are
// read from the scene graph, which is what a GPU would be asked to draw.
import fs from 'node:fs';
import { JSDOM, VirtualConsole } from 'jsdom';
import * as THREE from 'three';

const FRAMES = Number(process.argv[2] || 600);
const html = fs.readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const vc = new VirtualConsole();
const dom = new JSDOM(html, { pretendToBeVisual: true, virtualConsole: vc });
const win = dom.window, doc = win.document;
const renderer = { domElement: doc.getElementById('gl'), shadowMap: {}, setPixelRatio() {}, setSize() {}, render() {}, info: { render: { triangles: 0 } } };
const { createGame } = await import('../src/game.js');
const mem = new Map(), storage = { getItem: k => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: k => mem.delete(k), clear: () => mem.clear() };
const G = await createGame({ legacyCampaignMapForTests: true, storage, THREE, renderer, canvas: renderer.domElement, document: doc, window: win, rapier: null });
if (!G.charsForTest || !G.charsForTest.kit) throw new Error('the authored kit did not load');

const tris = obj => { let n = 0; obj.traverse(o => { if (o.isMesh && o.geometry) n += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3 * (o.isInstancedMesh ? o.count : 1); }); return n; };
const meshes = obj => { let n = 0; obj.traverse(o => { if (o.isMesh) n++; }); return n; };
const mats = obj => { const s = new Set(); obj.traverse(o => { if (o.isMesh && o.material) s.add(o.material); }); return s.size; };

const army = () => [...G.enemies, ...G.allies].filter(e => e.m && e.m.root).slice(0, 46);
const measure = (frames) => {
  G.start(1);
  const list = army();
  for (let i = 0; i < 30; i++) G.step(1 / 60);           // warm up
  const t0 = process.hrtime.bigint();
  for (let i = 0; i < frames; i++) G.step(1 / 60);
  const ms = Number(process.hrtime.bigint() - t0) / 1e6 / frames;
  return { list, ms };
};

const run = (kitOn) => {
  G.setKit(kitOn);
  const { list, ms } = measure(FRAMES);
  const per = list.map(e => ({ tris: tris(e.m.root), meshes: meshes(e.m.root), mats: mats(e.m.root) }));
  return {
    on: kitOn, ms,
    soldiers: list.length,
    meanTris: per.reduce((s, p) => s + p.tris, 0) / per.length,
    meanMeshes: per.reduce((s, p) => s + p.meshes, 0) / per.length,
    materials: (() => { const s = new Set(); for (const e of list) e.m.root.traverse(o => { if (o.isMesh && o.material) s.add(o.material.name || o.material.uuid); }); return s.size; })(),
    totalTris: per.reduce((s, p) => s + p.tris, 0),
  };
};

const v1 = run(false), v2 = run(true);
const fmt = n => Math.round(n).toLocaleString('en-US');
console.log(`46 soldiers, ${FRAMES} frames each, Node ${process.version}, jsdom stub renderer — CPU/software only, no GPU, no draw calls`);
for (const r of [v1, v2]) console.log(`${r.on ? 'V2 authored kit' : 'V1 procedural kit'}: ${r.ms.toFixed(3)} ms/frame, ${fmt(r.meanTris)} tris/soldier, ${r.meanMeshes.toFixed(1)} meshes/soldier, ${fmt(r.totalTris)} tris in 46`);
console.log(`delta: ${(v2.ms - v1.ms).toFixed(3)} ms/frame (${((v2.ms / v1.ms - 1) * 100).toFixed(1)}%), ${fmt(v2.meanTris - v1.meanTris)} tris/soldier (${((v2.meanTris / v1.meanTris - 1) * 100).toFixed(1)}%)`);
