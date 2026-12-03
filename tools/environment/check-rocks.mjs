// Verifica a biblioteca de granito (assets/environment/models/granito.glb) contra assets/environment/budgets.json:
// nomes, LODs, triângulos, pivot, altura, largura, materiais, texturas, extensões e o contorno do LOD1.
// Observações, não juízos de gosto: a aparência aprova-se pelas capturas de art/environment/renders.
//   node tools/environment/check-rocks.mjs          → sai com 1 se alguma peça falhar
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { getBounds } from '@gltf-transform/core';
import { MeshoptDecoder } from 'meshoptimizer';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const DIR = path.join(ROOT, 'assets/environment/models');
const BUDGETS = path.join(ROOT, 'assets/environment/budgets.json');

await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder });

const budgets = JSON.parse(fs.readFileSync(BUDGETS, 'utf8'));
const conv = budgets.conventions;
const file = path.join(DIR, budgets.file.name);
const problems = [];

if (!fs.existsSync(file)) problems.push(`falta ${budgets.file.name}`);
if (!fs.existsSync(file + '.js')) problems.push(`falta ${budgets.file.name}.js (o anfitrião do artefacto só serve .js)`);
const kb = Math.round(fs.statSync(file).size / 1024);
if (kb > budgets.file.maxKB) problems.push(`${budgets.file.name}: ${kb} KB > ${budgets.file.maxKB} KB`);

const doc = await io.read(file);
const root = doc.getRoot();
const used = root.listExtensionsUsed().map(e => e.extensionName).filter(e => !conv.extensionsAllowed.includes(e));
if (used.length) problems.push(`extensões não previstas: ${used.join(', ')}`);
for (const t of root.listTextures()) {
  const size = t.getSize();
  if (size && Math.max(...size) > conv.maxTexture) problems.push(`textura ${t.getName()} ${size.join('×')} > ${conv.maxTexture}`);
}

const facts = {};
const node = (name) => root.listNodes().find(n => n.getName() === name && n.getMesh());
const measure = (n) => {
  let tris = 0;
  const mats = new Set();
  for (const p of n.getMesh().listPrimitives()) {
    const idx = p.getIndices();
    tris += (idx ? idx.getCount() : p.getAttribute('POSITION').getCount()) / 3;
    mats.add(p.getMaterial());
  }
  const b = getBounds(n);
  return {
    tris, materials: [...mats], bounds: b,
    height: b.max[1] - b.min[1],
    width: Math.max(b.max[0] - b.min[0], b.max[2] - b.min[2]),
  };
};

for (const [id, spec] of Object.entries(budgets.pieces)) {
  const row = (facts[id] = {});
  const base = measure(node(`mapa_${id}_a_LOD0`) || { getMesh: () => ({ listPrimitives: () => [] }) });
  for (const [lod, maxTris] of Object.entries(spec.lods)) {
    const n = node(`mapa_${id}_a_${lod}`);
    if (!n) { problems.push(`${id}: falta o nó mapa_${id}_a_${lod}`); continue; }
    const m = measure(n);
    row[lod] = { tris: m.tris, kb: null, height: +m.height.toFixed(2), width: +m.width.toFixed(2) };
    if (m.tris > maxTris) problems.push(`${id} ${lod}: ${m.tris} triângulos > ${maxTris}`);
    if (m.materials.length > conv.maxMaterials) problems.push(`${id} ${lod}: ${m.materials.length} materiais > ${conv.maxMaterials}`);
    for (const n2 of n.getMesh().listPrimitives()) {
      if (n2.getMaterial() !== base.materials[0] && base.materials.length) problems.push(`${id} ${lod}: material diferente do LOD0 (a peça tem de partilhar um material)`);
    }
    if (Math.abs(m.bounds.min[1]) > 0.03) problems.push(`${id} ${lod}: a base não está no chão (y mínimo ${m.bounds.min[1].toFixed(3)})`);
    if (Math.abs((m.bounds.max[0] + m.bounds.min[0]) / 2) > 0.10) problems.push(`${id} ${lod}: pivot fora do centro em x`);
    if (Math.abs((m.bounds.max[2] + m.bounds.min[2]) / 2) > 0.10) problems.push(`${id} ${lod}: pivot fora do centro em z`);
    if (m.height < spec.height[0] || m.height > spec.height[1]) problems.push(`${id} ${lod}: altura ${m.height.toFixed(2)} m fora de ${spec.height}`);
    if (m.width < spec.footprint[0] || m.width > spec.footprint[1]) problems.push(`${id} ${lod}: largura ${m.width.toFixed(2)} m fora de ${spec.footprint}`);
    // a posição e a escala do nó vêm da quantização (KHR_mesh_quantization); uma rotação seria uma transformação por aplicar
    const rot = n.getRotation();
    if (rot.slice(0, 3).some(v => Math.abs(v) > 1e-4)) problems.push(`${id} ${lod}: rotação por aplicar no nó`);
    if (!n.getMesh().listPrimitives().every(p => p.getAttribute('TEXCOORD_0'))) problems.push(`${id} ${lod}: sem UVs`);
  }
  // o LOD1 tem de manter o contorno: alturas e larguras a menos de 4 % do LOD0
  const l0 = row.LOD0, l1 = row.LOD1;
  if (l0 && l1) {
    for (const key of ['height', 'width']) {
      const drift = Math.abs(l1[key] - l0[key]) / Math.max(l0[key], 1e-6);
      if (drift > 0.04) problems.push(`${id}: o ${key} do LOD1 afasta-se ${(drift * 100).toFixed(1)} % do LOD0 (popping)`);
    }
  }
}

console.log(`${budgets.file.name}: ${kb} KB, ${Object.keys(budgets.pieces).length} peças, texturas ${root.listTextures().map(t => t.getSize()?.join('×')).join(', ')}`);
for (const [id, row] of Object.entries(facts)) {
  const l0 = row.LOD0 || {}, l1 = row.LOD1 || {};
  console.log(`  ${id.padEnd(20)} LOD0 ${String(l0.tris ?? '?').padStart(4)} tri ${String(l0.height ?? '?').padStart(4)} m alto  LOD1 ${String(l1.tris ?? '?').padStart(4)} tri ${String(l1.height ?? '?').padStart(4)} m alto`);
}
if (problems.length) {
  console.log(`\n${problems.length} problema(s):`);
  for (const p of problems) console.log(`  FAIL ${p}`);
  process.exit(1);
}
console.log('ok: nomes, LODs, triângulos, pivot, tamanhos, materiais, texturas e contorno dentro dos orçamentos');
