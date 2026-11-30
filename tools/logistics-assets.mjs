// Roman logistics assets: post-process the Blender GLBs (texture compression, dedup, prune, weld), measure them and
// write assets/roman-logistics/manifest.json. The manifest is the single source for the documented triangle counts.
//
//   node tools/logistics-assets.mjs <rawGlbDir> [--out <modelsDir>]   post-process + manifest
//   node tools/logistics-assets.mjs --check                           verify the committed GLBs against the manifest
//
// Each GLB holds two nodes, log_<id>_LOD0 and log_<id>_LOD1, at the origin. No meshopt/quantisation extensions: the
// files load in a stock Three.js GLTFLoader (and in Blender, gltf-viewer, etc.) with no decoder setup.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { NodeIO, getBounds } from '@gltf-transform/core';
import { dedup, prune, weld, textureCompress } from '@gltf-transform/functions';
import sharp from 'sharp';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const MANIFEST = path.join(ROOT, 'assets/roman-logistics/manifest.json');
const MODELS = path.join(ROOT, 'assets/roman-logistics/models');

// Budgets and conventions. Triangle counts are per LOD node; the cart budget is the one in the brief (1,500-2,500 for
// the loaded cart, animals excluded).
export const PIECES = {
  cart: { label: 'Two-wheeled plaustrum, loaded', maxTris: { LOD0: 2500, LOD1: 1200 }, pivot: 'ground', tex: 1024 },
  wheel: { label: 'Spoked, iron-tyred wheel (modular)', maxTris: { LOD0: 600, LOD1: 350 }, pivot: 'hub', tex: 512 },
  sack_grain: { label: 'Grain sack', maxTris: { LOD0: 250, LOD1: 120 }, pivot: 'ground', tex: 512 },
  amphora_dressel1: { label: 'Dressel 1A wine amphora', maxTris: { LOD0: 300, LOD1: 140 }, pivot: 'ground', tex: 512 },
  crate: { label: 'Plank crate', maxTris: { LOD0: 150, LOD1: 40 }, pivot: 'ground', tex: 512 },
  rope_coil: { label: 'Coiled rope', maxTris: { LOD0: 220, LOD1: 120 }, pivot: 'centre', tex: 512 },
};
const MAX_TEXTURE = 1024;
const MAX_MATERIALS = 1;

const io = () => new NodeIO().registerExtensions([]);

async function measure(file, id, spec) {
  const doc = await io().read(file);
  const root = doc.getRoot();
  const lods = {};
  const problems = [];
  for (const lod of ['LOD0', 'LOD1']) {
    const node = root.listNodes().find((n) => n.getName() === `log_${id}_${lod}`);
    if (!node) { problems.push(`missing node log_${id}_${lod}`); continue; }
    const mesh = node.getMesh();
    let tris = 0;
    const mats = new Set();
    for (const p of mesh.listPrimitives()) {
      const indices = p.getIndices();
      tris += (indices ? indices.getCount() : p.getAttribute('POSITION').getCount()) / 3;
      mats.add(p.getMaterial()?.getName() ?? '(none)');
    }
    const b = getBounds(node);
    const bounds = {
      min: b.min.map((v) => +v.toFixed(3)),
      max: b.max.map((v) => +v.toFixed(3)),
    };
    lods[lod] = {
      triangles: tris,
      materials: [...mats],
      bounds,
      size: [b.max[0] - b.min[0], b.max[1] - b.min[1], b.max[2] - b.min[2]].map((v) => +v.toFixed(3)),
    };
    if (tris > spec.maxTris[lod]) problems.push(`${lod}: ${tris} tris > budget ${spec.maxTris[lod]}`);
    if (mats.size > MAX_MATERIALS) problems.push(`${lod}: ${mats.size} materials > ${MAX_MATERIALS}`);
    if (spec.pivot === 'ground') {
      if (Math.abs(b.min[1]) > 0.01) problems.push(`${lod}: base is not on the ground (min y ${b.min[1].toFixed(3)})`);
      if (Math.abs((b.max[0] + b.min[0]) / 2) > 0.02) problems.push(`${lod}: pivot off centre in x`);
    } else if (spec.pivot === 'hub') {
      if (Math.abs((b.max[1] + b.min[1]) / 2) > 0.01) problems.push(`${lod}: hub pivot off centre in y`);
    } else if (spec.pivot === 'centre') {
      if (Math.abs(b.min[1] + b.max[1]) > 0.02) problems.push(`${lod}: pivot is not the centre of the piece`);
    }
  }
  const textures = root.listTextures().map((t) => ({ name: t.getName(), size: t.getSize()?.join('x'), mime: t.getMimeType() }));
  for (const t of root.listTextures()) {
    const s = t.getSize();
    if (s && Math.max(...s) > spec.tex) problems.push(`texture ${t.getName()} is ${s.join('x')} > ${spec.tex}`);
  }
  const extensions = root.listExtensionsUsed().map((e) => e.extensionName);
  if (extensions.length) problems.push(`unexpected extensions: ${extensions.join(', ')}`);
  return {
    file: path.basename(file),
    bytes: fs.statSync(file).size,
    lods,
    textures,
    extensions,
    problems,
  };
}

