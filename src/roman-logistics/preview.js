// Standalone bench for the Roman logistics assets. Loads the GLBs and the manifest written by
// tools/logistics-assets.mjs; no game modules are imported, so the pack stays independent until it is approved.
// The last entry, the presentation scene, additionally draws the O Vau field through the tactical prototype's own
// field data and height function (imported read-only by src/roman-logistics/convoy.js).
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import { buildConvoy, SKY as OVAU_SKY, FOG as OVAU_FOG } from './convoy.js';

const MANIFEST_URL = './assets/roman-logistics/manifest.json';
const MODEL_DIR = './assets/roman-logistics/models/';
const LIFT = new Set(['wheel', 'rope_coil']); // pivots at the hub/centre: lift them to rest on the bench
const CARGO_STATES = {
  loaded: null,
  partial: ['cargo_sack_2', 'cargo_amphora_2', 'cargo_rope'],
  empty: 'all',
  abandoned: 'all',
};
// The load control applied to the whole convoy: three carts, four documented states.
const CONVOY_STATES = {
  loaded: ['loaded', 'loaded', 'loaded'],
  partial: ['loaded', 'partial', 'empty'],
  empty: ['empty', 'empty', 'empty'],
  abandoned: ['loaded', 'partial', 'abandoned'],
};
// Tactical views: the O Vau camera (38° fov, pitch 0.95 rad, 110 m) and two closer framings of the same convoy.
const CONVOY_VIEWS = {
  distant: { dist: 110, elev: 0.95 },
  medium: { dist: 45, elev: 0.62 },
  close: { dist: 15, elev: 0.30 },
};
const BENCH_SKY = new THREE.Color(0x232220);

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
scene.background = BENCH_SKY;
scene.fog = new THREE.Fog(BENCH_SKY, 30, 90);

const camera = new THREE.PerspectiveCamera(40, 1, 0.05, 400);

const benchLights = new THREE.Group();
benchLights.add(new THREE.HemisphereLight(0xc3cdd8, 0x5a4c3d, 2.1));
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
benchLights.add(key);
const fill = new THREE.DirectionalLight(0x93a9c4, 0.9);
fill.position.set(5.2, 3.0, -3.2);
benchLights.add(fill);
scene.add(benchLights);

const benchFloor = new THREE.Group();
const floor = new THREE.Mesh(
  new THREE.CircleGeometry(60, 64),
  new THREE.MeshStandardMaterial({ color: 0x413c33, roughness: 0.96, metalness: 0 }),
);
floor.rotation.x = -Math.PI / 2;
floor.receiveShadow = true;
benchFloor.add(floor);
const grid = new THREE.GridHelper(40, 40, 0x474338, 0x322f29);
grid.position.y = 0.002;
grid.material.transparent = true;
grid.material.opacity = 0.5;
benchFloor.add(grid);
scene.add(benchFloor);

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
let convoy = null;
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

/** Bench (studio) or O Vau (field) lighting, fog and field of view. */
function setEnvironment(field) {
  scene.background = field ? OVAU_SKY : BENCH_SKY;
  scene.fog = new THREE.Fog(field ? OVAU_SKY : BENCH_SKY, field ? OVAU_FOG.near : 30, field ? OVAU_FOG.far : 90);
  benchLights.visible = !field;
  benchFloor.visible = !field;
  camera.fov = field ? 38 : 40;
  camera.updateProjectionMatrix();
  requestRender();
}

