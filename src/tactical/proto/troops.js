// G1.5 — tropas do campo tático: guerreiros lusitanos e soldados romanos com esqueleto, a partir dos guerreiros do mapa
// estratégico (assets/map/models/guerreiros.glb, corpo Quaternius reduzido, 65 ossos, uma malha e um material por homem)
// e das animações UAL (assets/chars/anim_ual1/2, CC0) que se ligam ao mesmo esqueleto pelo nome dos ossos.
// Sem Blender: cada variante é a malha de um guerreiro com peças retiradas e cores trocadas por vértice, mais equipamento
// desenhado aqui e cosido a um osso (peso 1), tal como o build do Blender coze a lança e a caetra. Só vista: nada disto
// entra na simulação.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { LEFT_ARM_RE } from '../../rig.js';

const ROOT = new URL('../../../', import.meta.url);

/** Cores das peças nos guerreiros do mapa (cor linear ×255, por malha): ver art/blender/src/guerreiros_build.py. */
const PART = {
  spear: ['29,16,8', '159,147,116'],                 // haste e ponta (osso hand_r)
  caetra: ['99,52,19', '177,159,116', '156,133,84'],  // caetra (osso lowerarm_l)
  skin: '90,50,27', belt: '11,6,4', shoes: '6,4,3', wraps: '37,26,15',
  tunic: { a: '18,11,6', b: '14,9,5', c: '22,13,7', viriato: '115,95,62' },
  cloak: { a: '7,5,4', b: '11,7,4', viriato: '194,175,138' },   // em «c» o manto tem a cor da barba: escolhe-se pelo osso
  hairDark: '6,4,4',                                  // barba (osso Head) e, em «c», o manto (spine)
};

/**
 * Trajes. `mesh`: guerreiro de base; `drop`: peças retiradas; `tunics`: tons de lã (uma variante de malha por tom);
 * `kit`: equipamento cosido aos ossos; `shield`: braço esquerdo segura um escudo (animação por camadas).
 */
export const OUTFITS = {
  lanceiro: { side: 'lusitanos', mesh: 'a', tunics: ['#4b3a29', '#5d4a33', '#3e3a2c'], shield: true },
  espadeiro: { side: 'lusitanos', mesh: 'b', tunics: ['#433528', '#6a5640', '#4f4433'], kit: ['falcata'], shield: true },
  guerreiro: { side: 'lusitanos', mesh: 'c', tunics: ['#523f2d', '#5a5038', '#46392a'] },
  fundeiro: { side: 'lusitanos', mesh: 'c', drop: ['spear'], tunics: ['#6b5a3e', '#5e5340'], kit: ['bolsa', 'faixa'] },
  chefe: { side: 'lusitanos', mesh: 'viriato', tunics: ['#b3a487'], kit: ['capacete', 'falcata'] },
  legionario: { side: 'romanos', mesh: 'c', drop: ['beard', 'cloakC'], spear: ['#6e5233', '#8d8f91'],
    tunics: ['#8e2a20', '#7d241c', '#9a3424'], kit: ['montefortino', 'scutum', 'cota'], shield: true },
  velite: { side: 'romanos', mesh: 'c', drop: ['beard', 'cloakC'], spear: ['#6e5233', '#8d8f91'],
    tunics: ['#a0472d', '#8f5434'], kit: ['lobo', 'parma'], shield: true },
  centuriao: { side: 'romanos', mesh: 'c', drop: ['beard', 'cloakC'], spear: ['#6e5233', '#8d8f91'],
    tunics: ['#8e2a20'], kit: ['montefortino', 'penacho', 'scutum', 'cota'], shield: true },
};

const key = (attr, i) => [attr.getX(i), attr.getY(i), attr.getZ(i)].map(v => Math.round(v * 255)).join(',');
const lin = hex => new THREE.Color(hex);   // Color() converte de sRGB para o espaço linear de trabalho

/** Liga os arcos de uma lista de geometrias de peças (já posicionadas, em metros, pose em T) com cor e osso. */
function piece(geo, color, bone) { return { geo: geo.index ? geo.toNonIndexed() : geo, color: lin(color), bone }; }

