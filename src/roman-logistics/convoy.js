// Presentation scene: a three-cart Roman supply convoy with its draft teams and an escort, standing on the O Vau field.
//
// Terrain, road, stream, woods and rocks come from the tactical prototype's own field data (src/tactical/proto/field.js)
// and its height function (src/tactical/proto/view.js), imported read-only: this page draws that ground with the same
// recipe instead of copying or editing the game's renderer. Nothing here is imported by the game.
import * as THREE from 'three';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import { FIELD, ROAD, WOODS, ROCKS, STREAM } from '../tactical/proto/field.js';
import { heightAt } from '../tactical/proto/view.js';
import { loadSentinelChars, makeLegionary, poseLegionary } from './legionary.js';

export const SKY = new THREE.Color('#c9cdbd');
export const FOG = { near: 170, far: 380 };

const CART_SPACING = 9.0;        // metres between cart ground pivots along the road
const ESCORT_RANKS = 4;
const ESCORT_FILES = 2;
const ESCORT_GAP = 3.2;          // metres behind the rear cart
const ROAD_LIFT = 0.04;

const COLORS = {
  ground: new THREE.Color('#6d7444'),
  groundDark: new THREE.Color('#4f5a30'),
  road: new THREE.Color('#a48a5a'),
  water: new THREE.Color('#58767c'),
  edge: new THREE.Color('#7c7650'),
};

const CARGO = {
  loaded: null,
  partial: ['cargo_sack_2', 'cargo_amphora_2', 'cargo_rope'],
  empty: 'all',
};