function frameCamera() {
  if (state.scene === 'convoy') {
    // absolute distance and pitch, as the tactical camera works: the convoy is framed, not fitted
    camera.position.set(
      Math.sin(state.az) * Math.cos(state.elev),
      Math.sin(state.elev),
      Math.cos(state.az) * Math.cos(state.elev),
    ).multiplyScalar(state.dist).add(state.target);
    camera.lookAt(state.target);
    camera.near = 0.5;
    camera.far = 900;
    camera.fov = 38;
    camera.updateProjectionMatrix();
    requestRender();
    return;
  }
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
  state.view = name;
  if (state.scene === 'convoy') {
    const preset = CONVOY_VIEWS[name];
    state.dist = preset.dist;
    state.elev = preset.elev;
    // close range frames the rear cart, where the legionary escort stands beside the teams
    if (convoy) {
      convoy.focusIndex = name === 'close' ? 2 : 1;
      state.target.copy(convoy.focus());
      renderFacts();
    }
  } else {
    const preset = view[name];
    state.dist = preset.dist;
    state.elev = THREE.MathUtils.degToRad(preset.elev);
  }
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
  if (state.scene === 'convoy') {
    convoy?.setLod(state.lod);
    requestRender();
    return;
  }
  group.traverse((o) => {
    if (/^log_.*_LOD[01]$/.test(o.name)) o.visible = o.name.endsWith(`_${state.lod}`);
  });
  applyCargo();
  requestRender();
}