/**
 * Equipamento desenhado na pose de ligação (em T, de frente para +Z, braço esquerdo para +X), em metros.
 * `ref` traz os pontos medidos na malha: cabeça, caetra (centro e normal), mão direita e eixo da lança.
 */
function kitPieces(name, ref) {
  const head = ref.head, P = [];
  const at = (geo, x, y, z, rx = 0, ry = 0, rz = 0) => geo.rotateX(rx).rotateY(ry).rotateZ(rz).translate(x, y, z);
  // Escudos: desenhados em XY com a face para +Z e o eixo longo em +Y; na pose em T o antebraço esquerdo vai em +X e a
  // face de fora do escudo (a normal da caetra) é +Y. Assim, braço caído em marcha = escudo ao lado, de pé, virado para
  // fora; braço da defesa (Sword_Block) = escudo à frente, de pé.
  const shieldFrame = (geo, lift = 0, along = 0) => {
    const N = ref.caetraN, L = new THREE.Vector3(1, 0, 0), W = new THREE.Vector3().crossVectors(L, N).normalize();
    geo.applyMatrix4(new THREE.Matrix4().makeBasis(W, L, N));
    geo.translate(ref.caetra.x + N.x * lift + along, ref.caetra.y + N.y * lift, ref.caetra.z + N.z * lift);
    return geo;
  };
  const alongSpear = (geo, from, len) => {   // peça desenhada ao longo de +Y, posta na mão direita segundo o eixo da lança
    const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), ref.spearDir);
    geo.translate(0, len / 2 + from, 0).applyQuaternion(q).translate(ref.hand.x, ref.hand.y, ref.hand.z);
    return geo;
  };
  switch (name) {
    case 'montefortino': {   // elmo de bronze de calote alta e botão; carrilheiras
      P.push(piece(at(new THREE.SphereGeometry(0.145, 14, 8, 0, Math.PI * 2, 0, Math.PI * 0.56), head.x, head.y - 0.01, head.z), '#a8823a', 'Head'));
      P.push(piece(at(new THREE.TorusGeometry(0.142, 0.016, 5, 16), head.x, head.y - 0.035, head.z, Math.PI / 2), '#8a6a2c', 'Head'));
      P.push(piece(at(new THREE.ConeGeometry(0.03, 0.06, 6), head.x, head.y + 0.165, head.z), '#a8823a', 'Head'));
      for (const s of [-1, 1]) P.push(piece(at(new THREE.BoxGeometry(0.02, 0.1, 0.08), head.x + s * 0.13, head.y - 0.09, head.z + 0.03), '#9c7834', 'Head'));
      break;
    }
    case 'penacho':   // crista transversal de crina, do centurião: lê-se ao longe
      P.push(piece(at(new THREE.BoxGeometry(0.34, 0.1, 0.05), head.x, head.y + 0.19, head.z), '#c9c2b0', 'Head'));
      break;
    case 'capacete': {   // casco de nervos com três penachos (Estrabão): o chefe lusitano
      P.push(piece(at(new THREE.SphereGeometry(0.15, 12, 7, 0, Math.PI * 2, 0, Math.PI * 0.5), head.x, head.y - 0.005, head.z), '#3a2a1c', 'Head'));
      for (const dx of [-0.07, 0, 0.07]) P.push(piece(at(new THREE.ConeGeometry(0.025, 0.2, 5), head.x + dx, head.y + 0.22, head.z - 0.01), '#7a2418', 'Head'));
      break;
    }
    case 'lobo': {   // pele de lobo dos vélites sobre a cabeça
      P.push(piece(at(new THREE.SphereGeometry(0.155, 10, 7, 0, Math.PI * 2, 0, Math.PI * 0.6), head.x, head.y - 0.005, head.z - 0.01), '#6e5a3c', 'Head'));
      P.push(piece(at(new THREE.BoxGeometry(0.08, 0.07, 0.13), head.x, head.y + 0.07, head.z + 0.14), '#5c4a31', 'Head'));
      for (const s of [-1, 1]) P.push(piece(at(new THREE.ConeGeometry(0.035, 0.08, 4), head.x + s * 0.07, head.y + 0.16, head.z + 0.03), '#5c4a31', 'Head'));
      P.push(piece(at(new THREE.BoxGeometry(0.22, 0.5, 0.04), head.x, head.y - 0.3, head.z - 0.16), '#6e5a3c', 'spine_03'));
      break;
    }
    case 'scutum': {   // escudo oval curvo republicano, vermelho com umbo de bronze e espinha
      const face = oval(0.33, 0.56, 0.16), back = oval(0.33, 0.56, 0.16, true);
      P.push(piece(shieldFrame(face, 0.07, 0.06), '#8d221f', 'lowerarm_l'));
      P.push(piece(shieldFrame(back, 0.055, 0.06), '#5a3a22', 'lowerarm_l'));
      P.push(piece(shieldFrame(new THREE.SphereGeometry(0.075, 8, 5, 0, Math.PI * 2, 0, Math.PI / 2).rotateX(Math.PI / 2), 0.08, 0.06), '#b8913f', 'lowerarm_l'));
      P.push(piece(shieldFrame(new THREE.BoxGeometry(0.035, 0.98, 0.03), 0.075, 0.06), '#c9a24a', 'lowerarm_l'));
      break;
    }
    case 'parma': {   // escudo redondo do vélite
      const g = new THREE.CylinderGeometry(0.4, 0.4, 0.03, 16).rotateX(Math.PI / 2);
      P.push(piece(shieldFrame(g, 0.05), '#7b2a1d', 'lowerarm_l'));
      P.push(piece(shieldFrame(new THREE.TorusGeometry(0.4, 0.018, 4, 18), 0.06), '#5a3a22', 'lowerarm_l'));
      break;
    }
    case 'cota':   // peitoral quadrado (hastati) sobre a túnica
      P.push(piece(at(new THREE.BoxGeometry(0.22, 0.22, 0.03), 0, head.y - 0.42, head.z + 0.14), '#8f7a4a', 'spine_03'));
      break;
    case 'falcata': {   // espada curva ibérica na mão direita
      const blade = new THREE.BoxGeometry(0.075, 0.5, 0.03), p = blade.attributes.position;
      for (let i = 0; i < p.count; i++) { const y = p.getY(i) / 0.55 + 0.5; p.setX(i, p.getX(i) + Math.sin(y * Math.PI) * 0.03 + (y > 0.85 ? -(y - 0.85) * 0.2 : 0)); }
      blade.computeVertexNormals();
      P.push(piece(alongSpear(blade, 0.08, 0.55), '#a9aba6', 'hand_r'));
      P.push(piece(alongSpear(new THREE.BoxGeometry(0.03, 0.13, 0.03), -0.06, 0.13), '#4a3020', 'hand_r'));
      break;
    }
    case 'faixa':   // fundas de reserva enroladas à cabeça, como os fundeiros: distingue-os de perto
      P.push(piece(at(new THREE.TorusGeometry(0.135, 0.022, 5, 16), head.x, head.y - 0.005, head.z, Math.PI / 2), '#b39a6a', 'Head'));
      break;
    case 'bolsa':   // bolsa das pedras à cinta
      P.push(piece(at(new THREE.SphereGeometry(0.075, 7, 5), 0.17, head.y - 0.62, head.z + 0.03), '#5a4630', 'pelvis'));
      break;
    default: throw new Error(`equipamento desconhecido: ${name}`);
  }
  return P;
}

