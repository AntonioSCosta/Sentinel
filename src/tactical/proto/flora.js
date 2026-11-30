// G1.5 — paisagem do campo tático a partir de um mapa pré-calculado (terrain.js): chão pintado com a paleta do mapa
// ilustrado (granito, urze, prado, seco, sobreiral), água, sobreiros e azinheiras, pinheiros mansos na crista, penedos de
// granito em tors e caos de blocos, urze e giesta, erva, socalcos com muros de pedra seca e a casa redonda do mapa.
// Distribuição com semente: dardos com distância mínima (Poisson) e máscaras de ruído, nunca em grelha. Só vista.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { makeRng } from '../../campaign/rng.js';
import { fbm, noise, lineDist, pointAlong, lineLength, KINDS } from '../terrain.js';

/** Paleta (sRGB) tirada do mapa ilustrado (src/campaign/illustrated/landscape.js) e afinada para luz 3D. */
export const PALETTE = {
  prado: '#8f9a62', pradoClaro: '#a3a46c', seco: '#c2a872', urze: '#867556', urzeFlor: '#8b6478', souto: '#5d5638',
  sobreiral: '#a49866', granito: '#a9a491', granitoEscuro: '#8c8676', vau: '#b8ac86', leito: '#7a8670', estrada: '#c9a46c',
  estradaBorda: '#8a7350', trilho: '#b39561', socalco: '#aea16a', socalcoB: '#b8a579', clareira: '#9da56d',
  agua: '#6e958f', aguaRasa: '#9fbab1', humido: '#718a52', seixo: '#bdb596',
};
const C = Object.fromEntries(Object.entries(PALETTE).map(([k, v]) => [k, new THREE.Color(v)]));


const TAPS = [[0, 0, 0.36], [1.3, 0, 0.16], [-1.3, 0, 0.16], [0, 1.3, 0.16], [0, -1.3, 0.16]];

// --- distribuição: dardos com distância mínima numa grelha de aceleração ---
function scatter(rng, { x0, y0, x1, y1, r, tries, accept }) {
  const cs = r / Math.SQRT2, gw = Math.ceil((x1 - x0) / cs), gh = Math.ceil((y1 - y0) / cs), grid = new Int32Array(gw * gh).fill(-1), pts = [];
  for (let k = 0; k < tries; k++) {
    const x = rng.range(x0, x1), y = rng.range(y0, y1), gi = Math.floor((x - x0) / cs), gj = Math.floor((y - y0) / cs);
    let ok = true;
    for (let j = Math.max(0, gj - 2); ok && j <= Math.min(gh - 1, gj + 2); j++) for (let i = Math.max(0, gi - 2); i <= Math.min(gw - 1, gi + 2); i++) {
      const p = grid[j * gw + i]; if (p >= 0 && Math.hypot(pts[p].x - x, pts[p].y - y) < r) { ok = false; break; }
    }
    if (!ok) continue;
    const extra = accept(x, y); if (!extra) continue;
    grid[gj * gw + gi] = pts.length; pts.push({ x, y, ...(typeof extra === 'object' ? extra : {}) });
  }
  return pts;
}

/** Aplica uma cor a todos os vértices de uma geometria (atributo color). */
function paint(geo, color, jitter = 0, seed = 1) {
  const g = geo.index ? geo.toNonIndexed() : geo, n = g.attributes.position.count, a = new Float32Array(n * 3), c = new THREE.Color();
  for (let i = 0; i < n; i++) { const k = 1 + (noise(i * 0.37, seed, 3) - 0.5) * jitter; c.copy(color).multiplyScalar(k); a.set([c.r, c.g, c.b], i * 3); }
  g.setAttribute('color', new THREE.BufferAttribute(a, 3));
  for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'color'].includes(k)) g.deleteAttribute(k);
  return g;
}
/** Bola deformada com ruído (copas, penedos, mato). */
function lump(radius, detail, squash, seed, rough = 0.18) {
  const g = new THREE.IcosahedronGeometry(radius, detail), p = g.attributes.position, v = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i); const n = v.clone().normalize();
    const k = 1 + (noise(n.x * 2.3 + seed, n.y * 2.3, seed) - 0.5) * rough * 2 + (noise(n.z * 5 + seed, n.x * 5, seed + 1) - 0.5) * rough * 0.6;
    v.multiplyScalar(k); v.y *= squash; p.setXYZ(i, v.x, v.y, v.z);
  }
  g.computeVertexNormals();
  return g;
}