const hash = (x, y) => { const s = Math.sin(x * 127.1 + y * 311.7) * 43758.5453; return s - Math.floor(s); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

function ribbon(points, width, y, color, jitter = 0) {
  const pos = [], col = [], idx = [], c = new THREE.Color(color), pts = [];
  for (let i = 0; i < points.length - 1; i++) {
    const a = points[i], b = points[i + 1], n = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / 2);
    for (let k = 0; k < n; k++) pts.push({ x: a.x + (b.x - a.x) * k / n, y: a.y + (b.y - a.y) * k / n });
  }
  pts.push(points[points.length - 1]);
  pts.forEach((p, i) => {
    const q = pts[Math.min(i + 1, pts.length - 1)], o = pts[Math.max(i - 1, 0)];
    const dx = q.x - o.x, dy = q.y - o.y, l = Math.hypot(dx, dy) || 1, nx = -dy / l, ny = dx / l;
    for (const s of [-1, 1]) {
      const w = width / 2 * (1 + (vnoise(p.x * 0.3, s * 9) - 0.5) * jitter);
      pos.push(p.x + nx * w * s, y + heightAt(p.x, p.y), p.y + ny * w * s);
      const v = 0.88 + vnoise(p.x * 0.5, p.y * 0.5 + s) * 0.2;
      col.push(c.r * v, c.g * v, c.b * v);
    }
    if (i) { const b = i * 2; idx.push(b - 2, b - 1, b, b - 1, b + 1, b); }
  });
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

/** The O Vau field: ground, road, stream, grass, cork-oak woods and rocks — the prototype's own recipe. */
function buildTerrain() {
  const group = new THREE.Group();
  group.name = 'ovau-terrain';

  const W = 340, H = 280, geo = new THREE.PlaneGeometry(W, H, 170, 140);
  geo.rotateX(-Math.PI / 2);
  geo.translate(FIELD.w / 2, 0, FIELD.h / 2);
  const p = geo.attributes.position, col = new Float32Array(p.count * 3), c = new THREE.Color();
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getZ(i);
    p.setY(i, heightAt(x, y));
    let wood = 0;
    for (const w of WOODS) {
      wood = Math.max(wood, 1 - Math.min(1, Math.max(0, (Math.hypot(x - w.x, y - w.y) - w.r * 0.75) / (w.r * 0.45))));
    }
    const n = vnoise(x * 0.08, y * 0.08) * 0.6 + vnoise(x * 0.4, y * 0.4) * 0.4;
    c.copy(COLORS.ground).lerp(COLORS.groundDark, wood * 0.85).multiplyScalar(0.82 + n * 0.3);
    const out = Math.max(0, -x, x - FIELD.w, -y, y - FIELD.h);
    if (out > 0) c.lerp(COLORS.edge, Math.min(1, out / 40) * 0.5);
    col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b;
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  geo.computeVertexNormals();
  const ground = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.95 }));
  ground.receiveShadow = true;
  group.add(ground);

  const road = new THREE.Mesh(ribbon(ROAD, 4.6, ROAD_LIFT, COLORS.road, 0.35),
    new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 1, polygonOffset: true, polygonOffsetFactor: -2 }));
  road.receiveShadow = true;
  const water = new THREE.Mesh(ribbon(STREAM, 3.2, 0.06, COLORS.water, 0.5),
    new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.25, metalness: 0.1, polygonOffset: true, polygonOffsetFactor: -2 }));
  group.add(road, water);

  const tufts = new THREE.InstancedMesh(new THREE.ConeGeometry(0.18, 0.55, 4),
    new THREE.MeshStandardMaterial({ color: '#7d8a4a', roughness: 1 }), 2200);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), cc = new THREE.Color();
  for (let i = 0; i < 2200; i++) {
    const x = -20 + hash(i, 1) * 200, y = -15 + hash(i, 2) * 140;
    m.makeScale(1, 0.6 + hash(i, 3), 1).setPosition(x, heightAt(x, y) + 0.2, y);
    tufts.setMatrixAt(i, m);
    tufts.setColorAt(i, cc.setHSL(0.17 + hash(i, 4) * 0.05, 0.35, 0.3 + hash(i, 5) * 0.12));
  }
  group.add(tufts);

  const trees = [];
  for (const w of WOODS) {
    const n = Math.round(w.r * w.r * 0.3);
    for (let i = 0; i < n; i++) {
      const a = hash(w.x + i, w.y) * Math.PI * 2, d = Math.sqrt(hash(w.y + i, w.x)) * w.r * 0.92;
      trees.push({ x: w.x + Math.cos(a) * d, y: w.y + Math.sin(a) * d, s: 0.75 + hash(i, w.r) * 0.6 });
    }
  }
  const trunk = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.18, 0.28, 2.6, 6),
    new THREE.MeshStandardMaterial({ color: '#4a3826', roughness: 1 }), trees.length);
  const crownGeo = new THREE.IcosahedronGeometry(1.7, 1);
  crownGeo.scale(1, 0.62, 1);
  const crown = new THREE.InstancedMesh(crownGeo,
    new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.9, flatShading: true }), trees.length);
  trees.forEach((t, i) => {
    const h = heightAt(t.x, t.y);
    m.compose(new THREE.Vector3(t.x, h + 1.3 * t.s, t.y), q, new THREE.Vector3(t.s, t.s, t.s));
    trunk.setMatrixAt(i, m);
    q.setFromAxisAngle(new THREE.Vector3(0, 1, 0), hash(i, 7) * 6);
    m.compose(new THREE.Vector3(t.x, h + 3.1 * t.s, t.y), q, new THREE.Vector3(t.s, t.s, t.s));
    crown.setMatrixAt(i, m);
    crown.setColorAt(i, cc.setHSL(0.24 + hash(i, 8) * 0.06, 0.38, 0.2 + hash(i, 9) * 0.08));
    q.identity();
  });
  for (const o of [trunk, crown]) { o.castShadow = true; o.receiveShadow = true; group.add(o); }

  const rocks = [];
  for (const r of ROCKS) {
    for (let i = 0; i < 9; i++) {
      const a = hash(i, r.x) * 6.28, d = Math.sqrt(hash(r.y, i)) * r.r * 0.8;
      rocks.push({ x: r.x + Math.cos(a) * d, y: r.y + Math.sin(a) * d, s: 0.6 + hash(i, 3) * 1.1 });
    }
  }
  const rock = new THREE.InstancedMesh(new THREE.DodecahedronGeometry(1, 0),
    new THREE.MeshStandardMaterial({ color: '#8b857a', roughness: 0.9, flatShading: true }), rocks.length);
  rocks.forEach((r, i) => {
    q.setFromEuler(new THREE.Euler(hash(i, 1), hash(i, 2) * 3, 0));
    m.compose(new THREE.Vector3(r.x, heightAt(r.x, r.y) + r.s * 0.3, r.y), q, new THREE.Vector3(r.s * 1.2, r.s * 0.8, r.s));
    rock.setMatrixAt(i, m);
  });
  rock.castShadow = true;
  rock.receiveShadow = true;
  group.add(rock);
  return group;
}