/**
 * Escudo oval curvo em XY (face para +Z): meia largura `hw`, meia altura `hh`, bojo `bulge` ao centro. `back`: a face de
 * trás (ordem dos triângulos invertida, para se ver de dentro).
 */
function oval(hw, hh, bulge, back = false) {
  const g = new THREE.PlaneGeometry(2, 2, 10, 14), p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const u = p.getX(i), v = p.getY(i), w = hw * Math.sqrt(Math.max(0, 1 - 0.72 * v * v));
    const x = u * w, y = v * hh;
    p.setXYZ(i, x, y, bulge * (1 - (x / hw) ** 2) - (back ? 0.004 : 0));
  }
  if (back) { const idx = g.index.array; for (let t = 0; t < idx.length; t += 3) [idx[t + 1], idx[t + 2]] = [idx[t + 2], idx[t + 1]]; }
  g.computeVertexNormals();
  return g;
}

/** Medidas de referência na malha (em metros, pose de ligação): cabeça, caetra, mão direita e eixo da lança. */
function measure(meshes) {
  const v = new THREE.Vector3(), out = {};
  const centroid = (mesh, keys, bone) => {
    const c = mesh.geometry.attributes.color, pts = [];
    for (let i = 0; i < c.count; i++) if (keys.includes(key(c, i)) && (!bone || dominantBone(mesh, i) === bone)) pts.push(mesh.getVertexPosition(i, new THREE.Vector3()).applyMatrix4(mesh.matrixWorld));
    const m = pts.reduce((a, p) => a.add(p), new THREE.Vector3()).divideScalar(pts.length);
    return { m, pts };
  };
  const hair = centroid(meshes.c, ['17,11,7'], 'Head');
  out.head = hair.m.clone().setY(hair.m.y + 0.005);
  const caetra = centroid(meshes.a, PART.caetra);
  out.caetra = caetra.m;
  out.caetraN = principal(caetra.pts, caetra.m, 'min');   // a normal é o eixo de menor variância
  if (out.caetraN.y < 0) out.caetraN.negate();             // na pose em T a face de fora da caetra olha para cima (+Y)
  const spear = centroid(meshes.a, PART.spear);
  out.spearDir = principal(spear.pts, spear.m, 'max');
  const tip = centroid(meshes.a, ['159,147,116']).m;
  if (out.spearDir.dot(tip.clone().sub(spear.m)) < 0) out.spearDir.negate();   // para a ponta
  meshes.a.skeleton.bones.find(b => b.name === 'hand_r').getWorldPosition(v);
  out.hand = v.clone();
  return out;
  function dominantBone(mesh, i) {
    const si = mesh.geometry.attributes.skinIndex, sw = mesh.geometry.attributes.skinWeight;
    let best = 0; for (let j = 1; j < 4; j++) if (sw.getComponent(i, j) > sw.getComponent(i, best)) best = j;
    return mesh.skeleton.bones[si.getComponent(i, best)].name;
  }
}