// --- modelos (uma geometria com cores por vértice; muitas instâncias) ---
function corkOak(seed, round = false, detail = 1) {   // sobreiro: tronco descortiçado avermelhado, copa larga e baixa; azinheira: copa redonda e escura
  const P = [], rng = makeRng(seed);
  const trunk = new THREE.CylinderGeometry(0.22, 0.36, 2.4, 7).translate(0, 1.2, 0).rotateZ(rng.range(-0.15, 0.15));
  P.push(paint(trunk, round ? new THREE.Color('#4d4134') : new THREE.Color('#8d4a2c'), 0.25, seed));
  for (let k = 0; k < 2; k++) {
    const a = rng.range(0, Math.PI * 2), limb = new THREE.CylinderGeometry(0.1, 0.17, 2.0, 5).translate(0, 1, 0).rotateZ(0.7).rotateY(a).translate(0, 2.1, 0);
    P.push(paint(limb, new THREE.Color('#5a4a3a'), 0.2, seed + k));
  }
  const crowns = round ? 4 : 6, spread = round ? 1.3 : 2.4;
  for (let k = 0; k < crowns; k++) {
    const a = k / crowns * Math.PI * 2 + rng.range(-0.4, 0.4), d = k === 0 ? 0 : rng.range(spread * 0.5, spread);
    const g = lump(rng.range(1.5, 2.1), detail, round ? 0.78 : 0.55, seed * 7 + k, 0.22).translate(Math.cos(a) * d, (round ? 3.4 : 3.2) + rng.range(-0.25, 0.35), Math.sin(a) * d);
    P.push(paint(g, new THREE.Color(round ? '#3f4a2a' : '#56622f').lerp(new THREE.Color('#6b7034'), rng.next() * 0.5), 0.22, seed + k));
  }
  return mergeGeometries(P);
}
function stonePine(seed, detail = 1) {   // pinheiro manso: tronco alto e copa em guarda-sol
  const P = [], rng = makeRng(seed);
  P.push(paint(new THREE.CylinderGeometry(0.16, 0.28, 6.5, 6).translate(0, 3.25, 0).rotateZ(rng.range(-0.08, 0.08)), new THREE.Color('#6a4a32'), 0.2, seed));
  for (let k = 0; k < 5; k++) {
    const a = k / 5 * Math.PI * 2, d = k ? 1.7 : 0;
    P.push(paint(lump(1.9, detail, 0.38, seed + k, 0.15).translate(Math.cos(a) * d, 6.7 + rng.range(-0.2, 0.2), Math.sin(a) * d), new THREE.Color('#4a5a30'), 0.2, seed + k));
  }
  return mergeGeometries(P);
}
function boulder(seed, detail = 1) {   // granito arredondado, com líquen amarelo e ferrugem
  const base = lump(1, detail, 0.72, seed, 0.2), g = base.index ? base.toNonIndexed() : base, p = g.attributes.position, n = p.count, a = new Float32Array(n * 3), c = new THREE.Color();
  for (let i = 0; i < n; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i), base = 0.88 + noise(x * 3 + seed, z * 3, 5) * 0.22;
    c.copy(C.granito).multiplyScalar(base);
    if (y > 0.2 && noise(x * 6 + seed, z * 6 + y * 4, 6) > 0.72) c.lerp(new THREE.Color('#a4a06a'), 0.6);   // líquen
    else if (noise(x * 4, z * 4 + seed, 7) > 0.8) c.lerp(new THREE.Color('#a07a50'), 0.35);
    if (y < -0.35) c.multiplyScalar(0.8);
    a.set([c.r, c.g, c.b], i * 3);
  }
  g.setAttribute('color', new THREE.BufferAttribute(a, 3));
  g.deleteAttribute('uv'); g.computeVertexNormals();
  return g;
}

/**
 * Um conjunto de objetos iguais espalhados (árvores, penedos, mato), com dois níveis de detalhe e recorte por instância:
 * a cada atualização, só as instâncias dentro da vista entram, perto com a malha detalhada e longe com a simples (ou
 * nenhuma, para o mato miúdo). A ordem das instâncias é fixa (a mesma semente dá o mesmo vale), só a escolha varia.
 */
