// Standalone bench for the Roman logistics assets. Loads the GLBs and the manifest written by
// tools/logistics-assets.mjs; no game modules are imported, so the pack stays independent until it is approved.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';

const MANIFEST_URL = './assets/roman-logistics/manifest.json';
const MODEL_DIR = './assets/roman-logistics/models/';
const LIFT = new Set(['wheel', 'rope_coil']); // pivots at the hub/centre: lift them to rest on the bench
const CARGO_STATES = {
  loaded: null,
  partial: ['cargo_sack_2', 'cargo_amphora_2', 'cargo_rope'],
  empty: 'all',
  abandoned: 'all',
};

const canvas = document.getElementById('view');
const listEl = document.getElementById('piece-list');
const nameEl = document.getElementById('piece-name');
const factsEl = document.getElementById('facts');
const statusEl = document.getElementById('status');
const lodSelect = document.getElementById('lod');
const wireInput = document.getElementById('wire');
const cargoSelect = document.getElementById('cargo');
const walkButton = document.getElementById('walk');
const speedInput = document.getElementById('speed');
const distEl = document.getElementById('distance');

const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.75));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.3;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x232220);
scene.fog = new THREE.Fog(0x232220, 30, 90);

const camera = new THREE.PerspectiveCamera(40, 1, 0.05, 400);

scene.add(new THREE.HemisphereLight(0xc3cdd8, 0x5a4c3d, 2.1));
const key = new THREE.DirectionalLight(0xfff1dc, 4.2);
key.position.set(-4.2, 7.4, 5.6);
key.castShadow = true;
key.shadow.mapSize.set(1024, 1024);
key.shadow.camera.left = -9;
key.shadow.camera.right = 9;
key.shadow.camera.top = 9;
key.shadow.camera.bottom = -9;
key.shadow.camera.near = 0.5;
key.shadow.camera.far = 40;
key.shadow.bias = -0.0004;
scene.add(key);
const fill = new THREE.DirectionalLight(0x93a9c4, 0.9);
fill.position.set(5.2, 3.0, -3.2);
scene.add(fill);

const floor = new THREE.Mesh(
  new THREE.CircleGeometry(60, 64),
  new THREE.MeshStandardMaterial({ color: 0x413c33, roughness: 0.96, metalness: 0 }),
);
floor.rotation.x = -Math.PI / 2;
floor.receiveShadow = true;
scene.add(floor);

const grid = new THREE.GridHelper(40, 40, 0x474338, 0x322f29);
grid.position.y = 0.002;
grid.material.transparent = true;
grid.material.opacity = 0.5;
scene.add(grid);

const view = { distant: { dist: 1.5, elev: 18 }, medium: { dist: 1.0, elev: 13 }, close: { dist: 0.6, elev: 8 } };
const state = {
  id: 'cart', scene: 'cart', view: 'distant', lod: 'LOD0', cargo: 'loaded',
  az: -0.72, dist: 1.5, elev: 0.32, target: new THREE.Vector3(), size: new THREE.Vector3(1, 1, 1),
  walking: false, speed: 0.9, distance: 0,
};
const cache = new Map();
const loader = new GLTFLoader();
let manifest = null;
let group = null;
let mixers = [];
let clips = [];
let wheels = [];
let needsRender = true;
let lastW = 0;
let lastH = 0;
const requestRender = () => { needsRender = true; };

const hitch = () => manifest?.hitch ?? {
  yoke: { position: [0, 0.897, 2.975] },
  ox: { left: [-0.52, 0, 2.325], right: [0.52, 0, 2.325] },
  cart: { wheelRadius: 0.462 },
};

function frameCamera() {
  const vFov = THREE.MathUtils.degToRad(camera.fov);
  const hFov = 2 * Math.atan(Math.tan(vFov / 2) * Math.max(camera.aspect, 0.25));
  const span = Math.max(state.size.x, state.size.z);
  const fit = Math.max((state.size.y / 2) / Math.tan(vFov / 2), (span / 2) / Math.tan(hFov / 2));
  const r = fit * state.dist;
  const el = state.elev;
  camera.position.set(
    Math.sin(state.az) * Math.cos(el),
    Math.sin(el),
    Math.cos(state.az) * Math.cos(el),
  ).multiplyScalar(r).add(state.target);
  camera.lookAt(state.target);
  camera.near = Math.max(0.02, r * 0.005);
  camera.far = r * 40 + 80;
  camera.updateProjectionMatrix();
  requestRender();
}