/** The prototype's daylight: a soft sky and one warm sun with a shadow box that covers the field. */
function buildLight() {
  const group = new THREE.Group();
  group.name = 'ovau-light';
  group.add(new THREE.HemisphereLight('#e5ebef', '#5a4b32', 1.1));
  const sun = new THREE.DirectionalLight('#fff0d2', 2.4);
  sun.position.set(-60, 120, 140);
  sun.target.position.set(FIELD.w / 2, 0, FIELD.h / 2);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -120, right: 120, top: 120, bottom: -120, near: 10, far: 400 });
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.bias = -0.0005;
  sun.shadow.normalBias = 0.4;
  group.add(sun, sun.target);
  return group;
}

// Road arc-length table: the convoy follows the prototype's road axis instead of a straight line.
const SEGMENTS = ROAD.slice(1).map((b, i) => {
  const a = ROAD[i];
  return { a, b, len: Math.hypot(b.x - a.x, b.y - a.y) };
});
export const ROAD_LENGTH = SEGMENTS.reduce((s, g) => s + g.len, 0);

function roadAt(s) {
  let left = s;
  for (const seg of SEGMENTS) {
    if (left <= seg.len) {
      const t = left / seg.len;
      const x = seg.a.x + (seg.b.x - seg.a.x) * t, z = seg.a.y + (seg.b.y - seg.a.y) * t;
      return { x, z, yaw: Math.atan2(seg.b.x - seg.a.x, seg.b.y - seg.a.y) };
    }
    left -= seg.len;
  }
  const b = ROAD[ROAD.length - 1];
  return { x: b.x, z: b.y, yaw: 0 };
}

/**
 * Bounds of what is actually drawn: hidden LOD branches and detached teams do not stretch the box. Skinned meshes are
 * measured from their skinned vertices (the mesh node's own transform is not the one that positions them), so the two
 * oxen are included at their real size, not at the armature's neutral pose.
 */
function visibleBox(root) {
  const box = new THREE.Box3();
  root.updateWorldMatrix(true, true);
  root.traverseVisible((o) => { if (o.isSkinnedMesh && o.skeleton) o.skeleton.update(); });
  root.traverseVisible((o) => { if (o.isMesh) box.expandByObject(o, !!o.isSkinnedMesh); });
  return box;
}

function placeOnRoad(obj, s) {
  const p = roadAt(s);
  obj.position.set(p.x, heightAt(p.x, p.z) + ROAD_LIFT, p.z);
  obj.rotation.y = p.yaw;
  return p;
}

/**
 * Build the convoy. Returns an object with the scene group, the per-frame update, the load-state control and the
 * measured bounds. `start` is the arc position of the lead cart along the O Vau road.
 */