class Scatter {
  constructor(group, mat, name, near, far, items, { shadow = false, radius = 3, cull = Infinity, thin = 0 } = {}) {
    const n = items.length, m = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), p = new THREE.Vector3();
    this.name = name; this.n = n; this.radius = radius; this.cull = cull; this.thin = thin;
    this.mats = new Float32Array(n * 16); this.cols = new Float32Array(n * 3); this.pos = new Float32Array(n * 3); this.rank = new Float32Array(n);
    items.forEach((o, i) => {
      q.setFromEuler(new THREE.Euler(o.rx ?? 0, o.ry ?? 0, o.rz ?? 0));
      p.set(o.x, o.z + (o.dz ?? 0), o.y); sc.set(o.sx ?? o.s, o.sy ?? o.s, o.sz ?? o.s);
      m.compose(p, q, sc).toArray(this.mats, i * 16);
      const c = o.color ?? new THREE.Color().setScalar(o.tint ?? 1); this.cols.set([c.r, c.g, c.b], i * 3);
      this.pos.set([o.x, o.z, o.y], i * 3);
      this.rank[i] = ((i * 2654435761) >>> 0) / 4294967296;   // para desbastar de forma estável (sempre os mesmos)
    });
    this.meshes = [near, far].map((geo, k) => {
      if (!geo) return null;
      const mesh = new THREE.InstancedMesh(geo, mat, Math.max(1, n));
      mesh.count = 0; mesh.frustumCulled = false; mesh.castShadow = shadow; mesh.receiveShadow = true; mesh.name = `${name}${k ? '-longe' : ''}`;
      mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(Math.max(1, n) * 3), 3);
      group.add(mesh); return mesh;
    });
  }
  /** Escolhe as instâncias visíveis e o nível de detalhe de cada uma. `lodNear`: distância da malha detalhada. */
  update(cam, frustum, { lodNear, cullScale = 1, keep = 1 }) {
    const [near, far] = this.meshes, sphere = new THREE.Sphere(new THREE.Vector3(), this.radius * 1.6 + 6), cx = cam.x, cy = cam.y, cz = cam.z;
    let a = 0, b = 0;
    for (let i = 0; i < this.n; i++) {
      const x = this.pos[i * 3], y = this.pos[i * 3 + 1], z = this.pos[i * 3 + 2], d = Math.sqrt((x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2);
      if (d > this.cull * cullScale) continue;
      if (this.rank[i] > keep * (this.thin && d > this.thin ? 0.5 : 1)) continue;   // desbaste: menos mato ao longe e em qualidade baixa
      sphere.center.set(x, y, z);
      if (!frustum.intersectsSphere(sphere)) continue;
      const target = d < lodNear || !far ? near : far;
      if (!target) continue;
      const k = target === near ? a++ : b++;
      target.instanceMatrix.array.set(this.mats.subarray(i * 16, i * 16 + 16), k * 16);
      target.instanceColor.array.set(this.cols.subarray(i * 3, i * 3 + 3), k * 3);
    }
    for (const [mesh, count] of [[near, a], [far, b]]) if (mesh) { mesh.count = count; mesh.instanceMatrix.needsUpdate = true; mesh.instanceColor.needsUpdate = true; }
    return a + b;
  }
}

/**
 * Constrói a paisagem. Devolve { group, water, stats }. `seed` decide a distribuição (a mesma semente dá o mesmo vale).
 * Com `roundhouse` (o modelo do mapa estratégico), põe a casa de pastor nos socalcos.
 */