function applyView(name) {
  const preset = view[name];
  state.view = name;
  state.dist = preset.dist;
  state.elev = THREE.MathUtils.degToRad(preset.elev);
  frameCamera();
  for (const b of document.querySelectorAll('[data-view]')) {
    b.setAttribute('aria-pressed', String(b.dataset.view === name));
  }
}

function lodRoot() {
  if (!group) return null;
  let found = null;
  group.traverse((o) => { if (!found && o.name === `log_${state.id}_${state.lod}`) found = o; });
  return found ?? group;
}

function showLod() {
  if (!group) return;
  group.traverse((o) => {
    if (/^log_.*_LOD[01]$/.test(o.name)) o.visible = o.name.endsWith(`_${state.lod}`);
  });
  applyCargo();
  requestRender();
}

function applyCargo() {
  const root = lodRoot();
  if (!root) return;
  const rule = CARGO_STATES[state.cargo];
  const abandoned = state.cargo === 'abandoned';
  root.traverse((o) => {
    if (!/^cargo_/.test(o.name)) return;
    const hide = rule === 'all' || (Array.isArray(rule) && rule.some((p) => o.name.startsWith(p)));
    o.visible = !hide;
  });
  // abandoned: the team is gone and the cart rests nose-down on its pole
  if (group) {
    const cart = group.getObjectByName('team_cart');
    if (cart) {
      // nose-down until the drawbar rests on the ground: sin(0.30) * 2.975 m ≈ 0.88 m of drop
      cart.rotation.x = abandoned ? 0.30 : 0;
      cart.position.y = abandoned ? 0.02 : 0;
    }
    for (const name of ['team_yoke', 'team_ox_left', 'team_ox_right']) {
      const ob = group.getObjectByName(name);
      if (ob) ob.visible = !abandoned;
    }
    if (abandoned) {
      for (const m of mixers) m.stopAllAction();
      state.walking = false;
      walkButton.setAttribute('aria-pressed', 'false');
    }
  }
  requestRender();
}

function facts() {
  const piece = manifest?.pieces?.[state.id];
  const rows = [];
  if (state.scene === 'team') {
    const cart = manifest.pieces.cart.lods[state.lod].triangles;
    const ox = manifest.pieces.ox.lods[state.lod].triangles;
    const yoke = manifest.pieces.yoke.lods[state.lod].triangles;
    const size = [state.size.x, state.size.y, state.size.z].map((v) => v.toFixed(1)).join(' × ');
    rows.push(['Triangles', `${(cart + ox * 2 + yoke).toLocaleString('en-GB')} (${state.lod})`],
      ['Cart / ox / yoke', `${cart} / ${ox} / ${yoke}`],
      ['Team length', `${size} m`],
      ['Hitch', 'pole tip → yoke ring → two oxen'],
      ['Load', state.cargo],
      ['Clips', `${clips.length}: ${clips.map((c) => c.name).join(', ')}`]);
    return rows;
  }
  if (!piece) return rows;
  const lod = piece.lods[state.lod];
  rows.push(['Triangles', `${lod.triangles.toLocaleString('en-GB')} (${state.lod})`],
    ['Size', `${lod.size.map((v) => v.toFixed(2)).join(' × ')} m`],
    ['Materials', lod.materials.join(', ')],
    ['Texture', piece.textures.map((t) => `${t.size} ${t.mime?.replace('image/', '') ?? ''}`).join(', ') || '—'],
    ['Pivot', piece.pivot === 'hub' ? 'hub centre (shown resting)' : piece.pivot === 'centre' ? 'centre'
      : piece.pivot === 'ring' ? 'coupling ring' : 'ground centre']);
  if (piece.rig?.skins) rows.push(['Rig', `${piece.rig.joints} joints · ${piece.rig.animations.join(', ')}`]);
  rows.push(['File', `${(piece.bytes / 1024).toFixed(0)} KB`]);
  return rows;
}

function renderFacts() {
  const piece = manifest?.pieces?.[state.id];
  nameEl.textContent = state.scene === 'team' ? 'Draft team — cart, yoke and two oxen' : (piece?.label ?? state.id);
  factsEl.innerHTML = '';
  for (const [k, v] of facts()) {
    const dt = document.createElement('dt');
    dt.textContent = k;
    const dd = document.createElement('dd');
    dd.textContent = v;
    factsEl.append(dt, dd);
  }
}

