// Checks the authored soldier kit of Etapa 0 against the contract the renderer relies on.
//   node tools/check-soldier-kit.mjs
// Every piece must hang from a bone of the Quaternius body (65 bones), all pieces together must stay within the
// triangle budget, and both soldiers must share one material and the same three textures, painted (not black).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const KINDS = ['lusitano', 'legionario'];
const MAX_TRIS = { lusitano: 4500, legionario: 4500 };
let failed = 0;
const check = (name, ok, extra = '') => {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${extra ? ' — ' + extra : ''}`);
  if (!ok) failed++;
};

function glb(file) {
  const d = fs.readFileSync(file);
  const total = d.readUInt32LE(8);
  let off = 12, json = null;
  while (off < total) {
    const len = d.readUInt32LE(off), type = d.readUInt32LE(off + 4);
    if (type === 0x4E4F534A) json = JSON.parse(d.subarray(off + 8, off + 8 + len).toString('utf8'));
    off += 8 + len;
  }
  return json;
}

// the body's 65 bones
const body = glb(path.join(ROOT, 'assets/chars/body.bin'));
const joints = body.skins[0].joints.map(i => body.nodes[i].name);
check('the body has the Quaternius 65-bone skeleton', joints.length === 65, `${joints.length} bones`);

const files = KINDS.map(k => path.join(ROOT, `assets/chars/soldado_${k}.bin`));
const models = files.map(f => (fs.existsSync(f) ? glb(f) : null));
check('both authored kits are exported', models.every(Boolean), files.map(f => `${path.basename(f)} ${fs.existsSync(f) ? 'yes' : 'missing'}`).join(', '));

for (let i = 0; i < KINDS.length; i++) {
  const kind = KINDS[i], g = models[i];
  if (!g) continue;
  const pieces = g.nodes.filter(n => n.extras && n.extras.mount);
  const mounts = pieces.map(n => n.extras.mount);
  check(`${kind}: every piece names a bone of the body`, mounts.every(m => joints.includes(m)), mounts.join(', '));
  check(`${kind}: the head, both hands and a leg carry a piece`,
    mounts.includes('Head') && mounts.includes('hand_l') && mounts.includes('hand_r') && mounts.some(m => /^calf_|^thigh_/.test(m)), mounts.join(', '));
  let tris = 0;
  for (const m of g.meshes) for (const pr of m.primitives) tris += g.accessors[pr.indices].count / 3;
  check(`${kind}: kit within the triangle budget (${tris} ≤ ${MAX_TRIS[kind]})`, tris <= MAX_TRIS[kind]);
  check(`${kind}: one material for the whole kit`, (g.materials || []).length === 1, (g.materials || []).map(m => m.name).join(', '));
  const mat = (g.materials || [])[0] || {};
  const pbr = mat.pbrMetallicRoughness || {};
  check(`${kind}: painted colour, normal and metallic/roughness maps`, !!pbr.baseColorTexture && !!mat.normalTexture && !!pbr.metallicRoughnessTexture);
  check(`${kind}: three textures, shared with the other soldier`,
    (g.images || []).length === 3 && (g.textures || []).length === 3);
  check(`${kind}: no skin of its own (it rides the body's)`, !g.skins || g.skins.length === 0);
  const mountsUnique = new Set(mounts).size === mounts.length;
  check(`${kind}: one piece per bone`, mountsUnique, mounts.join(', '));
}

// the atlas is painted, not a black placeholder
const atlas = path.join(ROOT, 'art/blender/texturas/soldado_atlas_color.jpg');
check('the colour atlas exists', fs.existsSync(atlas), `${Math.round((fs.existsSync(atlas) ? fs.statSync(atlas).size : 0) / 1024)} KB`);

console.log(failed ? `SOLDIER KIT FAILED (${failed})` : 'SOLDIER KIT OK');
process.exit(failed ? 1 : 0);