export async function buildConvoy({ manifest, loader, modelDir }) {
  const hitch = manifest.hitch;
  const group = new THREE.Group();
  group.name = 'convoy-scene';
  const light = buildLight();
  group.add(light, buildTerrain());

  const [cartG, yokeG, oxG] = await Promise.all(['cart', 'yoke', 'ox'].map((id) => loader.loadAsync(`${modelDir}${id}.glb`)));
  const walkClip = oxG.animations.find((c) => c.name === 'Walk');
  const idleClip = oxG.animations.find((c) => c.name === 'Idle');

  const units = [];
  const LOD_RE = /^log_.*_LOD[01]$/;
  for (let i = 0; i < 3; i++) {
    const holder = new THREE.Group();
    holder.name = `convoy_unit_${i}`;

    const cart = cartG.scene.clone(true);
    cart.name = 'cart';
    holder.add(cart);

    const yoke = yokeG.scene.clone(true);
    yoke.name = 'yoke';
    yoke.position.fromArray(hitch.yoke.position);
    yoke.rotation.fromArray(hitch.yoke.rotation || [0, 0, 0]);
    holder.add(yoke);

    const oxen = [];
    for (const [name, pos] of [['ox_left', hitch.ox.left], ['ox_right', hitch.ox.right]]) {
      const ox = cloneSkinned(oxG.scene);
      ox.name = name;
      ox.position.fromArray(pos);
      ox.rotation.fromArray(hitch.ox.rotation || [0, 0, 0]);
      holder.add(ox);
      const mixer = new THREE.AnimationMixer(ox);
      const walk = walkClip ? mixer.clipAction(walkClip) : null;
      const idle = idleClip ? mixer.clipAction(idleClip) : null;
      if (walk) walk.play();
      if (idle) idle.play();
      oxen.push({ ox, mixer, walk, idle, phase: i * 0.37 + (name === 'ox_right' ? 0.19 : 0) });
    }

    const wheels = [];
    cart.traverse((o) => { if (/^wheel_[LR]_L\d$/.test(o.name)) wheels.push(o); });
    const cargo = [];
    cart.traverse((o) => { if (/^cargo_/.test(o.name)) cargo.push(o); });

    group.add(holder);
    units.push({ holder, cart, yoke, oxen, wheels, cargo, state: 'loaded' });
  }

  // Sentinel legionaries: two files of four behind the rear cart, the scale reference for the whole convoy.
  const chars = await loadSentinelChars();
  const escort = new THREE.Group();
  escort.name = 'escort';
  const men = [];
  for (let r = 0; r < ESCORT_RANKS; r++) {
    for (let f = 0; f < ESCORT_FILES; f++) {
      const rig = makeLegionary(chars, { hairColor: [0x2a1d14, 0x3b2a1e, 0x1c1410, 0x4a3524][(r + f) % 4] });
      rig.root.position.set((f - 0.5) * 1.15, 0, -(1.2 + r * 1.15));
      rig.root.rotation.y = 0;
      escort.add(rig.root);
      men.push({ rig, local: rig.root.position.clone() });
      poseLegionary(rig, 0, 1);
    }
  }
  group.add(escort);

  const api = {
    group,
    unitBox: new THREE.Box3(),
    hitch,
    travelled: 0,
    leadS: 96,
    walking: true,
    speed: 0.9,
    units,
    men,

    /** Load state per cart: loaded | partial | empty | abandoned. */
    setStates(states) {
      states.forEach((name, i) => {
        const u = units[i];
        if (!u) return;
        u.state = name;
        const abandoned = name === 'abandoned';
        const rule = abandoned ? 'all' : CARGO[name];
        for (const o of u.cargo) o.visible = !(rule === 'all' || (Array.isArray(rule) && rule.some((p) => o.name.startsWith(p))));
        u.yoke.visible = !abandoned;
        for (const e of u.oxen) e.ox.visible = !abandoned;
        u.cart.rotation.x = abandoned ? 0.3 : 0;
        u.cart.position.y = abandoned ? 0.02 : 0;
        for (const e of u.oxen) {
          if (abandoned) { e.walk?.stop(); e.idle?.stop(); }
          else { e.walk?.reset().play(); e.idle?.reset().play(); }
        }
        u.locked = abandoned;
      });
    },

    lod: 'LOD0',

    setLod(lod) {
      this.lod = lod;
      group.traverse((o) => { if (LOD_RE.test(o.name)) o.visible = o.name.endsWith(`_${lod}`); });
    },

    setWalking(on) {
      this.walking = on;
      for (const u of units) {
        if (u.locked) continue;
        for (const e of u.oxen) {
          if (!e.walk || !e.idle) continue;
          e.walk.enabled = true;
          e.idle.enabled = true;
          e.walk.setEffectiveWeight(on ? 1 : 0);
          e.idle.setEffectiveWeight(on ? 0 : 1);
        }
      }
    },

    /** Index of the cart the tactical camera frames: the middle one, or the rear one with the escort at close range. */
    focusIndex: 1,

    /** Target for the tactical camera: a cart of the convoy, chest high. */
    focus(out = new THREE.Vector3()) {
      const g = (units[this.focusIndex] ?? units[1]).holder;
      return out.set(g.position.x, g.position.y + 0.9, g.position.z);
    },

    /** Put the whole convoy on the road: lead cart at `leadS`, each cart `spacing` behind, escort after the last. */
    layout() {
      const spacing = manifest.convoy?.spacing ?? CART_SPACING;
      units.forEach((u, i) => {
        const s = this.leadS - i * spacing;
        placeOnRoad(u.holder, s);
        u.s = s;
      });
      const rear = this.leadS - 2 * spacing;
      const p = placeOnRoad(escort, rear - ESCORT_GAP);
      escort.rotation.y = p.yaw;
      for (const m of men) {
        const wx = escort.position.x + Math.sin(p.yaw) * m.local.z + Math.cos(p.yaw) * m.local.x;
        const wz = escort.position.z + Math.cos(p.yaw) * m.local.z - Math.sin(p.yaw) * m.local.x;
        m.rig.root.position.y = heightAt(wx, wz) + 0.02 - escort.position.y;
      }
    },

    update(dt) {
      const moving = this.walking;
      if (moving) {
        this.travelled += this.speed * dt;
        this.leadS = Math.min(ROAD_LENGTH - 3, this.leadS + this.speed * dt);
      }
      this.layout();
      const spin = (moving ? this.speed * dt : 0) / (hitch.cart?.wheelRadius ?? 0.462);
      for (const u of units) {
        for (const w of u.wheels) w.rotation.x -= spin;
        for (const e of u.oxen) {
          e.mixer.update(dt * (moving ? 1 : 0.6));
        }
      }
      for (const m of men) poseLegionary(m.rig, moving ? this.speed : 0, dt);
      return moving;
    },

    /** World-space box of the three hitched teams (the escort is placed by its own documented offsets). */
    worldBox() {
      const box = new THREE.Box3();
      for (const u of units) {
        u.holder.updateWorldMatrix(true, true);
        box.union(this.unitBox.clone().applyMatrix4(u.holder.matrixWorld));
      }
      return box;
    },

    /** Nose of the lead team to the tail of the rear cart, along the road. */
    length() {
      const size = this.unitBox.getSize(new THREE.Vector3());
      return units[0].s - units[units.length - 1].s + size.z;
    },

    stats() {
      const tris = (id) => manifest.pieces[id].lods[this.lod ?? 'LOD0'].triangles;
      let escort = 0;
      for (const m of men) m.rig.root.traverse((o) => { if (o.isMesh) escort += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3; });
      return {
        carts: units.length,
        oxen: units.reduce((n, u) => n + u.oxen.length, 0),
        legionaries: men.length,
        teamTriangles: units.length * (tris('cart') + tris('yoke') + 2 * tris('ox')),
        escortTriangles: Math.round(escort),
      };
    },

    dispose() {
      group.traverse((o) => { if (o.isMesh || o.isSkinnedMesh) o.geometry?.dispose?.(); });
      group.removeFromParent();
    },
  };

  api.setStates(['loaded', 'loaded', 'loaded']);
  api.setLod('LOD0');
  // Measure the assembled unit from the loaded GLBs: the cart (drawbar included) and the yoke from the nodes that are
  // drawn, each animal from its own skinned vertices with a clone left at the origin (a skinned mesh moved under a
  // parent cannot be measured through its node transform), then placed with the published hitch transforms.
  const oxProbe = cloneSkinned(oxG.scene);
  oxProbe.updateWorldMatrix(true, true);
  oxProbe.traverseVisible((o) => { if (o.isSkinnedMesh && o.skeleton) o.skeleton.update(); });
  const oxBox = new THREE.Box3();
  oxProbe.traverseVisible((o) => { if (o.isMesh) oxBox.expandByObject(o, !!o.isSkinnedMesh); });
  api.unitBox = visibleBox(units[0].cart).union(visibleBox(units[0].yoke));
  for (const pos of [hitch.ox.left, hitch.ox.right]) {
    api.unitBox.union(oxBox.clone().translate(new THREE.Vector3(...pos)));
  }
  api.layout();
  return api;
}