function pieceBox(id, lod) {
  const b = manifest.pieces[id].lods[lod].bounds;
  return new THREE.Box3(new THREE.Vector3(...b.min), new THREE.Vector3(...b.max));
}

// The team's extent from the measured pieces and the hitch transforms: skinned meshes report unreliable boxes.
function teamBox() {
  const box = pieceBox('cart', state.lod).clone();
  box.union(pieceBox('yoke', state.lod).translate(new THREE.Vector3(...hitch().yoke.position)));
  for (const pos of [hitch().ox.left, hitch().ox.right]) {
    box.union(pieceBox('ox', state.lod).translate(new THREE.Vector3(...pos)));
  }
  return box;
}

function setBounds(object) {
  // measure only what is drawn: the hidden LOD must not stretch the framing
  const box = new THREE.Box3();
  object.updateWorldMatrix(true, true);
  object.traverseVisible((o) => { if (o.isMesh) box.expandByObject(o); });
  if (box.isEmpty()) box.setFromObject(object);
  const size = box.getSize(new THREE.Vector3());
  const centre = box.getCenter(new THREE.Vector3());
  state.size.copy(size);
  state.target.copy(centre);
  return { size, centre };
}

function disposeCurrent() {
  if (!group) return;
  scene.remove(group);
  group = null;
  mixers = [];
  wheels = [];
}

async function load(id) {
  state.scene = 'cart';
  state.id = id;
  statusEl.classList.remove('error');
  statusEl.textContent = 'Loading…';
  for (const b of listEl.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.id === id));
  try {
    const gltf = cache.has(id) ? cache.get(id) : await loader.loadAsync(`${MODEL_DIR}${id}.glb`);
    cache.set(id, gltf);
    disposeCurrent();
    group = gltf.scene;
    group.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
    scene.add(group);
    showLod();
    const { size, centre } = setBounds(group.getObjectByName(`log_${id}_LOD0`) ?? group);
    // wheel and rope pivot at their centre, not on the ground: lift them to rest on the bench
    const lift = LIFT.has(id) ? size.y * 0.5 - centre.y : 0;
    group.position.y = lift;
    state.target.copy(centre);
    state.target.y += lift;
    clips = [];
    applyView(state.view);
    renderFacts();
    statusEl.textContent = `Approval pass 2 — ${id}. Modular parts stay separate nodes.`;
  } catch (err) {
    fail(id, err);
  }
}

async function loadTeam() {
  state.scene = 'team';
  state.id = 'cart';
  statusEl.classList.remove('error');
  statusEl.textContent = 'Hitching the team…';
  for (const b of listEl.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.id === 'team'));
  try {
    const [cartG, yokeG, oxG] = await Promise.all(['cart', 'yoke', 'ox'].map(async (id) => {
      if (!cache.has(id)) cache.set(id, await loader.loadAsync(`${MODEL_DIR}${id}.glb`));
      return cache.get(id);
    }));
    disposeCurrent();
    group = new THREE.Group();
    const cart = cartG.scene;
    cart.name = 'team_cart';
    group.add(cart);
    const yoke = yokeG.scene.clone(true);
    yoke.name = 'team_yoke';
    yoke.position.fromArray(hitch().yoke.position);
    group.add(yoke);
    clips = oxG.animations;
    const sides = [['team_ox_left', hitch().ox.left], ['team_ox_right', hitch().ox.right]];
    for (const [name, pos] of sides) {
      const ox = cloneSkinned(oxG.scene);
      ox.name = name;
      ox.position.fromArray(pos);
      group.add(ox);
      const mixer = new THREE.AnimationMixer(ox);
      mixers.push(mixer);
    }
    group.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
    scene.add(group);
    state.id = 'cart';
    showLod();
    wheels = [];
    const cartRoot = cart.getObjectByName(`log_cart_${state.lod}`) ?? cart;
    cartRoot.traverse((o) => { if (/^wheel_[LR]_L\d$/.test(o.name)) wheels.push(o); });
    const team = teamBox();
    state.size.copy(team.getSize(new THREE.Vector3()));
    state.target.copy(team.getCenter(new THREE.Vector3()));
    state.target.y = Math.max(0.75, state.target.y * 0.9);
    applyView(state.view);
    renderFacts();
    statusEl.textContent = 'Approval pass 2 — cart, yoke and two oxen. Idle and Walk clips are in ox.glb.';
  } catch (err) {
    fail('team', err);
  }
}