function applyCargo() {
  if (!group) return;
  if (state.scene === 'convoy') {
    convoy.setStates(CONVOY_STATES[state.cargo]);
    if (state.cargo === 'abandoned') {
      // an abandoned cart has lost its team: the convoy is halted
      state.walking = false;
      walkButton.setAttribute('aria-pressed', 'false');
    }
    convoy.setWalking(state.walking);
    requestRender();
    return;
  }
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

/** Measured assembled dimensions of one hitched unit vs the numbers published in the manifest. */
function verifyConvoy() {
  if (!convoy) return null;
  const measured = convoy.unitBox.getSize(new THREE.Vector3());
  const dims = [measured.x, measured.y, measured.z];
  const expected = manifest.convoy?.unit?.[state.lod]?.size ?? null;
  const delta = expected ? Math.max(...dims.map((v, i) => Math.abs(v - expected[i]))) : null;
  return { dims, expected, delta };
}

function facts() {
  const piece = manifest?.pieces?.[state.id];
  const rows = [];
  if (state.scene === 'convoy' && convoy) {
    const s = convoy.stats();
    const v = verifyConvoy();
    rows.push(
      ['Carts / oxen', `${s.carts} / ${s.oxen}`],
      ['Escort', `${s.legionaries} legionaries`],
      ['Triangles', `${s.teamTriangles.toLocaleString('en-GB')} teams + ${s.escortTriangles.toLocaleString('en-GB')} escort (${state.lod})`],
      ['Unit cart+team', `${v.dims.map((d) => d.toFixed(2)).join(' × ')} m`],
      ['Manifest', v.delta === null ? 'not published' : v.delta <= 0.02 ? `matches, Δ ${(v.delta * 1000).toFixed(0)} mm` : `MISMATCH Δ ${v.delta.toFixed(3)} m`],
      ['Convoy line', `${convoy.length().toFixed(2)} m + ${manifest.convoy?.escort?.gapBehindCart ?? 3.2} m escort gap`],
      ['Load', `${state.cargo} · ${CONVOY_STATES[state.cargo].join(' / ')}`],
      ['Ground', 'O Vau field (tactical prototype data)'],
      ['Camera', `${state.dist.toFixed(0)} m, ${(state.elev * 180 / Math.PI).toFixed(0)}° down, fov 38°`],
    );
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
  nameEl.textContent = state.scene === 'convoy' ? 'Presentation scene — three-cart convoy with escort'
    : state.scene === 'team' ? 'Draft team — cart, yoke and two oxen' : (piece?.label ?? state.id);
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
  if (convoy) {
    convoy.dispose();
    convoy = null;
    setEnvironment(false);
  }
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

async function loadConvoy() {
  state.scene = 'convoy';
  state.id = 'convoy';
  statusEl.classList.remove('error');
  statusEl.textContent = 'Building the convoy…';
  for (const b of listEl.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.id === 'convoy'));
  try {
    disposeCurrent();
    setEnvironment(true);
    convoy = await buildConvoy({ manifest, loader, modelDir: MODEL_DIR });
    group = convoy.group;
    scene.add(group);
    convoy.setLod(state.lod);
    convoy.speed = state.speed;
    // the presentation scene is a working convoy: the teams walk and the wheels turn as soon as it opens
    state.walking = true;
    walkButton.setAttribute('aria-pressed', 'true');
    convoy.setWalking(true);
    convoy.setStates(CONVOY_STATES[state.cargo]);
    state.target.copy(convoy.focus());
    applyView(state.view);
    const v = verifyConvoy();
    renderFacts();
    const drift = v.delta !== null && v.delta > 0.02;
    statusEl.classList.toggle('error', drift);
    statusEl.textContent = drift
      ? `Measured unit differs from the manifest by ${v.delta.toFixed(3)} m.`
      : 'Presentation scene — three carts, six oxen, eight legionaries on the O Vau field.';
  } catch (err) {
    fail('the convoy', err);
  }
}

function fail(what, err) {
  statusEl.classList.add('error');
  const frame = (err.stack || '').split('\n').find((l) => l.includes('/src/') || l.includes('/assets/'))?.trim();
  statusEl.textContent = `Could not load ${what}: ${err.message}${frame ? ` — ${frame}` : ''}`;
  console.error(err.stack || err);
}

function buildList() {
  listEl.innerHTML = '';
  const convoyTris = 3 * (manifest.pieces.cart.lods.LOD0.triangles + manifest.pieces.yoke.lods.LOD0.triangles
    + 2 * manifest.pieces.ox.lods.LOD0.triangles);
  const entries = [
    { id: 'convoy', label: 'Presentation scene', tris: convoyTris },
    ...[...Object.entries(manifest.pieces).map(([id, p]) => ({ id, label: p.label, tris: p.lods.LOD0.triangles }))],
    { id: 'team', label: 'Draft team (cart + 2 oxen)', tris: manifest.pieces.cart.lods.LOD0.triangles + manifest.pieces.ox.lods.LOD0.triangles * 2 + manifest.pieces.yoke.lods.LOD0.triangles },
  ];
  for (const e of entries) {
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.id = e.id;
    b.innerHTML = `<span>${e.label}</span><span>${e.tris.toLocaleString('en-GB')}</span>`;
    b.addEventListener('click', () => (e.id === 'convoy' ? loadConvoy() : e.id === 'team' ? loadTeam() : load(e.id)));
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
  state.dist = state.scene === 'convoy'
    ? THREE.MathUtils.clamp(state.dist * Math.exp(e.deltaY * 0.0012), 6, 220)
    : THREE.MathUtils.clamp(state.dist * Math.exp(e.deltaY * 0.0012), 0.3, 3);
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
  if (state.scene === 'convoy') {
    state.walking = !state.walking;
    convoy?.setWalking(state.walking);
    walkButton.setAttribute('aria-pressed', String(state.walking));
    renderFacts();
    return;
  }
  if (state.scene !== 'team') return;
  setPlayback(state.walking ? 'Idle' : 'Walk');
});
speedInput.addEventListener('input', () => {
  state.speed = Number(speedInput.value);
  if (convoy) convoy.speed = state.speed;
  renderFacts();
});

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
  if (state.scene === 'convoy' && convoy) {
    convoy.update(dt);
    state.target.copy(convoy.focus());
    frameCamera();
    if (distEl) distEl.textContent = `${convoy.travelled.toFixed(1)} m travelled`;
    renderer.render(scene, camera);
    needsRender = false;
    requestAnimationFrame(tick);
    return;
  }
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
    // small, read-only hook so QA can measure the scene from the console without editing the page
    window.__logistics = { scene, state, camera, renderer, get convoy() { return convoy; }, manifest };
    buildList();
    await load('cart');
  } catch (err) {
    fail('the manifest', err);
  }
})();
