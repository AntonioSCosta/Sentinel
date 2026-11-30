// Roman logistics assets: post-process the Blender GLBs (texture compression, dedup, prune, weld), measure them and
// write assets/roman-logistics/manifest.json. The manifest is the single source for the documented triangle counts,
// part nodes and hitch transforms.
//
//   node tools/logistics-assets.mjs <rawGlbDir> [--out <modelsDir>]   post-process + manifest
//   node tools/logistics-assets.mjs --check                           verify the committed GLBs against the manifest
//
// Each GLB holds two nodes, log_<id>_LOD0 and log_<id>_LOD1. The cart keeps its wheels and cargo as child nodes, and
// the ox is skinned to one skeleton shared by both LODs. No meshopt/quantisation extensions: the files load in a
// stock Three.js GLTFLoader (and in Blender, Godot, gltf-viewer, ...) with no decoder setup.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Matrix4, Quaternion, Vector3 } from 'three';
import { NodeIO } from '@gltf-transform/core';
import { dedup, prune, weld, textureCompress } from '@gltf-transform/functions';
import sharp from 'sharp';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const MANIFEST = path.join(ROOT, 'assets/roman-logistics/manifest.json');
const MODELS = path.join(ROOT, 'assets/roman-logistics/models');

// Budgets and conventions. Triangle counts cover each LOD's whole subtree (cart body + wheels + cargo).
export const PIECES = {
  cart: { label: 'Two-wheeled plaustrum, loaded', maxTris: { LOD0: 2500, LOD1: 1200 }, pivot: 'ground', tex: 1024, parts: true },
  yoke: { label: 'Draft yoke for a pair of oxen', maxTris: { LOD0: 600, LOD1: 300 }, pivot: 'ring', tex: 512 },
  wheel: { label: 'Spoked, iron-tyred wheel (modular)', maxTris: { LOD0: 600, LOD1: 350 }, pivot: 'hub', tex: 512 },
  sack_grain: { label: 'Grain sack', maxTris: { LOD0: 250, LOD1: 120 }, pivot: 'ground', tex: 512 },
  amphora_dressel1: { label: 'Dressel 1A wine amphora', maxTris: { LOD0: 300, LOD1: 140 }, pivot: 'ground', tex: 512 },
  crate: { label: 'Plank crate', maxTris: { LOD0: 150, LOD1: 40 }, pivot: 'ground', tex: 512 },
  rope_coil: { label: 'Coiled rope', maxTris: { LOD0: 220, LOD1: 120 }, pivot: 'centre', tex: 512 },
  ox: { label: 'Draft ox (rigged, Idle/Walk)', maxTris: { LOD0: 2500, LOD1: 1200 }, pivot: 'ground', tex: 1024, rigged: true },
};
const MAX_MATERIALS = 1;

// Where the pieces meet when the team is hitched. These are the transforms the preview page uses and the numbers the
// manifest publishes for gameplay code; they assume the cart at the origin facing +Z.
const HITCH = {
  cart: { drawbarTip: [0, 0.897, 2.975], wheelRadius: 0.462, wheelAxle: 'X' },
  yoke: { position: [0, 0.897, 2.975], rotation: [0, 0, 0] },
  ox: { left: [-0.52, 0, 2.325], right: [0.52, 0, 2.325], rotation: [0, 0, 0], facing: '+Z' },
  note: 'The yoke pivot is its coupling ring, which meets the cart drawbar tip. Each ox stands 0.65 m behind the ' +
    'yoke with its neck under the beam. Positions are the node translations used by roman-logistics.html.',
};

// The presentation convoy assembled from the same pieces: three hitched carts, each with two oxen under one yoke, and an
// escort of eight legionaries behind the last cart. Published so gameplay code can lay the convoy out without guessing.
const CONVOY = {
  carts: 3,
  oxenPerCart: 2,
  spacing: 9.0,
  escort: { count: 8, files: 2, ranks: 4, gapBehindCart: 3.2, fileGap: 1.15, rankGap: 1.15, firstRankBack: 1.2 },
};

