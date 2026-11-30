// Lusitanian environment assets: post-process the Blender GLBs (texture compression, prune, alpha/material conventions),
// measure them and write assets/lusitanian-environment/manifest.json. The manifest is the single source for the
// published triangle counts, LOD sizes, pivots, materials and texture budgets.
//
//   node tools/lusitanian-assets.mjs <rawGlbDir> [--out <modelsDir>]   post-process + manifest
//   node tools/lusitanian-assets.mjs --check                           verify the committed GLBs against the manifest
//   node tools/lusitanian-assets.mjs --manifest                        re-measure the committed GLBs only
//
// Each GLB holds two nodes, env_<id>_LOD0 and env_<id>_LOD1, pivoted on the ground (y = 0), facing +Z. No meshopt or
// quantisation: the files load in a stock Three.js GLTFLoader, in Godot 4 and in Blender with no decoder setup.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Matrix4, Quaternion, Vector3 } from 'three';
import { NodeIO } from '@gltf-transform/core';
import { dedup, prune } from '@gltf-transform/functions';
import sharp from 'sharp';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const MANIFEST = path.join(ROOT, 'assets/lusitanian-environment/manifest.json');
const MODELS = path.join(ROOT, 'assets/lusitanian-environment/models');

// Budgets: the six pieces stay cheap enough to instance by the hundred in a tactical diorama. `family` is the shared
// material/texture set; `alpha` marks foliage that is alpha-tested and therefore also alpha-tested in the shadow pass.
export const ASSETS = {
  cork_oak: {
    label: 'Cork oak (Quercus suber)', family: 'tree', maxTris: { LOD0: 2200, LOD1: 700 }, pivot: 'ground',
    materials: ['M_env_bark_cork', 'M_env_leaves'], alpha: true, tex: 1024,
  },
  iberian_oak: {
    label: 'Iberian oak (Quercus faginea)', family: 'tree', maxTris: { LOD0: 1600, LOD1: 520 }, pivot: 'ground',
    materials: ['M_env_bark_oak', 'M_env_leaves'], alpha: true, tex: 1024,
  },
  heather: {
    label: 'Heather clump (Erica / Calluna)', family: 'understory', maxTris: { LOD0: 800, LOD1: 260 }, pivot: 'ground',
    materials: ['M_env_understory'], alpha: true, tex: 1024,
  },
  fern: {
    label: 'Bracken fern (Pteridium aquilinum)', family: 'understory', maxTris: { LOD0: 400, LOD1: 140 }, pivot: 'ground',
    materials: ['M_env_understory'], alpha: true, tex: 1024,
  },
  granite_boulder: {
    label: 'Granite boulder', family: 'granite', maxTris: { LOD0: 1400, LOD1: 380 }, pivot: 'ground',
    materials: ['M_env_granite'], alpha: false, tex: 1024,
  },
  granite_outcrop: {
    label: 'Granite outcrop', family: 'granite', maxTris: { LOD0: 2400, LOD1: 620 }, pivot: 'ground',
    materials: ['M_env_granite'], alpha: false, tex: 1024,
  },
};

// Species and material conventions published for the engine side.
export const CONVENTIONS = {
  units: 'metre',
  up: '+Y (glTF)',
  front: '+Z (glTF) = -Y in Blender; trees and shrubs are radially symmetric, so front only matters for placement yaw',
  pivot: 'centre of the ground footprint, on the ground (y = 0)',
  lods: 'both levels in the same file: env_<id>_LOD0 and env_<id>_LOD1',
  instancing: 'one or two materials per mesh and no per-instance data: GLBs are ready for InstancedMesh / MultiMesh',
  alpha: 'leaf and shrub cards are alpha-masked (cutoff 0.4) and double-sided; bark and granite are opaque',
  extensions: 'none (no meshopt / quantisation / KTX2 decoder needed)',
  engine: 'engine-independent glTF 2.0; verified in Three.js and in Godot 4.7 headless import',
};

const round3 = (v) => +v.toFixed(3);
const boxSize = (b) => b.max.map((v, k) => round3(v - b.min[k]));
const lodDelta = (a, b) => {
  // largest dimension change between the two LOD bounds, as a fraction of the LOD0 size: the silhouette drift
  const sizeA = boxSize(a);
  return round3(Math.max(...sizeA.map((v, k) => Math.abs(b.max[k] - b.min[k] - v))) / Math.max(...sizeA));
};

const io = () => new NodeIO();

