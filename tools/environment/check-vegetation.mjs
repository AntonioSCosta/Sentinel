// Verifica a biblioteca de vegetação (assets/environment/models/vegetacao.glb) contra
// assets/environment/vegetation.json: nomes, LODs, triângulos, pivot, altura, largura, materiais, texturas,
// extensões, o alpha da folhagem e o contorno do LOD1.
// Observações, não juízos de gosto: a aparência aprova-se pelas capturas de art/environment/renders.
//   node tools/environment/check-vegetation.mjs          → sai com 1 se alguma peça falhar
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { NodeIO, getBounds } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const DIR = path.join(ROOT, 'assets/environment/models');
const BUDGETS = path.join(ROOT, 'assets/environment/vegetation.json');

const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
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

// cada material declarado: o alpha é MASK a 0,5 e dos dois lados, ou opaco; as texturas são as da lista
const materials = new Map(root.listMaterials().map(m => [m.getName(), m]));
for (const [name, spec] of Object.entries(budgets.materials)) {
  const m = materials.get(name);
  if (!m) { problems.push(`falta o material ${name}`); continue; }
  if (spec.alpha) {
    if (m.getAlphaMode() !== 'MASK') problems.push(`${name}: alpha ${m.getAlphaMode()} (a folha tem de ser MASK)`);
    if (Math.abs(m.getAlphaCutoff() - 0.5) > 1e-3) problems.push(`${name}: corte ${m.getAlphaCutoff()} (era 0,5)`);
    if (!m.getDoubleSided()) problems.push(`${name}: um só lado (a folha vê-se de trás)`);
  } else if (m.getAlphaMode() !== 'OPAQUE') {
    problems.push(`${name}: alpha ${m.getAlphaMode()} (era opaco)`);
  }
  const textures = [m.getBaseColorTexture(), m.getNormalTexture(), m.getMetallicRoughnessTexture()].filter(Boolean).map(t => t.getName());
  const missing = spec.maps.filter(n => !textures.includes(n));
  if (missing.length) problems.push(`${name}: sem as texturas ${missing.join(', ')}`);
}

const node = (name) => root.listNodes().find(n => n.getName() === name && n.getMesh());
const measure = (n) => {
  let tris = 0;
  const mats = new Set();
  for (const p of n.getMesh().listPrimitives()) {
    const idx = p.getIndices();
    tris += (idx ? idx.getCount() : p.getAttribute('POSITION').getCount()) / 3;
    mats.add(p.getMaterial()?.getName());
  }
  const b = getBounds(n);
  return {
    tris, materials: [...mats], bounds: b,
    height: b.max[1] - b.min[1],
    width: Math.max(b.max[0] - b.min[0], b.max[2] - b.min[2]),
  };
};

const facts = {};
for (const [id, spec] of Object.entries(budgets.pieces)) {
  const row = (facts[id] = {});
  if (!spec.materials) problems.push(`${id}: sem materiais declarados`);
  if (spec.materials.length > conv.maxMaterialsPerPiece) problems.push(`${id}: ${spec.materials.length} materiais > ${conv.maxMaterialsPerPiece}`);
  for (const [lod, maxTris] of Object.entries(spec.lods)) {
    const n = node(`mapa_${id}_a_${lod}`);
    if (!n) { problems.push(`${id}: falta o nó mapa_${id}_a_${lod}`); continue; }
    const m = measure(n);
    row[lod] = { tris: m.tris, height: +m.height.toFixed(2), width: +m.width.toFixed(2) };
    if (m.tris > maxTris) problems.push(`${id} ${lod}: ${m.tris} triângulos > ${maxTris}`);
    const extra = m.materials.filter(name => !spec.materials.includes(name));
    if (extra.length) problems.push(`${id} ${lod}: materiais não previstos ${extra.join(', ')}`);
    for (const p of n.getMesh().listPrimitives()) {
      if (!p.getAttribute('TEXCOORD_0')) problems.push(`${id} ${lod}: sem UVs`);
    }
    if (Math.abs(m.bounds.min[1]) > 0.03) problems.push(`${id} ${lod}: a base não está no chão (y mínimo ${m.bounds.min[1].toFixed(3)})`);
    if (Math.abs((m.bounds.max[0] + m.bounds.min[0]) / 2) > 0.10) problems.push(`${id} ${lod}: pivot fora do centro em x`);
    if (Math.abs((m.bounds.max[2] + m.bounds.min[2]) / 2) > 0.10) problems.push(`${id} ${lod}: pivot fora do centro em z`);
    if (m.height < spec.height[0] || m.height > spec.height[1]) problems.push(`${id} ${lod}: altura ${m.height.toFixed(2)} m fora de ${spec.height}`);
    if (m.width < spec.footprint[0] || m.width > spec.footprint[1]) problems.push(`${id} ${lod}: largura ${m.width.toFixed(2)} m fora de ${spec.footprint}`);
    // sem --no-compress a posição viria da quantização; aqui o nó só leva a posição (o .blend mostra lado a lado)
    const rot = n.getRotation();
    if (rot.slice(0, 3).some(v => Math.abs(v) > 1e-4)) problems.push(`${id} ${lod}: rotação por aplicar no nó`);
    const scale = n.getScale();
    if (scale.some(v => Math.abs(v - 1) > 1e-3)) problems.push(`${id} ${lod}: escala por aplicar no nó`);
  }
  // o LOD1 tem de manter o contorno: alturas e larguras a menos de 4 % do LOD0
  const l0 = row.LOD0, l1 = row.LOD1;
  if (l0 && l1) {
    for (const key of ['height', 'width']) {
      const drift = Math.abs(l1[key] - l0[key]) / Math.max(l0[key], 1e-6);
      if (drift > conv.lodDrift) problems.push(`${id}: o ${key} do LOD1 afasta-se ${(drift * 100).toFixed(1)} % do LOD0 (popping)`);
    }
  }
}

console.log(`${budgets.file.name}: ${kb} KB, ${Object.keys(budgets.pieces).length} peças, ${materials.size} materiais, texturas ${root.listTextures().map(t => t.getSize()?.join('×')).join(', ')}`);
for (const [id, row] of Object.entries(facts)) {
  const l0 = row.LOD0 || {}, l1 = row.LOD1 || {};
  console.log(`  ${id.padEnd(20)} LOD0 ${String(l0.tris ?? '?').padStart(5)} tri ${String(l0.height ?? '?').padStart(5)} m alto  LOD1 ${String(l1.tris ?? '?').padStart(4)} tri ${String(l1.height ?? '?').padStart(4)} m alto`);
}
if (problems.length) {
  console.log(`\n${problems.length} problema(s):`);
  for (const p of problems) console.log(`  FAIL ${p}`);
  process.exit(1);
}
console.log('ok: nomes, LODs, triângulos, pivot, tamanhos, materiais, texturas, alpha, lados e contorno dentro dos orçamentos');