const round3 = (v) => +v.toFixed(3);
const boxShift = (b, t) => ({
  min: b.min.map((v, i) => round3(v + t[i])),
  max: b.max.map((v, i) => round3(v + t[i])),
});
const boxUnion = (list) => ({
  min: [0, 1, 2].map((k) => round3(Math.min(...list.map((b) => b.min[k])))),
  max: [0, 1, 2].map((k) => round3(Math.max(...list.map((b) => b.max[k])))),
});
const boxSize = (b) => b.max.map((v, k) => round3(v - b.min[k]));

/** Assembled dimensions of one hitched unit and of the three-cart convoy, from the measured piece bounds. */
function convoyFacts(pieces) {
  const facts = {
    carts: CONVOY.carts,
    oxenPerCart: CONVOY.oxenPerCart,
    spacing: CONVOY.spacing,
    escort: { ...CONVOY.escort },
    unit: {},
    line: {},
    triangles: {},
    note: 'unit = one cart (drawbar tip included) + yoke at hitch.yoke + both oxen at hitch.ox, facing +Z. line = three ' +
      'such units on one tangent, ground pivots spacing apart. The escort follows the last cart on the same heading.',
  };
  for (const lod of ['LOD0', 'LOD1']) {
    const ox = pieces.ox.lods[lod].bounds;
    const unit = boxUnion([
      pieces.cart.lods[lod].bounds,
      boxShift(pieces.yoke.lods[lod].bounds, HITCH.yoke.position),
      boxShift(ox, HITCH.ox.left),
      boxShift(ox, HITCH.ox.right),
    ]);
    const size = boxSize(unit);
    facts.unit[lod] = { bounds: unit, size };
    facts.line[lod] = { size: [size[0], size[1], round3(size[2] + (CONVOY.carts - 1) * CONVOY.spacing)] };
    facts.triangles[lod] = CONVOY.carts * (pieces.cart.lods[lod].triangles + pieces.yoke.lods[lod].triangles + 2 * pieces.ox.lods[lod].triangles);
  }
  return facts;
}

const io = () => new NodeIO();

function nodeMatrix(node) {
  const [tx, ty, tz] = node.getTranslation();
  const [qx, qy, qz, qw] = node.getRotation();
  const [sx, sy, sz] = node.getScale();
  return new Matrix4().compose(new Vector3(tx, ty, tz), new Quaternion(qx, qy, qz, qw), new Vector3(sx, sy, sz));
}