function nodeMatrix(node) {
  const [tx, ty, tz] = node.getTranslation();
  const [qx, qy, qz, qw] = node.getRotation();
  const [sx, sy, sz] = node.getScale();
  return new Matrix4().compose(new Vector3(tx, ty, tz), new Quaternion(qx, qy, qz, qw), new Vector3(sx, sy, sz));
}

function nodeStats(node) {
  let tris = 0;
  const mats = new Set();
  const mesh = node.getMesh();
  if (mesh) {
    for (const p of mesh.listPrimitives()) {
      const indices = p.getIndices();
      tris += (indices ? indices.getCount() : p.getAttribute('POSITION').getCount()) / 3;
      const m = p.getMaterial();
      if (m) mats.add(m.getName());
    }
  }
  for (const c of node.listChildren()) {
    const s = nodeStats(c);
    tris += s.tris;
    for (const m of s.mats) mats.add(m);
  }
  return { tris, mats };
}

/** Average x/z of the vertices within 6 cm of the ground: where the piece actually stands, independent of its crown. */
function groundCentroid(node) {
  let sx = 0, sz = 0, n = 0;
  const visit = (n2, parent) => {
    const m = parent.clone().multiply(nodeMatrix(n2));
    const mesh = n2.getMesh();
    if (mesh) {
      for (const p of mesh.listPrimitives()) {
        const pos = p.getAttribute('POSITION');
        if (!pos) continue;
        for (let i = 0; i < pos.getCount(); i++) {
          const v = new Vector3(pos.getElement(i, [])).applyMatrix4(m);
          if (v.y <= 0.06) { sx += v.x; sz += v.z; n++; }
        }
      }
    }
    for (const c of n2.listChildren()) visit(c, m);
  };
  visit(node, new Matrix4());
  return n ? [round3(sx / n), round3(sz / n)] : [0, 0];
}

function subtreeBounds(node) {
  const box = { min: [Infinity, Infinity, Infinity], max: [-Infinity, -Infinity, -Infinity] };
  const visit = (n, parent) => {
    const m = parent.clone().multiply(nodeMatrix(n));
    const mesh = n.getMesh();
    if (mesh) {
      for (const p of mesh.listPrimitives()) {
        const acc = p.getAttribute('POSITION');
        if (!acc) continue;
        const lo = acc.getMin([]);
        const hi = acc.getMax([]);
        for (let i = 0; i < 8; i++) {
          const v = new Vector3(i & 1 ? hi[0] : lo[0], i & 2 ? hi[1] : lo[1], i & 4 ? hi[2] : lo[2]).applyMatrix4(m);
          for (let k = 0; k < 3; k++) {
            box.min[k] = Math.min(box.min[k], v.getComponent(k));
            box.max[k] = Math.max(box.max[k], v.getComponent(k));
          }
        }
      }
    }
    for (const c of n.listChildren()) visit(c, m);
  };
  visit(node, new Matrix4());
  return box;
}

/** Alpha-tested foliage is forced to MASK + doubleSided; bark and granite stay opaque and single-sided. */
function setMaterialConventions(doc, spec) {
  const root = doc.getRoot();
  const alphaNames = new Set(spec.alpha ? ['M_env_leaves', 'M_env_understory'] : []);
  for (const mat of root.listMaterials()) {
    const alpha = alphaNames.has(mat.getName());
    mat.setAlphaMode(alpha ? 'MASK' : 'OPAQUE');
    if (alpha) mat.setAlphaCutoff(0.4);
    mat.setDoubleSided(alpha);
    mat.setMetallicFactor(0);
    if (!mat.getRoughnessFactor() || mat.getRoughnessFactor() < 0.4) mat.setRoughnessFactor(alpha ? 0.78 : 0.9);
  }
}