/** Eixo principal (maior ou menor variância) de uma nuvem de pontos, por iteração de potência sobre a covariância. */
function principal(pts, m, which) {
  const C = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
  for (const p of pts) { const d = [p.x - m.x, p.y - m.y, p.z - m.z]; for (let r = 0; r < 3; r++) for (let c = 0; c < 3; c++) C[r][c] += d[r] * d[c]; }
  const mul = (M, v) => [0, 1, 2].map(r => M[r][0] * v[0] + M[r][1] * v[1] + M[r][2] * v[2]);
  const power = M => { let v = [0.3, 0.5, 0.8]; for (let k = 0; k < 60; k++) { v = mul(M, v); const n = Math.hypot(...v); v = v.map(x => x / n); } return v; };
  if (which === 'max') return new THREE.Vector3(...power(C));
  const tr = C[0][0] + C[1][1] + C[2][2], S = C.map((row, r) => row.map((x, c) => (r === c ? tr : 0) - x));   // o menor de C é o maior de tr·I − C
  return new THREE.Vector3(...power(S));
}

/**
 * Constrói a geometria de uma variante: a malha de base sem as peças retiradas, com as cores trocadas, e o equipamento
 * cosido aos ossos (cada peça com peso 1 no seu osso). Tudo em Float32, no espaço da malha (quantizada: `toMesh`).
 */