export function buildLandscape(map, { seed = 7, roundhouse = null, fieldStep = 1, marginStep = 4 } = {}) {
  const d = map.def, group = new THREE.Group(), rng = makeRng(seed), stats = {};
  const mat = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.95, metalness: 0 });

  /** Cor de base de um tipo de terreno num ponto (a mistura com os vizinhos e o relevo fazem-se depois). */
  const kindColor = (kind, x, y, z, mott, fine, c) => {
    switch (kind) {
      case 'prado': return c.copy(C.prado).lerp(C.pradoClaro, mott * 0.8);
      case 'seco': return c.copy(C.seco).lerp(C.prado, (1 - mott) * 0.35);
      case 'urze': return c.copy(C.urze).lerp(C.urzeFlor, smoothstep(0.55, 0.8, fbm(x / 5, y / 5, 53)) * 0.6);
      case 'souto': return c.copy(C.souto).lerp(C.prado, mott * 0.25);
      case 'sobreiral': return c.copy(C.sobreiral).lerp(C.seco, mott * 0.4);
      case 'granito': return c.copy(C.granito).lerp(C.granitoEscuro, mott);
      case 'agua': return c.copy(C.leito);
      case 'vau': return c.copy(C.vau).lerp(C.leito, fine * 0.25);
      case 'estrada': { const r = lineDist(x, y, d.road).d; return c.copy(C.estrada).lerp(C.estradaBorda, smoothstep(1.4, 2.6, r) * 0.6 + (Math.abs(r - 1.1) < 0.35 ? 0.35 : 0)).lerp(C.pradoClaro, smoothstep(2.4, 6.5, r) * 0.8); }   // fora da faixa o pó esbate-se e a erva invade a berma
      case 'trilho': return c.copy(C.trilho);
      case 'socalco': return c.copy(Math.floor(z / 1.3) % 2 ? C.socalco : C.socalcoB).lerp(C.prado, mott * 0.3);
      case 'clareira': return c.copy(C.clareira).lerp(C.pradoClaro, mott * 0.5);
      default: return c.copy(C.prado);
    }
  };

  // --- chão ---
  let groundRef = null;
  {
    // malha do chão: 1 m no campo (o leito do ribeiro e as bermas precisam), 4 m na margem do diorama (as alturas e os
    // tipos vêm da mesma grelha; estradas e trilhos levam faixas próprias, nítidas, por cima)
    const axis = (lo, hi, size) => { const v = []; for (let a = lo; a < 0; a += marginStep) v.push(a); for (let a = 0; a < size; a += fieldStep) v.push(a); for (let a = size; a <= hi + 1e-6; a += marginStep) v.push(a); return v; };
    const xs = axis(map.x0, map.w + map.margin, map.w), ys = axis(map.y0, map.h + map.margin, map.h), nx = xs.length, ny = ys.length;
    const pos = new Float32Array(nx * ny * 3), col = new Float32Array(nx * ny * 3), c = new THREE.Color(), t = new THREE.Color();
    for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
      const k = j * nx + i, x = xs[i], y = ys[j], z = map.heightAt(x, y), kind = map.kindNameAt(x, y);
      pos.set([x, z, y], k * 3);
      // cor: mistura de cinco amostras do tipo de terreno à volta do vértice, com o ponto de amostragem deformado por ruído —
      // os limites do mato, do prado e da pedra deixam de seguir a grelha de 1 m (sem degraus) e ficam orgânicos
      const mott = fbm(x / 9, y / 9, 51), fine = noise(x / 2.2, y / 2.2, 52);
      const wx = (fbm(x / 7, y / 7, 101) - 0.5) * 2.2, wy = (fbm(x / 7 + 13, y / 7 + 5, 102) - 0.5) * 2.2;
      c.setRGB(0, 0, 0);
      for (const [ox, oy, w] of TAPS) {
        const sx = x + wx + ox, sy = y + wy + oy;
        kindColor(map.kindNameAt(sx, sy), sx, sy, z, mott, fine, t);
        c.r += t.r * w; c.g += t.g * w; c.b += t.b * w;
      }
      // variação de grande escala: manchas secas e húmidas, e tons mais quentes e mais frios, para o campo não ser uma cor plana
      if (kind !== 'agua' && kind !== 'estrada' && kind !== 'trilho' && kind !== 'granito') {
        const macro = fbm(x / 55, y / 55, 111), dry = smoothstep(0.5, 0.74, fbm(x / 23, y / 23, 112));
        c.lerp(t.copy(C.seco), dry * 0.52).lerp(t.copy(macro > 0.5 ? C.pradoClaro : C.souto), Math.abs(macro - 0.5) * 0.32);
      }
      // margens do ribeiro: seixos claros junto à água e uma faixa verde e húmida mais afastada
      const bank = lineDist(x, y, d.stream).d;
      if (kind !== 'agua' && kind !== 'vau' && bank < 11) {
        c.lerp(t.copy(C.humido), (1 - smoothstep(3, 11, bank)) * 0.5 * (kind === 'estrada' ? 0.3 : 1));
        c.lerp(t.copy(C.seixo), (1 - smoothstep(3.2, 4.8, bank)) * (0.4 + fine * 0.3));
      }
      // sombreado do relevo pintado (luz de noroeste, como o mapa ilustrado): as encostas viradas a sul e leste escurecem
      const e = 2, gx = (map.heightAt(x + e, y) - map.heightAt(x - e, y)) / (2 * e), gy = (map.heightAt(x, y + e) - map.heightAt(x, y - e)) / (2 * e);
      const shade = Math.max(0.68, Math.min(1.18, 1 + (gx * 0.62 + gy * 0.5) * -0.68));
      const slope = map.slopeAt(x, y);   // encostas fortes mostram a pedra
      if (slope > 0.45 && kind !== 'agua') c.lerp(t.copy(C.granitoEscuro), smoothstep(0.45, 1.1, slope) * 0.7);
      c.multiplyScalar((0.93 + fine * 0.12) * shade);
      const outside = Math.max(0, -x, x - map.w, -y, y - map.h);   // fora do campo jogável: mais seco e esbatido
      if (outside > 0) c.lerp(t.copy(C.seco), Math.min(0.35, outside / 120));
      col.set([c.r, c.g, c.b], k * 3);
    }
    const idx = [];
    for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) { const a = j * nx + i; idx.push(a, a + nx, a + 1, a + 1, a + nx, a + nx + 1); }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.BufferAttribute(col, 3));
    g.setIndex(idx); g.computeVertexNormals();
    groundRef = { col, xs, ys, nx, g };
    // grão fino: uma textura de ruído desenhada em canvas multiplica as cores (coordenadas do mundo, 6 m por repetição)
    const uv = new Float32Array(nx * ny * 2);
    for (let k = 0; k < nx * ny; k++) { uv[k * 2] = pos[k * 3] / 6; uv[k * 2 + 1] = pos[k * 3 + 2] / 6; }
    g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
    const groundMat = mat.clone(); groundMat.map = grainTexture();
    const ground = new THREE.Mesh(g, groundMat); ground.receiveShadow = true; ground.name = 'chao';
    group.add(ground); stats.groundTris = idx.length / 3;
  }

  // --- água: fita ao longo do ribeiro, à altura do perfil; mais clara e rasa no vau ---
  let water;
  {
    const len = lineLength(d.stream), step = 1.5, pos = [], col = [], idx = [], c = new THREE.Color();
    for (let a = 0, i = 0; a <= len; a += step, i++) {
      const p = pointAlong(d.stream, a), nxv = -Math.sin(p.facing), nyv = Math.cos(p.facing), fordK = smoothstep(16, 6, Math.hypot(p.x - d.ford.x, p.y - d.ford.y));
      const z = d.streamProf.at(a) - 0.45 + fordK * 0.28, half = 2.7 + fordK * 2.6 + (noise(a / 6, 1, 61) - 0.5) * 0.8;
      for (const s of [-1, 1]) { pos.push(p.x + nxv * half * s, z, p.y + nyv * half * s); c.copy(C.agua).lerp(C.aguaRasa, fordK * 0.75); col.push(c.r, c.g, c.b); }
      if (i) { const b = (i - 1) * 2; idx.push(b, b + 2, b + 1, b + 1, b + 2, b + 3); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
    g.setIndex(idx); g.computeVertexNormals();
    water = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.1, metalness: 0.05, transparent: true, opacity: 0.88, emissive: '#2c4a48', emissiveIntensity: 0.35 }));   // um pouco de luz própria: a água não fica negra na sombra
    water.receiveShadow = true; water.name = 'agua'; group.add(water);
  }

  const inField = (x, y, m = 0) => x > -m && y > -m && x < map.w + m && y < map.h + m;
  const kindAt = (x, y) => map.kindNameAt(x, y);
  const clearOf = (x, y, r) => lineDist(x, y, d.road).d > r && lineDist(x, y, d.stream).d > r * 0.8;
  const M = map.margin * 0.85;
  const scatters = [];
  const H = o => ({ ...o, z: map.heightAt(o.x, o.y) });
  /** Árvores, penedos e mato: modelo perto e longe, quem projeta sombra, a que distância desaparece. */
  const add = (name, near, far, items, opts) => { const sc = new Scatter(group, mat, name, near, far, items.map(H), opts); scatters.push(sc); stats[name] = items.length; return sc; };

  // --- faixas nítidas das estradas e dos trilhos, por cima do chão ---
  const strip = (pts, width, cols, lift, name) => {
    const L = lineLength(pts), pos = [], col = [], idx = [], n = cols.length, step = 1.2;
    let rows = 0;
    for (let a = 0; a <= L; a += step, rows++) {
      const p = pointAlong(pts, a), nxv = -Math.sin(p.facing), nyv = Math.cos(p.facing);
      cols.forEach(([off, color], j) => { const x = p.x + nxv * off * width / 2, y = p.y + nyv * off * width / 2; pos.push(x, map.heightAt(x, y) + lift, y); const cc = color.clone().multiplyScalar(0.94 + noise(a / 3, j, 63) * 0.1); col.push(cc.r, cc.g, cc.b); });
      if (rows) for (let j = 0; j < n - 1; j++) { const b = (rows - 1) * n + j; idx.push(b, b + n, b + 1, b + 1, b + n, b + n + 1); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
    g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 1, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
    m.receiveShadow = true; m.name = name; group.add(m);
  };
  const rut = C.estradaBorda.clone().multiplyScalar(0.85);
  strip(d.road, 5.4, [[-1, C.estradaBorda], [-0.62, C.estrada], [-0.42, rut], [-0.3, C.estrada], [0, C.estrada.clone().multiplyScalar(1.05)], [0.3, C.estrada], [0.42, rut], [0.62, C.estrada], [1, C.estradaBorda]], 0.05, 'estrada');
  for (const tr of d.trails) strip(tr, 1.4, [[-1, C.trilho.clone().lerp(C.prado, 0.5)], [0, C.trilho], [1, C.trilho.clone().lerp(C.prado, 0.5)]], 0.04, 'trilho');

  // --- árvores ---
  const oaks = [11, 23, 37].map(sd => [corkOak(sd), corkOak(sd, false, 0)]), holm = [41, 53].map(sd => [corkOak(sd, true), corkOak(sd, true, 0)]), pine = [stonePine(61), stonePine(61, 0)];
  const souto = scatter(rng, { x0: -M, y0: -M, x1: map.w + M, y1: map.h + M, r: 3.6, tries: 9000,
    accept: (x, y) => kindAt(x, y) === 'souto' && clearOf(x, y, 6) });
  const sobro = scatter(rng, { x0: -M, y0: -M, x1: map.w + M, y1: map.h + M, r: 8, tries: 5000, accept: (x, y) => {
    const k = kindAt(x, y);
    if (!clearOf(x, y, 6)) return false;
    if (k === 'sobreiral') return fbm(x / 25, y / 25, 71) > 0.35;
    if (k === 'prado' || k === 'seco') return rng.chance(inField(x, y) ? 0.05 : 0.22) && fbm(x / 40, y / 40, 72) > 0.5;   // árvores soltas e manchas fora do campo
    if (k === 'urze') return rng.chance(inField(x, y) ? 0.03 : 0.12);
    return false;
  } });
  const ridgeTrees = scatter(rng, { x0: -M, y0: -M, x1: map.w + M, y1: map.h + M, r: 11, tries: 2500, accept: (x, y) => {
    const near = d.ridge.some(p => Math.hypot(p.x - x, p.y - y) < 22) || y < -8;
    return near && kindAt(x, y) !== 'granito' && clearOf(x, y, 6) && rng.chance(0.35);
  } });
  const trees = (list, kinds, sMin, sMax, name) => kinds.forEach(([nearG, farG], t) => add(`${name}${t}`, nearG, farG,
    list.filter((_, i) => i % kinds.length === t).map(o => ({ ...o, s: rng.range(sMin, sMax), ry: rng.range(0, 6.28), tint: rng.range(0.85, 1.12), dz: -0.15 })),
    { shadow: true, radius: 4.5 }));
  trees(souto.filter((_, i) => i % 3), holm, 0.85, 1.25, 'azinheiras');
  trees([...souto.filter((_, i) => !(i % 3)), ...sobro], oaks, 0.8, 1.3, 'sobreiros');
  add('pinheiros', pine[0], pine[1], ridgeTrees.map(o => ({ ...o, s: rng.range(0.8, 1.15), ry: rng.range(0, 6.28), tint: rng.range(0.9, 1.1), dz: -0.2 })), { shadow: true, radius: 5 });
  stats.trees = souto.length + sobro.length + ridgeTrees.length;

  // --- granito: tors na crista e nas bermas da garganta, caos de blocos, pedras soltas ---
  const rocks = [];
  for (const t of d.tors) {
    const n = 3 + rng.int(0, 3);
    for (let k = 0; k < n; k++) {
      const a = rng.range(0, 6.28), dd = k ? rng.range(0.5, t.r * 0.7) : 0, s = (k ? rng.range(1.2, 2.4) : rng.range(2.6, 3.6));
      const x = t.x + Math.cos(a) * dd, y = t.y + Math.sin(a) * dd;
      rocks.push({ x, y, s, sy: s * rng.range(0.7, 1.0), dz: k > 2 ? s * 0.9 : s * 0.25, rx: rng.range(-0.25, 0.25), ry: rng.range(0, 6.28), rz: rng.range(-0.25, 0.25), tint: rng.range(0.88, 1.08) });
    }
  }
  scatter(rng, { x0: -M, y0: -M, x1: map.w + M, y1: map.h + M, r: 2.6, tries: 7000, accept: (x, y) => {
    const k = kindAt(x, y), slope = map.slopeAt(x, y);
    if (!clearOf(x, y, 3.2)) return false;
    if (k === 'granito') return true;
    if (k === 'urze') return fbm(x / 14, y / 14, 81) > 0.62;
    if (slope > 0.6) return rng.chance(0.5);
    return k === 'prado' && fbm(x / 18, y / 18, 82) > 0.7 && rng.chance(0.3);
  } }).forEach(o => { const s = rng.range(0.35, 1.25); rocks.push({ ...o, s, sy: s * rng.range(0.55, 0.9), dz: s * 0.15, ry: rng.range(0, 6.28), rx: rng.range(-0.2, 0.2), tint: rng.range(0.85, 1.08) }); });
  const boulders = [1, 2, 3, 4].map(sd => [boulder(sd), boulder(sd, 0)]);
  // os penedos grandes (tors, bermas) projetam sombra e veem-se de longe; as pedras soltas não projetam e somem ao longe
  boulders.forEach(([nearG, farG], t) => {
    const mine = rocks.filter((_, i) => i % 4 === t);
    add(`penedos${t}`, nearG, farG, mine.filter(o => o.s >= 1.6), { shadow: true, radius: 3.6 });
    add(`pedras${t}`, nearG, farG, mine.filter(o => o.s < 1.6), { radius: 1.6, cull: 230 });
  });
  stats.rocks = rocks.length;


  // --- sombra de contacto: o chão escurece debaixo das copas e junto aos penedos (assenta as coisas no terreno e dá profundidade) ---
  {
    const { col, xs, ys, nx, g } = groundRef, lb = (arr, v) => { let lo = 0, hi = arr.length; while (lo < hi) { const m = (lo + hi) >> 1; if (arr[m] < v) lo = m + 1; else hi = m; } return lo; };
    const darken = (x, y, rad, amt) => {
      for (let j = lb(ys, y - rad); j < ys.length && ys[j] <= y + rad; j++) for (let i = lb(xs, x - rad); i < nx && xs[i] <= x + rad; i++) {
        const dd = Math.hypot(xs[i] - x, ys[j] - y); if (dd >= rad) continue;
        const k = (j * nx + i) * 3, f = 1 - amt * (1 - dd / rad) ** 2;
        col[k] *= f; col[k + 1] *= f; col[k + 2] *= f;
      }
    };
    for (const o of [...souto, ...sobro]) darken(o.x, o.y, 3.6, 0.3);
    for (const o of ridgeTrees) darken(o.x, o.y, 4, 0.28);
    for (const o of rocks) darken(o.x, o.y, 0.9 + o.s * 1.1, 0.3);
    g.attributes.color.needsUpdate = true;
  }

  // --- urze, giesta, fetos e erva (sem sombra: são baixos; ao longe desbastam-se e somem) ---
  const scrub = scatter(rng, { x0: -M, y0: -M, x1: map.w + M, y1: map.h + M, r: 1.7, tries: 26000, accept: (x, y) => {
    const k = kindAt(x, y);
    if (!clearOf(x, y, 3)) return false;
    if (k === 'urze') return { tone: fbm(x / 6, y / 6, 91) };
    if (k === 'sobreiral' || k === 'seco') return fbm(x / 10, y / 10, 92) > 0.6 ? { tone: 0.3 } : false;
    if (k === 'souto') return rng.chance(0.25) ? { tone: 0.15, fern: true } : false;
    return false;
  } });
  const heathColor = o => o.fern ? new THREE.Color('#5d6e32') : o.tone > 0.66 ? new THREE.Color('#c9a536') : o.tone > 0.42 ? new THREE.Color('#87607a') : new THREE.Color('#6e6045');
  add('mato', paint(lump(0.5, 0, 0.6, 3, 0.3), new THREE.Color('#ffffff')), null, scrub.map(o => {
    const sc = rng.range(0.6, 1.25) * 0.85;   // a urze é mais baixa do que parecia de perto
    return { ...o, s: sc, sy: sc * rng.range(0.7, 1.2), dz: 0.12, ry: rng.range(0, 6.28), color: heathColor(o).multiplyScalar(rng.range(0.85, 1.12)) };
  }), { radius: 1, thin: 110 });   // a urze e a giesta são a identidade do vale vista de cima: desbastam-se ao longe, não somem
  const grass = scatter(rng, { x0: -10, y0: -10, x1: map.w + 10, y1: map.h + 10, r: 0.9, tries: 30000, accept: (x, y) => ['prado', 'clareira', 'seco', 'sobreiral'].includes(kindAt(x, y)) && fbm(x / 11, y / 11, 95) > 0.64 && clearOf(x, y, 2.6) });
  add('erva', paint(lump(0.32, 0, 0.45, 9, 0.35).translate(0, 0.08, 0), new THREE.Color('#ffffff')), null, grass.map(o => {
    const sc = 0.7 + rng.next() * 0.8;
    return { ...o, s: sc, sy: sc * (0.7 + rng.next() * 0.6), color: new THREE.Color().setHSL(0.17 + rng.next() * 0.05, 0.38, 0.17 + rng.next() * 0.07) };
  }), { radius: 0.5, cull: 90 });

  // --- socalcos: muros de pedra seca nas quebras dos degraus (baixos: sem sombra) ---
  {
    const walls = [], step = 1.3;
    for (let y = 0; y < map.h; y += 1) for (let x = 0; x < map.w; x += 1) {
      if (kindAt(x, y) !== 'socalco') continue;
      const a = Math.floor(map.heightAt(x, y) / step), b = Math.floor(map.heightAt(x, y + 1) / step), c2 = Math.floor(map.heightAt(x + 1, y) / step);
      if (a !== b || a !== c2) walls.push({ x, y, s: 1, sx: 1.1, sy: rng.range(0.5, 0.75), sz: 0.55, ry: rng.range(-0.3, 0.3), tint: rng.range(0.85, 1.05) });
    }
    add('muros', paint(new THREE.BoxGeometry(1, 1, 1).translate(0, 0.35, 0), C.granitoEscuro, 0.15), null, walls, { radius: 1, cull: 260 });
  }
  // pedras de passar no ribeiro, onde o segundo trilho o atravessa
  {
    const tr = d.trails[1], stones = [];
    for (let a = 0; a < lineLength(tr); a += 0.8) { const p = pointAlong(tr, a); if (kindAt(p.x, p.y) === 'agua') stones.push({ x: p.x + rng.range(-0.3, 0.3), y: p.y + rng.range(-0.3, 0.3), s: rng.range(0.45, 0.6), sy: 0.35, dz: -0.05, ry: rng.range(0, 6) }); }
    add('poldras', boulders[0][0], null, stones, { radius: 0.6, cull: 200 });
  }
  // casa de pastor nos socalcos (o modelo do mapa estratégico, à escala real)
  if (roundhouse) {
    const t = d.terraces, cx = t.reduce((s, p) => s + p.x, 0) / t.length, cy = t.reduce((s, p) => s + p.y, 0) / t.length;
    const house = roundhouse.clone(); house.scale.multiplyScalar(0.5);
    house.position.set(cx + 4, map.heightAt(cx + 4, cy) - 0.2, cy); house.rotation.y = 0.6;
    house.traverse(o => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
    group.add(house);
  }
  const frustum = new THREE.Frustum(), pv = new THREE.Matrix4(), last = new THREE.Vector3(Infinity, 0, 0), lastDir = new THREE.Vector3();
  return {
    group, water, stats, scatters,
    /**
     * Escolhe o que se desenha a partir da câmara (instâncias visíveis, detalhe perto/longe, mato desbastado). Barato:
     * só refaz quando a câmara se mexe. `quality` = { lodNear, cullFar (escala), scrubKeep, grass }.
     */
    update(camera, quality, force = false) {
      const dir = camera.getWorldDirection(new THREE.Vector3());
      if (!force && last.distanceTo(camera.position) < 0.5 && lastDir.dot(dir) > 0.9995) return;
      last.copy(camera.position); lastDir.copy(dir);
      camera.updateMatrixWorld(); pv.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse); frustum.setFromProjectionMatrix(pv);
      let drawn = 0;
      for (const sc of scatters) {
        const keep = sc.name === 'mato' ? quality.scrubKeep : sc.name === 'erva' ? (quality.grass ? 1 : 0) : 1;
        drawn += sc.update(camera.position, frustum, { lodNear: quality.lodNear, cullScale: quality.cullFar / 340, keep });
      }
      stats.drawn = drawn;
    },
  };
}

/** Textura de grão (erva e terra) desenhada em canvas: tons próximos do branco para multiplicar as cores do chão. */
function grainTexture() {
  if (typeof document === 'undefined') return null;
  const S = 256, cv = document.createElement('canvas'); cv.width = cv.height = S;
  const ctx = cv.getContext('2d'), rng = makeRng(99);
  ctx.fillStyle = '#ececec'; ctx.fillRect(0, 0, S, S);
  for (let i = 0; i < 2600; i++) {   // traços curtos de erva e pintas de terra
    const x = rng.range(0, S), y = rng.range(0, S), l = rng.range(2, 6), a = rng.range(-0.5, 0.5) - Math.PI / 2, v = Math.round(rng.range(200, 255));
    ctx.strokeStyle = `rgba(${v},${v},${Math.round(v * 0.95)},0.55)`; ctx.lineWidth = rng.range(0.6, 1.4);
    ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l); ctx.stroke();
  }
  for (let i = 0; i < 500; i++) { const v = Math.round(rng.range(185, 225)); ctx.fillStyle = `rgba(${v},${Math.round(v * 0.96)},${Math.round(v * 0.9)},0.5)`; ctx.fillRect(rng.range(0, S), rng.range(0, S), rng.range(1, 3), rng.range(1, 3)); }
  const t = new THREE.CanvasTexture(cv); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return t;
}

function smoothstep(a, b, x) { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); }
export { KINDS };