function fail(what, err) {
  statusEl.classList.add('error');
  statusEl.textContent = `Could not load ${what}: ${err.message}`;
  console.error(err);
}

function buildList() {
  listEl.innerHTML = '';
  const entries = [...Object.entries(manifest.pieces).map(([id, p]) => ({ id, label: p.label, tris: p.lods.LOD0.triangles })),
    { id: 'team', label: 'Draft team (cart + 2 oxen)', tris: manifest.pieces.cart.lods.LOD0.triangles + manifest.pieces.ox.lods.LOD0.triangles * 2 + manifest.pieces.yoke.lods.LOD0.triangles }];
  for (const e of entries) {
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.id = e.id;
    b.innerHTML = `<span>${e.label}</span><span>${e.tris.toLocaleString('en-GB')}</span>`;
    b.addEventListener('click', () => (e.id === 'team' ? loadTeam() : load(e.id)));
    listEl.append(b);
  }
}

function setPlayback(name) {
  for (const m of mixers) {
    m.stopAllAction();
    const clip = clips.find((c) => c.name === name);
    if (clip) m.clipAction(clip).reset().play();
  }
  state.walking = name === 'Walk';
  walkButton.setAttribute('aria-pressed', String(state.walking));
  requestRender();
}

// orbit + zoom
let dragging = false;
let last = { x: 0, y: 0 };
canvas.addEventListener('pointerdown', (e) => {
  dragging = true;
  last = { x: e.clientX, y: e.clientY };
  canvas.setPointerCapture(e.pointerId);
});
canvas.addEventListener('pointermove', (e) => {
  if (!dragging) return;
  state.az -= (e.clientX - last.x) * 0.006;
  state.elev = THREE.MathUtils.clamp(state.elev + (e.clientY - last.y) * 0.005, -0.05, 1.35);
  last = { x: e.clientX, y: e.clientY };
  frameCamera();
});
canvas.addEventListener('pointerup', () => { dragging = false; });
canvas.addEventListener('pointercancel', () => { dragging = false; });
canvas.addEventListener('wheel', (e) => {
  e.preventDefault();
  state.dist = THREE.MathUtils.clamp(state.dist * Math.exp(e.deltaY * 0.0012), 0.3, 3);
  frameCamera();
}, { passive: false });

for (const b of document.querySelectorAll('[data-view]')) b.addEventListener('click', () => applyView(b.dataset.view));
lodSelect.addEventListener('change', () => {
  state.lod = lodSelect.value;
  showLod();
  if (state.scene === 'team') {
    wheels = [];
    const cartRoot = group?.getObjectByName('team_cart')?.getObjectByName(`log_cart_${state.lod}`);
    cartRoot?.traverse((o) => { if (/^wheel_[LR]_L\d$/.test(o.name)) wheels.push(o); });
  }
  renderFacts();
});
wireInput.addEventListener('change', () => {
  group?.traverse((o) => { if (o.isMesh) o.material.wireframe = wireInput.checked; });
  requestRender();
});
cargoSelect.addEventListener('change', () => {
  state.cargo = cargoSelect.value;
  applyCargo();
  renderFacts();
});
walkButton.addEventListener('click', () => {
  if (state.scene !== 'team') return;
  setPlayback(state.walking ? 'Idle' : 'Walk');
});
speedInput.addEventListener('input', () => { state.speed = Number(speedInput.value); });

function resize() {
  const w = canvas.clientWidth;
  const h = canvas.clientHeight;
  if (!w || !h || (w === lastW && h === lastH)) return;
  lastW = w;
  lastH = h;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
  requestRender();
}
new ResizeObserver(resize).observe(canvas);

let previous = performance.now();
function tick(now) {
  const dt = Math.min(0.05, (now - previous) / 1000);
  previous = now;
  if (state.walking && mixers.length) {
    for (const m of mixers) m.update(dt);
    const travel = state.speed * dt;
    state.distance += travel;
    const radius = hitch().cart.wheelRadius;
    for (const w of wheels) w.rotation.x -= travel / radius;
    if (distEl) distEl.textContent = `${state.distance.toFixed(1)} m travelled`;
    needsRender = true;
  }
  if (needsRender) {
    needsRender = false;
    renderer.render(scene, camera);
  }
  requestAnimationFrame(tick);
}

(async function start() {
  resize();
  requestAnimationFrame(tick);
  try {
    manifest = await (await fetch(MANIFEST_URL)).json();
    buildList();
    await load('cart');
  } catch (err) {
    fail('the manifest', err);
  }
})();