function bakeVariant(base, outfit, tunic, ref, toMesh) {
  const g = base.geometry, col = g.attributes.color, sk = base.skeleton;
  const boneOf = i => { const si = g.attributes.skinIndex, sw = g.attributes.skinWeight; let b = 0; for (let j = 1; j < 4; j++) if (sw.getComponent(i, j) > sw.getComponent(i, b)) b = j; return sk.bones[si.getComponent(i, b)].name; };
  const dropped = new Set();
  for (let i = 0; i < col.count; i++) {
    const k = key(col, i);
    for (const d of outfit.drop ?? []) {
      if (d === 'spear' && PART.spear.includes(k)) dropped.add(i);
      if (d === 'beard' && k === PART.hairDark && boneOf(i) === 'Head') dropped.add(i);
      if (d === 'cloakC' && k === PART.hairDark && boneOf(i) !== 'Head') dropped.add(i);
    }
  }
  const recolor = new Map([[PART.tunic[outfit.mesh], lin(tunic)]]);
  if (outfit.spear) { recolor.set(PART.spear[0], lin(outfit.spear[0])); recolor.set(PART.spear[1], lin(outfit.spear[1])); }
  const pos = [], nor = [], colr = [], si = [], sw = [], idx = [];
  const remap = new Int32Array(col.count).fill(-1);
  const P = g.attributes.position, N = g.attributes.normal, SI = g.attributes.skinIndex, SW = g.attributes.skinWeight, cs = col.itemSize;
  for (let i = 0; i < P.count; i++) {
    if (dropped.has(i)) continue;
    remap[i] = pos.length / 3;
    pos.push(P.getX(i), P.getY(i), P.getZ(i)); nor.push(N.getX(i), N.getY(i), N.getZ(i));
    const c = recolor.get(key(col, i));
    colr.push(c ? c.r : col.getX(i), c ? c.g : col.getY(i), c ? c.b : col.getZ(i)); if (cs === 4) colr.push(1);
    for (let j = 0; j < 4; j++) { si.push(SI.getComponent(i, j)); sw.push(SW.getComponent(i, j)); }
  }
  const I = g.index;
  for (let t = 0; t < I.count; t += 3) {
    const a = remap[I.getX(t)], b = remap[I.getX(t + 1)], c = remap[I.getX(t + 2)];
    if (a >= 0 && b >= 0 && c >= 0) idx.push(a, b, c);
  }
  const nm = new THREE.Matrix3().getNormalMatrix(toMesh), v = new THREE.Vector3();
  for (const name of outfit.kit ?? []) for (const p of kitPieces(name, ref)) {
    const bi = sk.bones.findIndex(b => b.name === p.bone);
    if (bi < 0) throw new Error(`osso em falta: ${p.bone}`);
    const gp = p.geo.attributes.position, gn = p.geo.attributes.normal, start = pos.length / 3;
    for (let i = 0; i < gp.count; i++) {
      v.fromBufferAttribute(gp, i).applyMatrix4(toMesh); pos.push(v.x, v.y, v.z);
      v.fromBufferAttribute(gn, i).applyMatrix3(nm).normalize(); nor.push(v.x, v.y, v.z);
      colr.push(p.color.r, p.color.g, p.color.b); if (cs === 4) colr.push(1);
      si.push(bi, 0, 0, 0); sw.push(1, 0, 0, 0);
      idx.push(start + i);
    }
  }
  const out = new THREE.BufferGeometry();
  out.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  out.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  out.setAttribute('color', new THREE.Float32BufferAttribute(colr, cs));
  out.setAttribute('skinIndex', new THREE.Uint16BufferAttribute(si, 4));
  out.setAttribute('skinWeight', new THREE.Float32BufferAttribute(sw, 4));
  out.setIndex(idx);
  // esfera de recorte que cobre o homem em qualquer pose (a da pose de ligação não vê o esqueleto)
  out.boundingSphere = new THREE.Sphere(new THREE.Vector3(0, 0.95, 0).applyMatrix4(toMesh), 1.25 / toMesh.getMaxScaleOnAxis() * 1.0);
  return out;
}

async function parseGlb(path) {
  const { default: encoded } = await import(new URL(path, ROOT).href);
  const bytes = Uint8Array.from(atob(encoded), c => c.charCodeAt(0));
  return new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).parseAsync(bytes.buffer, '');
}