function worldMatrix(node) {
  const chain = [];
  for (let n = node; n; n = n.getParentNode()) chain.unshift(n);
  return chain.reduce((m, n) => m.multiply(nodeMatrix(n)), new Matrix4());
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
  const parts = [];
  for (const c of node.listChildren()) {
    const s = nodeStats(c);
    tris += s.tris;
    for (const m of s.mats) mats.add(m);
    parts.push({
      name: c.getName(),
      triangles: s.tris,
      translation: c.getTranslation().map((v) => +v.toFixed(3)),
      children: s.parts,
    });
  }
  return { tris, mats, parts };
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

async function measure(file, id, spec) {
  const doc = await io().read(file);
  const root = doc.getRoot();
  const lods = {};
  const problems = [];
  for (const lod of ['LOD0', 'LOD1']) {
    const node = root.listNodes().find((n) => n.getName() === `log_${id}_${lod}`);
    if (!node) { problems.push(`missing node log_${id}_${lod}`); continue; }
    const stats = nodeStats(node);
    const b = subtreeBounds(node);
    const bounds = { min: b.min.map((v) => +v.toFixed(3)), max: b.max.map((v) => +v.toFixed(3)) };
    const entry = {
      triangles: stats.tris,
      materials: [...stats.mats],
      bounds,
      size: [b.max[0] - b.min[0], b.max[1] - b.min[1], b.max[2] - b.min[2]].map((v) => +v.toFixed(3)),
    };
    if (spec.parts && stats.parts.length) entry.parts = stats.parts;
    lods[lod] = entry;
    if (stats.tris > spec.maxTris[lod]) problems.push(`${lod}: ${stats.tris} tris > budget ${spec.maxTris[lod]}`);
    if (stats.mats.size > MAX_MATERIALS) problems.push(`${lod}: ${stats.mats.size} materials > ${MAX_MATERIALS}`);
    if (spec.pivot === 'ground') {
      if (Math.abs(b.min[1]) > 0.012) problems.push(`${lod}: base is not on the ground (min y ${b.min[1].toFixed(3)})`);
      if (Math.abs((b.max[0] + b.min[0]) / 2) > 0.2) problems.push(`${lod}: pivot far off centre in x`);
    } else if (spec.pivot === 'hub') {
      if (Math.abs((b.max[1] + b.min[1]) / 2) > 0.01) problems.push(`${lod}: hub pivot off centre in y`);
    } else if (spec.pivot === 'centre') {
      if (Math.abs(b.min[1] + b.max[1]) > 0.02) problems.push(`${lod}: pivot is not the centre of the piece`);
    } else if (spec.pivot === 'ring') {
      // the ring's centre is the origin, so its torus dips ~55 mm below it
      if (b.min[1] > 0.01 || b.min[1] < -0.07) problems.push(`${lod}: coupling ring is not centred on the origin (min y ${b.min[1].toFixed(3)})`);
    }
  }
  const textures = root.listTextures().map((t) => ({ name: t.getName(), size: t.getSize()?.join('x'), mime: t.getMimeType() }));
  for (const t of root.listTextures()) {
    const s = t.getSize();
    if (s && Math.max(...s) > spec.tex) problems.push(`texture ${t.getName()} is ${s.join('x')} > ${spec.tex}`);
  }
  const extensions = root.listExtensionsUsed().map((e) => e.extensionName);
  if (extensions.length) problems.push(`unexpected extensions: ${extensions.join(', ')}`);

  const rig = { skins: root.listSkins().length, animations: root.listAnimations().map((a) => a.getName()) };
  if (spec.rigged) {
    if (rig.skins < 1) problems.push('no skin: the ox must stay rigged');
    const joints = root.listSkins().flatMap((s) => s.listJoints()).length;
    rig.joints = joints;
    if (joints < 12) problems.push(`skeleton has only ${joints} joints`);
    for (const want of ['Idle', 'Walk']) {
      if (!rig.animations.includes(want)) problems.push(`missing "${want}" animation`);
    }
  }
  return { file: path.basename(file), bytes: fs.statSync(file).size, lods, textures, rig, extensions, problems };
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
      pivot: 'ground footprint centre (y = 0); wheel at the hub; yoke at its coupling ring; rope at its centre',
      lods: 'both LOD nodes are in the same file: log_<id>_LOD0 and log_<id>_LOD1',
      maxTexture: '1024 (cart, ox), 512 (props)',
      maxMaterials: MAX_MATERIALS,
      extensions: 'none (no meshopt / quantisation decoder needed)',
      engine: 'engine-independent glTF 2.0; verified in Three.js, imports without extra steps in Godot 4 and Unity',
    },
    hitch: HITCH,
    convoy: null,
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
    console.log(`${flag} ${id.padEnd(18)} ${lods}  ${(facts.bytes / 1024).toFixed(0)} KB${spec.rigged ? `  ${facts.rig.joints} joints ${facts.rig.animations.join('/')}` : ''}`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  manifest.convoy = convoyFacts(manifest.pieces);
  for (const lod of ['LOD0', 'LOD1']) {
    const c = manifest.convoy;
    console.log(`     convoy ${lod}: unit ${c.unit[lod].size.map((v) => v.toFixed(2)).join(' × ')} m, ` +
      `line ${c.line[lod].size.map((v) => v.toFixed(2)).join(' × ')} m, ${c.triangles[lod]} tri`);
  }
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  console.log('manifest:', path.relative(ROOT, MANIFEST));
  process.exit(failed ? 1 : 0);
}

/** Re-measure the committed GLBs and rewrite only the measured facts, hitch and convoy blocks of the manifest. */
async function refreshManifest() {
  const manifest = JSON.parse(fs.readFileSync(MANIFEST, 'utf8'));
  let failed = 0;
  for (const [id, spec] of Object.entries(PIECES)) {
    const facts = await measure(path.join(MODELS, `${id}.glb`), id, spec);
    manifest.pieces[id] = { ...manifest.pieces[id], ...facts };
    delete manifest.pieces[id].problems;
    for (const p of facts.problems) console.log(`FAIL ${id}: ${p}`);
    failed += facts.problems.length ? 1 : 0;
  }
  manifest.hitch = HITCH;
  manifest.convoy = convoyFacts(manifest.pieces);
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  for (const lod of ['LOD0', 'LOD1']) {
    const c = manifest.convoy;
    console.log(`     convoy ${lod}: unit ${c.unit[lod].size.map((v) => v.toFixed(2)).join(' × ')} m, ` +
      `line ${c.line[lod].size.map((v) => v.toFixed(2)).join(' × ')} m, ${c.triangles[lod]} tri`);
  }
  console.log('manifest:', path.relative(ROOT, MANIFEST));
  process.exit(failed ? 1 : 0);
}

async function check() {
  if (!fs.existsSync(MANIFEST)) { console.error('no manifest; run the build first'); process.exit(1); }
  const manifest = JSON.parse(fs.readFileSync(MANIFEST, 'utf8'));
  let failed = 0;
  const pieces = {};
  for (const [id, spec] of Object.entries(PIECES)) {
    const file = path.join(MODELS, `${id}.glb`);
    if (!fs.existsSync(file)) { console.log(`FAIL ${id}: missing ${path.relative(ROOT, file)}`); failed++; continue; }
    const facts = await measure(file, id, spec);
    pieces[id] = facts;
    const manifestPiece = manifest.pieces[id];
    const drift = Object.keys(facts.lods).some((lod) => manifestPiece?.lods?.[lod]?.triangles !== facts.lods[lod].triangles);
    if (drift) facts.problems.push('triangle count differs from the manifest (re-run the build)');
    const flag = facts.problems.length ? 'FAIL' : 'ok  ';
    console.log(`${flag} ${id.padEnd(18)} ${Object.entries(facts.lods).map(([k, v]) => `${k} ${v.triangles} tri`).join(', ')}  ${(facts.bytes / 1024).toFixed(0)} KB`);
    for (const p of facts.problems) console.log('     - ' + p);
    failed += facts.problems.length ? 1 : 0;
  }
  // convoy: recompute from the files just measured and hold the manifest to it
  const expected = Object.keys(pieces).length === Object.keys(PIECES).length ? convoyFacts(pieces) : null;
  const got = manifest.convoy;
  if (!expected) { console.log('FAIL convoy: pieces missing, cannot assemble'); failed++; }
  else if (!got) { console.log('FAIL convoy: manifest has no convoy block (run --manifest)'); failed++; }
  else {
    for (const lod of ['LOD0', 'LOD1']) {
      const drift = Math.max(...expected.unit[lod].size.map((v, i) => Math.abs(v - got.unit?.[lod]?.size?.[i])));
      if (drift > 0.002) { console.log(`FAIL convoy ${lod}: unit size differs from the manifest by ${drift.toFixed(3)} m`); failed++; }
      if (got.triangles?.[lod] !== expected.triangles[lod]) { console.log(`FAIL convoy ${lod}: triangle total differs from the manifest`); failed++; }
    }
    console.log(`ok   ${'convoy'.padEnd(18)} unit ${got.unit.LOD0.size.join(' × ')} m, line ${got.line.LOD0.size.join(' × ')} m, ` +
      `${got.triangles.LOD0} tri (${got.carts} carts, ${got.oxenPerCart * got.carts} oxen, ${got.escort.count} escort)`);
  }
  process.exit(failed ? 1 : 0);
}

const args = process.argv.slice(2);
if (args[0] === '--check') await check();
else if (args[0] === '--manifest') await refreshManifest();
else if (args[0]) await build(args[0]);
else { console.error('usage: node tools/logistics-assets.mjs <rawGlbDir> | --manifest | --check'); process.exit(2); }