async function build(rawDir) {
  fs.mkdirSync(MODELS, { recursive: true });
  const manifest = {
    collection: 'roman-logistics',
    description: 'Roman Republican supply convoy assets (Lusitanian Wars, 2nd century BCE), modelled in Blender.',
    units: 'metre',
    conventions: {
      up: '+Y (glTF)',
      front: '+Z (glTF) = -Y in Blender',
      pivot: 'centre of the footprint on the ground (y = 0); the wheel pivots at the hub centre',
      lods: 'both LOD nodes are in the same file: log_<id>_LOD0 and log_<id>_LOD1',
      maxTexture: '1024 (cart), 512 (props)',
      maxMaterials: MAX_MATERIALS,
      extensions: 'none (no meshopt / quantisation decoder needed)',
    },
    pieces: {},
  };
  let failed = 0;
  for (const [id, spec] of Object.entries(PIECES)) {
    const raw = path.join(rawDir, `${id}.glb`);
    if (!fs.existsSync(raw)) { console.error(`missing raw GLB ${raw}`); process.exit(1); }
    const doc = await io().read(raw);
    await doc.transform(
      dedup(), prune(), weld(),
      textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [spec.tex, spec.tex], quality: 90 }),
    );
    const out = path.join(MODELS, `${id}.glb`);
    await io().write(out, doc);
    const facts = await measure(out, id, spec);
    manifest.pieces[id] = { label: spec.label, ...facts, maxTris: spec.maxTris, pivot: spec.pivot };
    const flag = facts.problems.length ? 'FAIL' : 'ok  ';
    const lods = Object.entries(facts.lods).map(([k, v]) => `${k} ${v.triangles} tri`).join(', ');
    console.log(`${flag} ${id.padEnd(18)} ${lods}  ${(facts.bytes / 1024).toFixed(0)} KB`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  console.log('manifest:', path.relative(ROOT, MANIFEST));
  process.exit(failed ? 1 : 0);
}

async function check() {
  if (!fs.existsSync(MANIFEST)) { console.error('no manifest; run the build first'); process.exit(1); }
  const manifest = JSON.parse(fs.readFileSync(MANIFEST, 'utf8'));
  let failed = 0;
  for (const [id, spec] of Object.entries(PIECES)) {
    const file = path.join(MODELS, `${id}.glb`);
    if (!fs.existsSync(file)) { console.log(`FAIL ${id}: missing ${path.relative(ROOT, file)}`); failed++; continue; }
    const facts = await measure(file, id, spec);
    const manifestPiece = manifest.pieces[id];
    const drift = Object.keys(facts.lods).some((lod) => manifestPiece?.lods?.[lod]?.triangles !== facts.lods[lod].triangles);
    if (drift) facts.problems.push('triangle count differs from the manifest (re-run the build)');
    const flag = facts.problems.length ? 'FAIL' : 'ok  ';
    console.log(`${flag} ${id.padEnd(18)} ${Object.entries(facts.lods).map(([k, v]) => `${k} ${v.triangles} tri`).join(', ')}  ${(facts.bytes / 1024).toFixed(0)} KB`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  process.exit(failed ? 1 : 0);
}

const args = process.argv.slice(2);
if (args[0] === '--check') await check();
else if (args[0]) await build(args[0]);
else { console.error('usage: node tools/logistics-assets.mjs <rawGlbDir> | --check'); process.exit(2); }