/**
 * Carrega o modelo e as animações e prepara todas as variantes. Devolve { make(outfit, i), clips, names, stats }.
 * Uma variante = uma geometria partilhada; cada homem tem o seu esqueleto e o seu misturador de animações.
 */
export async function loadTroops() {
  const [model, ual1, ual2] = await Promise.all([
    parseGlb('assets/map/models/guerreiros.glb.js'), parseGlb('assets/chars/anim_ual1.glb.js'), parseGlb('assets/chars/anim_ual2.glb.js')]);
  model.scene.updateMatrixWorld(true);
  const meshes = {};
  model.scene.traverse(o => { if (o.isSkinnedMesh) meshes[o.name.replace('mapa_guerreiro_', '')] = o; });
  const ref = measure(meshes);
  // metros (pose de ligação) → espaço da malha quantizada: inverso de (osso em repouso × inversa de ligação), igual para todos
  const s0 = meshes.a.skeleton, rest = s0.bones[0].matrixWorld.clone().multiply(s0.boneInverses[0]);
  const toMesh = rest.clone().invert();
  const material = meshes.a.material.clone();
  material.vertexColors = true; material.roughness = 0.88; material.metalness = 0;
  const templates = {}, stats = {};
  for (const [name, outfit] of Object.entries(OUTFITS)) {
    templates[name] = outfit.tunics.map(tunic => {
      const geometry = bakeVariant(meshes[outfit.mesh], outfit, tunic, ref, toMesh);
      const scene = SkeletonUtils.clone(model.scene);
      let kept = null;
      const drop = [];
      scene.traverse(o => { if (o.isSkinnedMesh) { if (o.name === `mapa_guerreiro_${outfit.mesh}`) kept = o; else drop.push(o); } });
      for (const o of drop) o.removeFromParent();
      kept.geometry = geometry; kept.material = material; kept.castShadow = true; kept.renderOrder = 2;   // depois das silhuetas
      stats[name] = { tris: geometry.index.count / 3 };
      return scene;
    });
  }
  const all = [...ual1.animations, ...ual2.animations].map(c => { c.tracks = c.tracks.filter(t => !t.name.startsWith('root.')); return c; });
  const clips = Object.fromEntries(all.map(c => [c.name, c]));
  const split = splitByBones(all);   // pernas, tronco (bacia à cabeça), braço direito e braço esquerdo (o do escudo)
  return {
    clips, names: all.map(c => c.name), stats, ref, material,
    /** Um homem do traje `outfit` (variante de lã escolhida por `i`). */
    make(outfitName, i = 0) { return soldier(templates[outfitName][i % templates[outfitName].length], OUTFITS[outfitName], clips, split); },
  };
}

const ARM_R = /^(clavicle|upperarm|lowerarm|hand|index|middle|ring|pinky|thumb)(_\w+)?_r$/, LEGS = /^(thigh|calf|foot|ball|ball_leaf)_[lr]$/;
const boneGroup = bone => (ARM_R.test(bone) ? 'armR' : LEFT_ARM_RE.test(bone) ? 'armL' : LEGS.test(bone) ? 'legs' : 'core');
/** Parte cada animação por grupos de ossos (as mesmas animações, sem variantes novas): pernas, tronco, braço direito, braço esquerdo. */
function splitByBones(clips) {
  const out = {};
  for (const c of clips) {
    const by = { legs: [], core: [], armR: [], armL: [] };
    for (const t of c.tracks) by[boneGroup(t.name.slice(0, t.name.lastIndexOf('.')))].push(t);
    out[c.name] = Object.fromEntries(Object.entries(by).filter(([, v]) => v.length).map(([k, v]) => [k, new THREE.AnimationClip(`${c.name}@${k}`, c.duration, v)]));
  }
  return out;
}
const ATTACKS = /^Sword_(Regular_A|Regular_B|Attack)$/;   // o arremesso precisa de rodar o tronco: fica de fora
const GUARD = 'Sword_Idle';
/** Material da silhueta «raio-X»: só se desenha onde o homem está tapado (copas, relevo); para o lado do jogador. */
const ghostMaterials = new Map();
const ghostMaterial = color => {
  // opaca e desenhada antes das tropas (renderOrder 1 contra 2): só a paisagem já está no depth buffer, por isso aparece
  // onde copas ou relevo tapam o homem e nunca sobre o próprio corpo; quando o homem está à vista, ele pinta-se por cima
  if (!ghostMaterials.has(color)) ghostMaterials.set(color, new THREE.MeshBasicMaterial({ color, depthWrite: false, depthFunc: THREE.GreaterDepth }));
  return ghostMaterials.get(color);
};

