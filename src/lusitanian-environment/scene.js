// The 60 × 60 m Lusitanian environment prototype.
//
// Six generated GLBs (cork oak, Iberian oak, heather, bracken, boulder, outcrop) instanced over a hand-placed diorama:
// a graded dirt road, a granite rise, a dense cork-oak wood and a sparse Iberian-oak copse. Existing Sentinel soldiers
// and one existing Roman draft team (assets/chars and assets/roman-logistics, both read-only) give scale.
//
// The O Vau comparison swaps the same placements for the tactical prototype's current recipe — cylinder trunk,
// icosahedron crown, dodecahedron rock — so the style change can be judged at the three tactical distances.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import { SCENE, buildLayout, heightAt, roadAt, roadNearest, fbm, ROAD_LENGTH } from './layout.js';
import { loadSentinelChars, makeLegionary, poseLegionary } from '../roman-logistics/legionary.js';
import { loadLusitanianChars, makeLusitanian, poseLusitanian } from './figures.js';

export const SKY = new THREE.Color('#c7c1a6');
export const FOG = { near: 72, far: 190 };

const LOD_RE = /_LOD[01]$/;
const UP = new THREE.Vector3(0, 1, 0);
const COL = {
  grass: new THREE.Color('#9aa35e'),
  dry: new THREE.Color('#c2b076'),
  grove: new THREE.Color('#6d7838'),
  granite: new THREE.Color('#a8a294'),
  earth: new THREE.Color('#b09062'),
  legacyGround: new THREE.Color('#6d7444'),
  legacyGroundDark: new THREE.Color('#4f5a30'),
};

function gradientSky() {
  const geo = new THREE.SphereGeometry(260, 32, 16);
  const mat = new THREE.ShaderMaterial({
    side: THREE.BackSide,
    depthWrite: false,
    uniforms: {
      top: { value: new THREE.Color('#7e9aa6') },
      horizon: { value: new THREE.Color('#d6cfaf') },
      bottom: { value: new THREE.Color('#8d8664') },
    },
    vertexShader: 'varying vec3 vP; void main(){ vP = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
    fragmentShader: `varying vec3 vP; uniform vec3 top; uniform vec3 horizon; uniform vec3 bottom;
      void main(){ float h = normalize(vP).y;
        vec3 c = h > 0.0 ? mix(horizon, top, pow(min(1.0, h * 1.4), 0.7)) : mix(horizon, bottom, min(1.0, -h * 3.0));
        gl_FragColor = vec4(c, 1.0); }`,
  });
  const sky = new THREE.Mesh(geo, mat);
  sky.name = 'sky';
  return sky;
}

function groveWeight(x, z) {
  let v = 0;
  for (const g of SCENE.groves) {
    const d = Math.hypot(x - g.x, z - g.z);
    v = Math.max(v, (1 - Math.min(1, Math.max(0, (d - g.r * 0.5) / (g.r * 0.75)))) * g.understory);
  }
  return v;
}

function ridgeWeight(x, z) {
  const d = Math.hypot(x - SCENE.ridge.x, z - SCENE.ridge.z);
  return 1 - Math.min(1, Math.max(0, (d - SCENE.ridge.r * 0.25) / (SCENE.ridge.r * 0.9)));
}

