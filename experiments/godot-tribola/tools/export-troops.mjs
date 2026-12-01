// Exporta as tropas equipadas do jogo tático (src/tactical/proto/troops.js: corpo Quaternius CC0 com o equipamento
// desenhado no projeto — Montefortino, scutum, cota, parma, falcata, caetra, o chefe Viriato) para o protótipo Godot.
// Só leitura dos módulos do jogo. Adaptado da secção de tropas de experiments/godot-vau/tools/export-vau.mjs
// (godot-vau-live @ da87861). Uso, na raiz do repositório: node experiments/godot-tribola/tools/export-troops.mjs
// Saída: experiments/godot-tribola/assets/troops/troops.json + troops.bin (arrays little-endian).
import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';
import { loadTroops, OUTFITS } from '../../../src/tactical/proto/troops.js';

const OUT = path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')), '..', 'assets', 'troops');
fs.mkdirSync(OUT, { recursive: true });
const chunks = []; let size = 0;
const put = (arr) => {
  const pad = (4 - (size % 4)) % 4; if (pad) { chunks.push(Buffer.alloc(pad)); size += pad; }
  const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength); const e = { off: size, n: arr.length }; chunks.push(b); size += b.length; return e;
};
const attr = (a, comps) => { const out = new Float32Array(a.count * comps); for (let i = 0; i < a.count; i++) for (let k = 0; k < comps; k++) out[i * comps + k] = k < a.itemSize ? a.getComponent(i, k) : 1; return out; };

const manifest = { source: 'src/tactical/proto/troops.js', variants: {}, outfits: {} };
// T1.1: as armas, os escudos e o elmo passam a vir do kit militar do Freebuff (assets/kit, ligados aos ossos em
// runtime). Exportam-se os corpos sem essas peças: a lança e a caetra cosidas na malha de base saem pela cor (as mesmas
// chaves de troops.js) e o equipamento desenhado em troops.js fica só com o que o kit não traz (cota, parma, pele de
// lobo, capacete do chefe, bolsa e faixa do fundeiro). OUTFITS é mutado só neste processo; troops.js não muda.
const FROM_KIT = ['falcata', 'montefortino', 'scutum', 'penacho'];   // o penacho passa para o Godot, por cima do elmo do kit
for (const o of Object.values(OUTFITS)) {
  o.drop = [...new Set([...(o.drop ?? []), 'spear'])];
  o.kit = (o.kit ?? []).filter(k => !FROM_KIT.includes(k));
}
const CAETRA = new Set(['99,52,19', '177,159,116', '156,133,84']);   // PART.caetra em troops.js (osso lowerarm_l)
const SHIELD_ARM = new Set(['lowerarm_l', 'hand_l']);
const tr = await loadTroops();
const dropped = {};
let boneNames = null;
for (const [name, outfit] of Object.entries(OUTFITS)) {
  manifest.variants[name] = [];
  for (let i = 0; i < outfit.tunics.length; i++) {
    const s = tr.make(name, i); let mesh = null; s.object.updateMatrixWorld(true);
    s.object.traverse(o => { if (o.isSkinnedMesh) mesh = o; }); mesh.skeleton.update();
    const g = mesh.geometry, n = g.attributes.position.count, p = new Float32Array(n * 3), nm = new Float32Array(n * 3), v = new THREE.Vector3();
    const nmat = new THREE.Matrix3().getNormalMatrix(mesh.matrixWorld);
    for (let k = 0; k < n; k++) {
      mesh.getVertexPosition(k, v).applyMatrix4(mesh.matrixWorld); p.set([v.x, v.y, v.z], k * 3);
      v.fromBufferAttribute(g.attributes.normal, k).applyMatrix3(nmat).normalize(); nm.set([v.x, v.y, v.z], k * 3);
    }
    const names = mesh.skeleton.bones.map(b => b.name);
    if (!boneNames) {
      boneNames = names;
      const q = new THREE.Quaternion(), pp = new THREE.Vector3(), sc = new THREE.Vector3();
      manifest.skeleton = mesh.skeleton.bones.map((b) => {
        const parent = b.parent && b.parent.isBone ? mesh.skeleton.bones.indexOf(b.parent) : -1;
        if (parent < 0) b.matrixWorld.decompose(pp, q, sc); else { pp.copy(b.position); q.copy(b.quaternion); sc.copy(b.scale); }
        return { name: b.name, parent, t: pp.toArray(), q: q.toArray(), s: sc.toArray(), world: Array.from(b.matrixWorld.elements) };
      });
    } else if (names.join() !== boneNames.join()) throw new Error('skeleton differs between variants');
    // triângulos da caetra cosida (cor da caetra e osso dominante no antebraço/mão esquerda) saem do índice
    const col = g.attributes.color, si = g.attributes.skinIndex, sw = g.attributes.skinWeight, key = i => [col.getX(i), col.getY(i), col.getZ(i)].map(c => Math.round(c * 255)).join(',');
    const dom = i => { let b = 0; for (let j = 1; j < 4; j++) if (sw.getComponent(i, j) > sw.getComponent(i, b)) b = j; return names[si.getComponent(i, b)]; };
    const idxIn = g.index.array, kept = [];
    for (let t = 0; t < idxIn.length; t += 3) {
      const tri = [idxIn[t], idxIn[t + 1], idxIn[t + 2]];
      if (tri.some(i => CAETRA.has(key(i)) && SHIELD_ARM.has(dom(i)))) continue;
      kept.push(...tri);
    }
    dropped[`${name}/${i}`] = (idxIn.length - kept.length) / 3;
    manifest.variants[name].push({ verts: n, pos: put(p), nor: put(nm), col: put(attr(g.attributes.color, 3)),
      idx: put(Uint32Array.from(kept)), bones: put(Uint16Array.from(g.attributes.skinIndex.array)),
      weights: put(Float32Array.from(g.attributes.skinWeight.array)) });
  }
  manifest.outfits[name] = { side: outfit.side, shield: !!outfit.shield, tunics: outfit.tunics.length };
}
fs.writeFileSync(path.join(OUT, 'troops.bin'), Buffer.concat(chunks));
fs.writeFileSync(path.join(OUT, 'troops.json'), JSON.stringify(manifest));
console.log('caetra cosida retirada (triângulos):', JSON.stringify(dropped));
console.log(`troops: ${Object.values(manifest.variants).flat().length} variants, ${(size / 1e6).toFixed(2)} MB, ${boneNames.length} bones`);