/**
 * Um homem: objeto, misturador e `play(clip)`. Quem leva escudo segura-o com o braço esquerdo parado numa pose; nos golpes,
 * as pernas e o braço direito seguem o golpe e o tronco fica na guarda (Sword_Idle), para o escudo não rodar para o lado.
 * `pose()` aplica a pose atual sem avançar o tempo: com a simulação em pausa, nunca aparece a pose em T.
 */
function soldier(template, outfit, clips, split) {
  const object = SkeletonUtils.clone(template);
  const mixer = new THREE.AnimationMixer(object);
  let mesh = null;
  object.traverse(o => { if (o.isSkinnedMesh) mesh = o; });
  let current = [];
  // braço do escudo parado no fotograma 20 do Idle_Loop (o mesmo do build da caetra): de lado em marcha; à frente na guarda.
  // Testado contra Sword_Block, Shield_OneShot e Idle_Shield_* (?mode=holds).
  const HOLD = ['Idle_Loop', 0.83];
  return {
    object, outfit, mixer, mesh, clip: null, dirty: true, ghost: null,
    play(name, { fade = 0.25, once = false, offset = 0, rate = 1, hold: holdOverride, torso } = {}) {
      if (this.clip === name) return;
      const parts = [];
      if (outfit.shield && name !== 'Death01' && name !== 'Roll') {
        const s = split[name], guard = (torso ?? (ATTACKS.test(name) ? 'guarda' : 'golpe')) === 'guarda';
        for (const k of ['legs', 'armR']) if (s[k]) parts.push(mixer.clipAction(s[k]));
        const core = guard ? split[GUARD].core : s.core;
        if (core) parts.push(mixer.clipAction(core));
        const [hold, at] = holdOverride ?? HOLD;
        const h = mixer.clipAction(split[hold].armL); h.userData = { hold: at }; parts.push(h);
      } else parts.push(mixer.clipAction(clips[name]));
      for (const a of parts) {
        a.reset(); a.setLoop(once ? THREE.LoopOnce : THREE.LoopRepeat, Infinity); a.clampWhenFinished = once;
        const held = a.userData?.hold !== undefined;
        a.timeScale = held ? 0 : rate; a.time = held ? a.userData.hold : offset % a.getClip().duration; a.fadeIn(fade).play();
      }
      for (const a of current) if (!parts.includes(a)) a.fadeOut(fade);
      current = parts; this.clip = name; this.rt = rate; this.dirty = true;
    },
    /** Velocidade da animação em curso (marcha, corrida): acompanha a velocidade real do homem, sem pés a deslizar. */
    setRate(r) { if (this.rt === r) return; this.rt = r; for (const a of current) if (a.userData?.hold === undefined) a.timeScale = r; },
    /** Aplica a pose atual sem avançar o tempo (criação, mudança de animação em pausa). */
    pose() { mixer.update(0); this.dirty = false; },
    /** Silhueta através do que o tapa (só para o lado do jogador: nunca revela inimigos escondidos). */
    addGhost(color = '#d9cba6') {
      if (this.ghost || !mesh) return this.ghost;
      const g = new THREE.SkinnedMesh(mesh.geometry, ghostMaterial(color));
      g.bind(mesh.skeleton, mesh.bindMatrix);
      g.position.copy(mesh.position); g.quaternion.copy(mesh.quaternion); g.scale.copy(mesh.scale);
      g.renderOrder = 1; g.castShadow = false; g.frustumCulled = mesh.frustumCulled;
      mesh.parent.add(g); this.ghost = g;
      return g;
    },
    update(dt) { mixer.update(dt); this.dirty = false; },
  };
}