/** Ground mesh: vertex-coloured terrain (new palette) plus the O Vau flat palette for the comparison toggle. */
function buildGround(renderer, groundColor, groundNormal) {
  const group = new THREE.Group();
  group.name = 'ground';
  // the detailed 60 m diorama sits in a wider apron of the same ground, so the play area does not end in a cut edge
  const seg = 180;
  const geo = new THREE.PlaneGeometry(SCENE.size * 2.6, SCENE.size * 2.6, seg, seg);
  geo.rotateX(-Math.PI / 2);
  const pos = geo.attributes.position;
  const col = new Float32Array(pos.count * 3);
  const legacy = new Float32Array(pos.count * 3);
  const c = new THREE.Color();
  const hash = (i, k) => Math.abs(Math.sin(i * 12.9898 + k * 78.233) * 43758.5453) % 1;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i), z = pos.getZ(i);
    const y = heightAt(x, z);
    pos.setY(i, y);
    const n = Math.abs(Math.sin(x * 1.7 + z * 2.3)) * 0.5 + Math.abs(Math.sin(x * 0.31 - z * 0.47)) * 0.5;
    const broad = fbm(x * 0.075 + 5, z * 0.075 - 2);
    const broad2 = fbm(x * 0.16 - 9, z * 0.16 + 4);
    const slope = Math.max(
      Math.abs(heightAt(x + 0.6, z) - y), Math.abs(heightAt(x, z + 0.6) - y),
    ) / 0.6;
    c.copy(COL.dry).lerp(COL.grass, 0.25 + n * 0.55 + broad2 * 0.25);
    c.lerp(COL.grove, groveWeight(x, z) * 0.85 + Math.max(0, broad - 0.56) * 0.9);
    c.lerp(COL.dry, Math.max(0, broad2 - 0.6) * 0.7);
    const rd = roadNearest(x, z).d;
    c.lerp(COL.earth, Math.max(0, 1 - Math.abs(rd - 3.6) / 2.2) * 0.35);
    c.lerp(COL.granite, ridgeWeight(x, z) * (0.25 + Math.min(0.55, slope * 1.4)));
    const r = Math.hypot(x, z);
    c.lerp(COL.earth, Math.max(0, (Math.hypot(x - SCENE.ridge.x, z - SCENE.ridge.z) - SCENE.ridge.r) / 30) * 0.0);
    c.lerp(COL.earth, Math.max(0, slope - 0.22) * 1.1);
    c.multiplyScalar((0.9 + hash(i, 3) * 0.16) * 1.12);
    col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b;
    // the O Vau recipe: flat dark green inside the woods, flat green outside
    const lg = COL.legacyGround.clone().lerp(COL.legacyGroundDark, groveWeight(x, z) * 0.9);
    lg.multiplyScalar(0.85 + n * 0.25);
    legacy[i * 3] = lg.r; legacy[i * 3 + 1] = lg.g; legacy[i * 3 + 2] = lg.b;
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  geo.computeVertexNormals();
  const mat = new THREE.MeshStandardMaterial({
    map: groundColor, normalMap: groundNormal, normalScale: new THREE.Vector2(0.7, 0.7),
    vertexColors: true, roughness: 0.98, metalness: 0,
  });
  const ground = new THREE.Mesh(geo, mat);
  ground.name = 'terrain-new';
  ground.receiveShadow = true;
  group.add(ground);

  const legacyGeo = geo.clone();
  legacyGeo.setAttribute('color', new THREE.BufferAttribute(legacy, 3));
  const legacyGround = new THREE.Mesh(legacyGeo, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.98 }));
  legacyGround.name = 'terrain-ovau';
  legacyGround.receiveShadow = true;
  legacyGround.visible = false;
  group.add(legacyGround);
  group.userData.legacyGround = legacyGround;
  group.userData.newGround = ground;
  return group;
}

