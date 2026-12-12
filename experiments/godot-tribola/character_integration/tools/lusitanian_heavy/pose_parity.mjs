// Three.js-vs-Godot pose parity for the Lusitanian Heavy GLB: plays every clip with the viewer's own three.js (the
// AnimationMixer the phone viewer uses) and compares the skeleton-space position and rotation of the judged bones
// with godot/dump_pose.gd's dump, every 0.1 s.
// usage: node pose_parity.mjs <glb> <godot dump json> <dir with three.module.js and GLTFLoader.js> [--max-mm 1 --max-deg 0.5]
// Exit 0 only if every compared bone of every clip is within both limits; prints the worst offender per clip.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [glbPath, dumpPath, threeDir] = process.argv.slice(2);
const opt = (k, d) => { const i = process.argv.indexOf(k); return i > 0 ? Number(process.argv[i + 1]) : d; };
const MAX_MM = opt('--max-mm', 1), MAX_DEG = opt('--max-deg', 0.5);
if (!glbPath || !dumpPath || !threeDir) { console.error('usage: node pose_parity.mjs <glb> <dump> <three dir>'); process.exit(2); }

// the loader imports the bare specifier 'three': copy it beside three.module.js with a relative import
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'parity-'));
fs.copyFileSync(path.join(threeDir, 'three.module.js'), path.join(tmp, 'three.module.js'));
for (const f of ['GLTFLoader.js', 'BufferGeometryUtils.js']) {
  const p = path.join(threeDir, f);
  if (fs.existsSync(p)) fs.writeFileSync(path.join(tmp, f), fs.readFileSync(p, 'utf8')
    .replaceAll("from 'three'", "from './three.module.js'").replaceAll("'../utils/BufferGeometryUtils.js'", "'./BufferGeometryUtils.js'"));
}
const THREE = await import(pathToFileURL(path.join(tmp, 'three.module.js')));
const { GLTFLoader } = await import(pathToFileURL(path.join(tmp, 'GLTFLoader.js')));

// Node has no image decoder: drop images and texture references (poses do not depend on them)
function stripTextures(buf) {
  const len = buf.readUInt32LE(12);
  const json = JSON.parse(buf.subarray(20, 20 + len).toString('utf8'));
  delete json.images; delete json.textures; delete json.samplers;
  for (const m of json.materials || []) {
    const pbr = m.pbrMetallicRoughness || {};
    delete pbr.baseColorTexture; delete pbr.metallicRoughnessTexture;
    delete m.normalTexture; delete m.occlusionTexture; delete m.emissiveTexture;
    for (const e of Object.values(m.extensions || {})) for (const k of Object.keys(e)) if (k.endsWith('Texture')) delete e[k];
  }
  let js = Buffer.from(JSON.stringify(json), 'utf8');
  js = Buffer.concat([js, Buffer.alloc((4 - js.length % 4) % 4, 0x20)]);
  const rest = buf.subarray(20 + len);
  const head = Buffer.alloc(20);
  head.writeUInt32LE(0x46546c67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(20 + js.length + rest.length, 8);
  head.writeUInt32LE(js.length, 12); head.writeUInt32LE(0x4e4f534a, 16);
  const out = Buffer.concat([head, js, rest]);
  return out.buffer.slice(out.byteOffset, out.byteOffset + out.length);
}

const gltf = await new Promise((ok, no) => new GLTFLoader().parse(stripTextures(fs.readFileSync(glbPath)), '', ok, no));
const dump = JSON.parse(fs.readFileSync(dumpPath, 'utf8'));
const model = gltf.scene;
const bones = {};
model.traverse(o => { if (o.isBone) bones[o.name.replace(/^mixamorig[_:]?/, '')] = o; });
const armature = bones.Hips.parent;
const mixer = new THREE.AnimationMixer(model);
const scale = new THREE.Vector3(); // skeleton units -> metres
model.updateMatrixWorld(true); armature.matrixWorld.decompose(new THREE.Vector3(), new THREE.Quaternion(), scale);

let bad = 0, compared = 0;
const inv = new THREE.Matrix4(), m = new THREE.Matrix4(), p = new THREE.Vector3(), q = new THREE.Quaternion(), s = new THREE.Vector3();
for (const clip of gltf.animations) {
  const frames = dump[clip.name];
  if (!frames) { console.log(`NOT ASSESSED ${clip.name}: not in the Godot dump`); bad++; continue; }
  const action = mixer.clipAction(clip);
  let worst = { mm: 0, deg: 0 };
  for (const f of frames) {
    mixer.stopAllAction();
    model.traverse(o => { if (o.isSkinnedMesh) o.skeleton.pose(); });
    action.reset().play(); action.time = f.t; mixer.update(0);
    model.updateMatrixWorld(true);
    inv.copy(armature.matrixWorld).invert();
    for (const [name, g] of Object.entries(f)) {
      if (name === 't') continue;
      m.multiplyMatrices(inv, bones[name].matrixWorld).decompose(p, q, s);
      const mm = Math.hypot(p.x - g[0], p.y - g[1], p.z - g[2]) * scale.x * 1000;
      const deg = 2 * Math.acos(Math.min(1, Math.abs(q.x * g[3] + q.y * g[4] + q.z * g[5] + q.w * g[6]))) * 180 / Math.PI;
      compared++;
      if (mm > worst.mm) worst.mm = mm, worst.mmAt = `${name}@${f.t.toFixed(1)}`;
      if (deg > worst.deg) worst.deg = deg, worst.degAt = `${name}@${f.t.toFixed(1)}`;
    }
  }
  const ok = worst.mm <= MAX_MM && worst.deg <= MAX_DEG;
  if (!ok) bad++;
  console.log(`${ok ? 'PASS' : 'FAIL'} ${clip.name}: ${frames.length} poses, worst ${worst.mm.toFixed(3)} mm (${worst.mmAt}), ` +
    `${worst.deg.toFixed(3)}° (${worst.degAt})`);
}
for (const c of Object.keys(dump)) if (!gltf.animations.some(a => a.name === c)) { console.log(`NOT ASSESSED ${c}: no three.js clip`); bad++; }
console.log(`PARITY ${compared} bone poses compared, ${bad} clip(s) failing or not assessed (limits ${MAX_MM} mm, ${MAX_DEG}°)`);
fs.rmSync(tmp, { recursive: true, force: true });
process.exit(bad || !compared ? 1 : 0);
