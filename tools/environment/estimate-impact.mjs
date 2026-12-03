// Impacto estimado de trocar os penedos do vale (src/game.js: 700 instâncias de
// IcosahedronGeometry(1, 0), 20 triângulos, um só InstancedMesh) pela biblioteca de granito.
// Lê os triângulos reais de assets/environment/models/granito.glb e aplica-os a 700 colocações.
//   node tools/environment/estimate-impact.mjs [--placements 700] [--lod0-share 0.3]
import fs from 'node:fs';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';

const arg = (name, fallback) => { const i = process.argv.indexOf(name); return i > 0 ? Number(process.argv[i + 1]) : fallback; };
const PLACEMENTS = arg('--placements', 700);
const LOD0_SHARE = arg('--lod0-share', 0.3);
const FILE = 'assets/environment/models/granito.glb';
const ROCKS = ['rocha_01', 'rocha_02', 'rocha_03', 'rocha_04', 'rocha_05', 'rocha_06'];

const doc = await new NodeIO().registerExtensions(ALL_EXTENSIONS).read(FILE);
const tris = new Map();
for (const node of doc.getRoot().listNodes()) {
  const m = /^mapa_(.+)_a_LOD([01])$/.exec(node.getName() || '');
  const mesh = node.getMesh();
  if (!m || !mesh) continue;
  let n = 0;
  for (const prim of mesh.listPrimitives()) n += (prim.getIndices()?.getCount() ?? 0) / 3;
  tris.set(`${m[1]}|LOD${m[2]}`, (tris.get(`${m[1]}|LOD${m[2]}`) || 0) + n);
}

const avg = (list, lod) => list.reduce((s, id) => s + (tris.get(`${id}|${lod}`) || 0), 0) / list.length;
const L0 = avg(ROCKS, 'LOD0'), L1 = avg(ROCKS, 'LOD1');
const lib0 = [...tris].filter(([k]) => k.endsWith('LOD0')).reduce((s, [, v]) => s + v, 0);
const lib1 = [...tris].filter(([k]) => k.endsWith('LOD1')).reduce((s, [, v]) => s + v, 0);

const baseline = PLACEMENTS * 20;
const mix = (share) => Math.round(PLACEMENTS * (share * L0 + (1 - share) * L1));
const all0 = PLACEMENTS * L0, all1 = PLACEMENTS * L1;

console.log(`${PLACEMENTS} colocações; 6 rochas; média LOD0 ${L0.toFixed(0)} tri, LOD1 ${L1.toFixed(0)} tri`);
console.log(`biblioteca inteira: ${lib0} tri LOD0, ${lib1} tri LOD1`);
console.log(`hoje (20 tri × ${PLACEMENTS}, 1 draw call):      ${baseline} tri`);
console.log(`novo, 100 % LOD0 (pior caso):                ${Math.round(all0)} tri (${(all0 / baseline).toFixed(1)}×)`);
console.log(`novo, ${(LOD0_SHARE * 100).toFixed(0)} % LOD0 / ${((1 - LOD0_SHARE) * 100).toFixed(0)} % LOD1:            ${mix(LOD0_SHARE)} tri (${(mix(LOD0_SHARE) / baseline).toFixed(1)}×)`);
console.log(`novo, 100 % LOD1 (melhor caso):              ${Math.round(all1)} tri (${(all1 / baseline).toFixed(1)}×)`);
console.log(`draw calls: 1 hoje; 6 peças × 2 LOD = 12 com um InstancedMesh por peça e por LOD`);