/** Graded dirt track: seven columns, pale crown, two darker wheel ruts, ragged edges. */
function buildRoad() {
  // outer columns are a worn earth shoulder, so the track does not end in a hard line on the grass
  const cols = [-1.65, -1.3, -0.95, -0.5, 0, 0.5, 0.95, 1.3, 1.65];
  const steps = Math.ceil(ROAD_LENGTH / 0.5);
  const pos = [];
  const col = [];
  const idx = [];
  const color = new THREE.Color();
  for (let i = 0; i <= steps; i++) {
    const s = Math.min(ROAD_LENGTH, i / steps * ROAD_LENGTH);
    const p = roadAt(s);
    const nx = Math.cos(p.yaw), nz = -Math.sin(p.yaw);
    for (let k = 0; k < cols.length; k++) {
      const o = cols[k];
      const wobble = Math.sin(s * 0.8 + k * 2.1) * 0.08 + Math.sin(s * 0.27 + k) * 0.12;
      // taper the last metres to a point so the track fades into the meadow instead of ending on a cut edge
      const taper = Math.min(1, s / 4) * Math.min(1, (ROAD_LENGTH - s) / 4);
      const off = (o * (1 + (k === 0 || k === cols.length - 1 ? 0.12 : 0.04)) + wobble) * (0.12 + 0.88 * taper);
      const x = p.x + nx * off;
      const z = p.z + nz * off;
      pos.push(x, heightAt(x, z) + 0.025, z);
      const rut = Math.abs(Math.abs(o) - 0.68) < 0.5 ? 0.68 : 1.0;
      const shoulder = Math.abs(o) > 1.2;
      const edge = k === 0 || k === cols.length - 1 ? 0.9 : 1;
      color.set(shoulder ? '#7a6b42' : '#ab8d5b').multiplyScalar(rut * edge * (0.9 + Math.abs(Math.sin(s * 2.3 + k)) * 0.16) * (0.55 + 0.45 * taper));
      col.push(color.r, color.g, color.b);
    }
    if (i) {
      const b = i * cols.length;
      for (let k = 0; k < cols.length - 1; k++) {
        idx.push(b - cols.length + k, b - cols.length + k + 1, b + k);
        idx.push(b - cols.length + k + 1, b + k + 1, b + k);
      }
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  const road = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({
    vertexColors: true, roughness: 1, side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2,
  }));
  road.name = 'road';
  road.receiveShadow = true;
  return road;
}

/** Small crossed blades: ground detail that reads as grass without another texture. */
function tuftGeometry() {
  const pos = [];
  const idx = [];
  for (let b = 0; b < 3; b++) {
    const a = b / 3 * Math.PI;
    const dx = Math.cos(a) * 0.055, dz = Math.sin(a) * 0.055;
    const bend = 0.09 * Math.sin(a * 2.3);
    const base = pos.length / 3;
    pos.push(-dx, 0, -dz, dx, 0, dz, bend, 0.32 + 0.1 * (b % 2), 0);
    idx.push(base, base + 1, base + 2);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

function meshesUnder(root) {
  const out = [];
  root.traverse((o) => { if (o.isMesh && !o.isSkinnedMesh) out.push(o); });
  return out;
}

function instancedFor(gltf, id, items, lod, { castShadow }) {
  const root = gltf.scene.getObjectByName(`env_${id}_${lod}`);
  if (!root) throw new Error(`GLB ${id} has no env_${id}_${lod}`);
  const group = new THREE.Group();
  group.name = `${id}-${lod}`;
  const matrix = new THREE.Matrix4();
  const q = new THREE.Quaternion();
  const scale = new THREE.Vector3();
  const p = new THREE.Vector3();
  for (const mesh of meshesUnder(root)) {
    const mat = mesh.material;
    const inst = new THREE.InstancedMesh(mesh.geometry, mat, items.length);
    inst.name = `${id}-${lod}-${mat.name}`;
    inst.castShadow = castShadow;
    inst.receiveShadow = true;
    // the instance matrices are not part of the mesh's own bounding sphere, so let the whole group stay in the pass
    inst.frustumCulled = false;
    items.forEach((it, i) => {
      q.setFromAxisAngle(UP, it.yaw ?? 0);
      scale.setScalar(it.scale ?? 1);
      p.set(it.x, (it.y ?? 0) - 0.02, it.z);
      matrix.compose(p, q, scale);
      inst.setMatrixAt(i, matrix);
    });
    inst.instanceMatrix.needsUpdate = true;
    if (mat.map && mat.alphaTest > 0) {
      // alpha-tested foliage must clip in the shadow map too, or every leaf card casts a solid rectangle
      inst.customDepthMaterial = new THREE.MeshDepthMaterial({
        depthPacking: THREE.RGBADepthPacking, map: mat.map, alphaTest: mat.alphaTest,
      });
    }
    group.add(inst);
  }
  return group;
}

/** The current O Vau recipe, on the same placements: cylinder trunk, icosahedron crown, dodecahedron rock. */
function buildLegacy(layout) {
  const group = new THREE.Group();
  group.name = 'ovau-recipe';
  const trunkGeo = new THREE.CylinderGeometry(0.18, 0.28, 2.6, 6);
  const crownGeo = new THREE.IcosahedronGeometry(1.7, 1);
  crownGeo.scale(1, 0.62, 1);
  const trunkMat = new THREE.MeshStandardMaterial({ color: '#4a3826', roughness: 1 });
  const crownMat = new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.9, flatShading: true });
  const trunk = new THREE.InstancedMesh(trunkGeo, trunkMat, layout.trees.length);
  const crown = new THREE.InstancedMesh(crownGeo, crownMat, layout.trees.length);
  const m = new THREE.Matrix4();
  const q = new THREE.Quaternion();
  const cc = new THREE.Color();
  layout.trees.forEach((t, i) => {
    const s = t.scale;
    q.setFromAxisAngle(UP, t.yaw);
    m.compose(new THREE.Vector3(t.x, t.y + 1.3 * s, t.z), q, new THREE.Vector3(s, s, s));
    trunk.setMatrixAt(i, m);
    m.compose(new THREE.Vector3(t.x, t.y + 3.1 * s, t.z), q, new THREE.Vector3(s, s, s));
    crown.setMatrixAt(i, m);
    crown.setColorAt(i, cc.setHSL(0.24 + (i % 7) * 0.008, 0.38, 0.2 + (i % 5) * 0.016));
  });
  for (const o of [trunk, crown]) {
    o.castShadow = true;
    o.receiveShadow = true;
    group.add(o);
  }
  const rockGeo = new THREE.DodecahedronGeometry(1, 0);
  const rock = new THREE.InstancedMesh(rockGeo, new THREE.MeshStandardMaterial({ color: '#8b857a', roughness: 0.9, flatShading: true }), layout.rocks.length);
  layout.rocks.forEach((r, i) => {
    q.setFromEuler(new THREE.Euler(0.1 * i, r.yaw, 0));
    m.compose(new THREE.Vector3(r.x, r.y + 0.35 * r.scale, r.z), q, new THREE.Vector3(r.scale * 1.2, r.scale * 0.8, r.scale));
    rock.setMatrixAt(i, m);
  });
  rock.castShadow = true;
  rock.receiveShadow = true;
  group.add(rock);
  const tufts = new THREE.InstancedMesh(new THREE.ConeGeometry(0.18, 0.55, 4),
    new THREE.MeshStandardMaterial({ color: '#7d8a4a', roughness: 1 }), 420);
  layout.grass.slice(0, 420).forEach((g, i) => {
    m.compose(new THREE.Vector3(g.x, g.y + 0.2, g.z), q.setFromAxisAngle(UP, g.yaw), new THREE.Vector3(1, 0.7, 1));
    tufts.setMatrixAt(i, m);
  });
  group.add(tufts);
  return group;
}

function collectionTriangles(group) {
  let tris = 0;
  group.traverse((o) => {
    if (!o.isMesh) return;
    const n = o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count;
    const count = o.isInstancedMesh ? o.count : 1;
    tris += n / 3 * count;
  });
  return Math.round(tris);
}

/** Build everything. Returns the scene group, view handling, instance stats and comparison state. */
export async function buildEnvironment({ manifest, modelDir, romanManifest, romanModelDir, renderer }) {
  const group = new THREE.Group();
  group.name = 'lusitanian-environment';
  const layout = buildLayout();
  const loader = new GLTFLoader();
  const [assets, roman] = await Promise.all([
    Promise.all(Object.keys(manifest.assets).map(async (id) => [id, await loader.loadAsync(`${modelDir}${id}.glb`)])),
    Promise.all(['cart', 'yoke', 'ox'].map(async (id) => [id, await loader.loadAsync(`${romanModelDir}${id}.glb`)])),
  ]);
  const gltfs = Object.fromEntries(assets);
  const romanGltfs = Object.fromEntries(roman);

  const texLoader = new THREE.TextureLoader();
  const [groundColor, groundNormal] = await Promise.all([
    texLoader.loadAsync(new URL('../../assets/lusitanian-environment/scene/ground_color.jpg', import.meta.url).href),
    texLoader.loadAsync(new URL('../../assets/lusitanian-environment/scene/ground_normal.jpg', import.meta.url).href),
  ]);
  for (const t of [groundColor, groundNormal]) {
    t.wrapS = THREE.RepeatWrapping;
    t.wrapT = THREE.RepeatWrapping;
    t.repeat.set(SCENE.size * 2.6 / 6.0, SCENE.size * 2.6 / 6.0);
  }
  groundColor.colorSpace = THREE.SRGBColorSpace;
  groundColor.anisotropy = 8;
  groundNormal.anisotropy = 8;
  group.add(gradientSky());
  const ground = buildGround(renderer, groundColor, groundNormal);
  group.add(ground);
  group.add(buildRoad());

  const byAsset = (asset) => layout.trees.filter((t) => t.asset === asset).concat(
    layout.rocks.filter((r) => r.asset === asset), layout.shrubs.filter((s) => s.asset === asset));
  const lods = { LOD0: new THREE.Group(), LOD1: new THREE.Group() };
  for (const lod of ['LOD0', 'LOD1']) {
    for (const id of Object.keys(manifest.assets)) {
      const items = byAsset(id);
      if (!items.length) continue;
      const isTree = id.endsWith('_oak');
      lods[lod].add(instancedFor(gltfs[id], id, items, lod, { castShadow: isTree || id.startsWith('granite') }));
    }
  }
  group.add(lods.LOD0, lods.LOD1);
  lods.LOD1.visible = false;

  const grass = new THREE.InstancedMesh(tuftGeometry(), new THREE.MeshStandardMaterial({ color: '#8a8c4c', roughness: 1 }), layout.grass.length);
  const m = new THREE.Matrix4();
  const q = new THREE.Quaternion();
  const cc = new THREE.Color();
  layout.grass.forEach((g, i) => {
    m.compose(new THREE.Vector3(g.x, g.y - 0.01, g.z), q.setFromAxisAngle(UP, g.yaw), new THREE.Vector3(g.scale, g.scale, g.scale));
    grass.setMatrixAt(i, m);
    grass.setColorAt(i, cc.setHSL(0.16 + (i % 9) * 0.005, 0.28, 0.26 + (i % 7) * 0.012));
  });
  grass.name = 'grass-tufts';
  grass.receiveShadow = true;
  group.add(grass);

  // soldiers for scale: five Romans on the road, seven Lusitanians in cover
  const [chars, lusChars] = await Promise.all([loadSentinelChars(), loadLusitanianChars()]);
  const figures = [];
  let romanIndex = 0;
  for (const f of layout.figures) {
    if (f.kind === 'roman') {
      const rig = makeLegionary(chars, { hairColor: [0x2a1d14, 0x3b2a1e, 0x1c1410, 0x4a3524, 0x342218][romanIndex % 5] });
      rig.root.position.set(f.x, f.y - 0.01, f.z);
      rig.root.rotation.y = f.yaw;
      poseLegionary(rig, 0, 1);
      group.add(rig.root);
      figures.push({ rig, kind: 'roman' });
      romanIndex++;
    } else {
      const outfits = ['body_lusitano', 'body_lusitano_b', 'body_lusitano_c', 'body_lusitano_d'];
      const rig = makeLusitanian(lusChars, {
        outfit: outfits[figures.length % outfits.length],
        hair: figures.length % 3 === 0 ? 'hair_beard' : 'hair_long',
        hairColor: [0x241910, 0x3a281a, 0x181008][figures.length % 3],
      });
      rig.root.position.set(f.x, f.y - 0.01, f.z);
      rig.root.rotation.y = f.yaw;
      poseLusitanian(rig, { crouch: f.pose === 'crouch' && figures.length % 2 === 0 });
      group.add(rig.root);
      figures.push({ rig, kind: 'lusitanian' });
    }
  }

  // one existing Roman draft team, halted on the road
  const team = new THREE.Group();
  team.name = 'roman-draft-team';
  const hitch = romanManifest.hitch;
  const cart = romanGltfs.cart.scene.clone(true);
  cart.traverse((o) => { if (LOD_RE.test(o.name)) o.visible = o.name.endsWith('_LOD0'); });
  team.add(cart);
  const yoke = romanGltfs.yoke.scene.clone(true);
  yoke.traverse((o) => { if (LOD_RE.test(o.name)) o.visible = o.name.endsWith('_LOD0'); });
  yoke.position.fromArray(hitch.yoke.position);
  team.add(yoke);
  const oxen = [];
  const idle = romanGltfs.ox.animations.find((c) => c.name === 'Idle');
  for (const [name, pos] of [['ox_left', hitch.ox.left], ['ox_right', hitch.ox.right]]) {
    const ox = cloneSkinned(romanGltfs.ox.scene);
    ox.name = name;
    ox.traverse((o) => { if (LOD_RE.test(o.name)) o.visible = o.name.endsWith('_LOD0'); });
    ox.position.fromArray(pos);
    const mixer = new THREE.AnimationMixer(ox);
    if (idle) mixer.clipAction(idle).play();
    oxen.push(mixer);
    team.add(ox);
  }
  team.position.set(layout.team.x, layout.team.y, layout.team.z);
  team.rotation.y = layout.team.yaw;
  team.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  group.add(team);

  const legacy = buildLegacy(layout);
  legacy.visible = false;
  group.add(legacy);

  const api = {
    group,
    layout,
    figures,
    team,
    lods,
    legacy,
    ground,
    lod: 'LOD0',
    comparing: false,
    view: 'distant',

    setLod(lod) {
      this.lod = lod;
      lods.LOD0.visible = lod === 'LOD0';
      lods.LOD1.visible = lod === 'LOD1';
      cart.traverse((o) => { if (/^log_.*_LOD[01]$/.test(o.name)) o.visible = o.name.endsWith(`_${lod}`); });
    },

    setComparison(on) {
      this.comparing = on;
      legacy.visible = on;
      lods.LOD0.visible = !on && this.lod === 'LOD0';
      lods.LOD1.visible = !on && this.lod === 'LOD1';
      grass.visible = !on;
      ground.userData.newGround.visible = !on;
      ground.userData.legacyGround.visible = on;
    },

    update(dt) {
      for (const mixer of oxen) mixer.update(dt);
    },

    get figureTriangles() {
      let tris = 0;
      for (const f of figures) f.rig.root.traverse((o) => {
        if (!o.isMesh) return;
        tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3;
      });
      team.traverse((o) => {
        if (!o.isMesh) return;
        tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3;
      });
      return Math.round(tris);
    },

    get vegetationTriangles() {
      return this.comparing ? collectionTriangles(legacy) : collectionTriangles(lods[this.lod]);
    },

    counts() {
      const count = (list) => list.length;
      return {
        trees: count(layout.trees), cork: layout.trees.filter((t) => t.asset === 'cork_oak').length,
        iberian: layout.trees.filter((t) => t.asset === 'iberian_oak').length,
        heather: layout.shrubs.filter((s) => s.asset === 'heather').length,
        fern: layout.shrubs.filter((s) => s.asset === 'fern').length,
        boulders: layout.rocks.filter((r) => r.asset === 'granite_boulder').length,
        outcrops: layout.rocks.filter((r) => r.asset === 'granite_outcrop').length,
        grass: layout.grass.length,
        romans: layout.figures.filter((f) => f.kind === 'roman').length,
        lusitanians: layout.figures.filter((f) => f.kind === 'lusitanian').length,
        oxen: 2, carts: 1,
      };
    },

    dispose() {
      group.traverse((o) => { if (o.isMesh) o.geometry?.dispose?.(); });
      group.removeFromParent();
    },
  };
  return api;
}