async function measure(file, id, spec) {
  const doc = await io().read(file);
  const root = doc.getRoot();
  const lods = {};
  const problems = [];
  for (const lod of ['LOD0', 'LOD1']) {
    const node = root.listNodes().find((n) => n.getName() === `env_${id}_${lod}`);
    if (!node) { problems.push(`missing node env_${id}_${lod}`); continue; }
    const stats = nodeStats(node);
    const b = subtreeBounds(node);
    const bounds = { min: b.min.map((v) => round3(v)), max: b.max.map((v) => round3(v)) };
    const entry = {
      triangles: stats.tris,
      materials: [...stats.mats].sort(),
      bounds,
      size: boxSize(b),
      groundCentroid: groundCentroid(node),
    };
    lods[lod] = entry;
    if (stats.tris > spec.maxTris[lod]) problems.push(`${lod}: ${stats.tris} tris > budget ${spec.maxTris[lod]}`);
    if (spec.pivot === 'ground') {
      if (Math.abs(b.min[1]) > 0.012) problems.push(`${lod}: base is not on the ground (min y ${b.min[1].toFixed(3)})`);
      const c = entry.groundCentroid;
      if (Math.abs(c[0]) > 0.3 || Math.abs(c[2]) > 0.3) problems.push(`${lod}: ground footprint centroid off the pivot (${c.join(', ')})`);
    }
    const names = stats.mats;
    if (names.size < 1 || names.size > 2) problems.push(`${lod}: ${names.size} materials (expected 1 for shrubs/rocks, 2 for trees)`);
    for (const want of spec.materials) if (!names.has(want)) problems.push(`${lod}: missing material ${want}`);
  }
  const textures = [];
  for (const t of root.listTextures()) {
    const img = t.getImage();
    let width = null;
    let height = null;
    if (img) {
      const meta = await sharp(img).metadata();
      width = meta.width;
      height = meta.height;
    }
    textures.push({ name: t.getName(), width, height, mime: t.getMimeType(), bytes: img ? img.byteLength : null });
    if (width && Math.max(width, height) > spec.tex) problems.push(`texture ${t.getName()} is ${width}x${height} > ${spec.tex}`);
  }
  const extensions = root.listExtensionsUsed().map((e) => e.extensionName);
  if (extensions.length) problems.push(`unexpected extensions: ${extensions.join(', ')}`);
  const alphaMode = root.listMaterials().map((m) => [m.getName(), m.getAlphaMode(), m.getDoubleSided()]);
  const delta = lods.LOD0 && lods.LOD1
    ? lodDelta(lods.LOD0.bounds, lods.LOD1.bounds) : null;
  return {
    file: path.basename(file), bytes: fs.statSync(file).size, family: spec.family, alpha: spec.alpha, lods,
    materials: alphaMode.map(([name, mode, doubleSided]) => ({ name, alphaMode: mode, doubleSided })),
    textures, extensions, lodSilhouetteDelta: delta, problems,
  };
}

async function build(rawDir) {
  fs.mkdirSync(MODELS, { recursive: true });
  const manifest = {
    collection: 'lusitanian-environment',
    description: 'Six stylised-realistic Lusitanian environment prototypes (cork oak, Iberian oak, heather, bracken, granite boulder, granite outcrop) for the tactical diorama art direction.',
    conventions: CONVENTIONS,
    materials: {
      'M_env_bark_cork': { family: 'tree', surfaces: 'cork oak bark', opaque: true },
      'M_env_bark_oak': { family: 'tree', surfaces: 'Iberian oak bark', opaque: true },
      'M_env_leaves': { family: 'tree', surfaces: 'cork oak and Iberian oak leaf sprays', opaque: false, alphaCutoff: 0.4 },
      'M_env_understory': { family: 'understory', surfaces: 'heather and bracken cards', opaque: false, alphaCutoff: 0.4 },
      'M_env_granite': { family: 'granite', surfaces: 'boulder and outcrop', opaque: true },
    },
    textures: null,
    assets: {},
  };
  let failed = 0;
  for (const [id, spec] of Object.entries(ASSETS)) {
    const raw = path.join(rawDir, `${id}.glb`);
    if (!fs.existsSync(raw)) { console.error(`missing raw GLB ${raw}`); process.exit(1); }
    const doc = await io().read(raw);
    setMaterialConventions(doc, spec);
    await doc.transform(dedup(), prune());
    // texture budget: palette PNG for the alpha cut-outs, JPEG for the opaque bark/granite/normal maps, resized to cap
    for (const tex of doc.getRoot().listTextures()) {
      const image = tex.getImage();
      if (!image) continue;
      const meta = await sharp(image).metadata();
      if (!meta.width || !meta.height) continue;
      let pipe = sharp(image);
      if (Math.max(meta.width, meta.height) > spec.tex) {
        pipe = pipe.resize({ width: spec.tex, height: spec.tex, fit: 'inside' });
      }
      if (meta.hasAlpha) {
        tex.setImage(await pipe.png({ compressionLevel: 9, palette: true, quality: 92, effort: 8 }).toBuffer());
        tex.setMimeType('image/png');
      } else {
        tex.setImage(await pipe.jpeg({ quality: 92, mozjpeg: true }).toBuffer());
        tex.setMimeType('image/jpeg');
      }
    }
    const out = path.join(MODELS, `${id}.glb`);
    await io().write(out, doc);
    const facts = await measure(out, id, spec);
    manifest.assets[id] = { label: spec.label, maxTris: spec.maxTris, pivot: spec.pivot, ...facts };
    const flag = facts.problems.length ? 'FAIL' : 'ok  ';
    const lods = Object.entries(facts.lods).map(([k, v]) => `${k} ${v.triangles} tri`).join(', ');
    console.log(`${flag} ${id.padEnd(16)} ${lods}  ${(facts.bytes / 1024).toFixed(0)} KB  lodΔ ${(facts.lodSilhouetteDelta * 100).toFixed(1)}%`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  // texture inventory: shared across the family, so the engine loads each once
  const textureSets = {};
  for (const [id, a] of Object.entries(manifest.assets)) {
    for (const t of a.textures) {
      const key = t.name;
      textureSets[key] ??= { size: t.size, mime: t.mime, usedBy: [] };
      textureSets[key].usedBy.push(id);
    }
  }
    manifest.textures = textureSets;
  manifest.totals = {
    assets: Object.keys(manifest.assets).length,
    trianglesLOD0: Object.values(manifest.assets).reduce((n, a) => n + a.lods.LOD0.triangles, 0),
    trianglesLOD1: Object.values(manifest.assets).reduce((n, a) => n + a.lods.LOD1.triangles, 0),
    bytes: Object.values(manifest.assets).reduce((n, a) => n + a.bytes, 0),
    materials: Object.keys(manifest.materials).length,
  };
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  console.log(`totals: ${manifest.totals.trianglesLOD0} tri LOD0 / ${manifest.totals.trianglesLOD1} tri LOD1, ` +
    `${(manifest.totals.bytes / 1024 / 1024).toFixed(2)} MB, ${manifest.totals.materials} materials`);
  console.log('manifest:', path.relative(ROOT, MANIFEST));
  process.exit(failed ? 1 : 0);
}

async function refreshManifest() {
  const manifest = JSON.parse(fs.readFileSync(MANIFEST, 'utf8'));
  let failed = 0;
  for (const [id, spec] of Object.entries(ASSETS)) {
    const facts = await measure(path.join(MODELS, `${id}.glb`), id, spec);
    manifest.assets[id] = { ...manifest.assets[id], ...facts };
    delete manifest.assets[id].problems;
    for (const p of facts.problems) console.log(`FAIL ${id}: ${p}`);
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
  let tris0 = 0;
  let tris1 = 0;
  for (const [id, spec] of Object.entries(ASSETS)) {
    const file = path.join(MODELS, `${id}.glb`);
    if (!fs.existsSync(file)) { console.log(`FAIL ${id}: missing ${path.relative(ROOT, file)}`); failed++; continue; }
    const facts = await measure(file, id, spec);
    const published = manifest.assets[id];
    for (const lod of ['LOD0', 'LOD1']) {
      if (published?.lods?.[lod]?.triangles !== facts.lods[lod]?.triangles) facts.problems.push(`${lod}: triangle count differs from the manifest`);
      if (published?.lods?.[lod]?.size && facts.lods[lod]?.size) {
        const drift = Math.max(...facts.lods[lod].size.map((v, i) => Math.abs(v - published.lods[lod].size[i])));
        if (drift > 0.003) facts.problems.push(`${lod}: size differs from the manifest by ${drift.toFixed(3)} m`);
      }
    }
    tris0 += facts.lods.LOD0?.triangles ?? 0;
    tris1 += facts.lods.LOD1?.triangles ?? 0;
    const flag = facts.problems.length ? 'FAIL' : 'ok  ';
    console.log(`${flag} ${id.padEnd(16)} ${Object.entries(facts.lods).map(([k, v]) => `${k} ${v.triangles} tri`).join(', ')}  ` +
      `${(facts.bytes / 1024).toFixed(0)} KB  lodΔ ${(facts.lodSilhouetteDelta * 100).toFixed(1)}%`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  console.log(`ok   totals            ${tris0} tri LOD0 / ${tris1} tri LOD1`);
  process.exit(failed ? 1 : 0);
}

const args = process.argv.slice(2);
if (args[0] === '--check') await check();
else if (args[0] === '--manifest') await refreshManifest();
else if (args[0]) await build(args[0]);
else { console.error('usage: node tools/lusitanian-assets.mjs <rawGlbDir> | --manifest | --check'); process.exit(2); }
