// Standalone bench for the Roman logistics assets. Loads the GLBs and the manifest written by
// tools/logistics-assets.mjs; no game modules are imported, so the pack stays independent until it is approved.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';

const MANIFEST_URL = './assets/roman-logistics/manifest.json';
const MODEL_DIR = './assets/roman-logistics/models/';
const LIFT = new Set(['wheel', 'rope_coil']); // pivots at the hub/centre: lift them to rest on the bench

const canvas = document.getElementById('view');
const listEl = document.getElementById('piece-list');
const nameEl = document.getElementById('piece-name');
const factsEl = document.getElementById('facts');
const statusEl = document.getElementById('status');
const lodSelect = document.getElementById('lod');
const wireInput = document.getElementById('wire');

const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.75));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.3;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x232220);
scene.fog = new THREE.Fog(0x232220, 14, 34);

const camera = new THREE.PerspectiveCamera(40, 1, 0.05, 120);

// bench lighting: warm key, cool sky, dim fill
scene.add(new THREE.HemisphereLight(0xb7c3cf, 0x453b31, 1.5));
const key = new THREE.DirectionalLight(0xfff1dc, 3.1);
key.position.set(-3.2, 6.4, 4.6);
key.castShadow = true;
key.shadow.mapSize.set(1024, 1024);
key.shadow.camera.left = -6;
key.shadow.camera.right = 6;
key.shadow.camera.top = 6;
key.shadow.camera.bottom = -6;
key.shadow.camera.near = 0.5;
key.shadow.camera.far = 24;
key.shadow.bias = -0.0004;
scene.add(key);
const fill = new THREE.DirectionalLight(0x93a9c4, 0.9);
fill.position.set(4.2, 2.4, -2.6);
scene.add(fill);

const floor = new THREE.Mesh(
  new THREE.CircleGeometry(40, 64),
  new THREE.MeshStandardMaterial({ color: 0x2b2823, roughness: 0.96, metalness: 0 }),
);
floor.rotation.x = -Math.PI / 2;
floor.receiveShadow = true;
scene.add(floor);

const grid = new THREE.GridHelper(20, 20, 0x474338, 0x322f29);
grid.position.y = 0.002;
grid.material.transparent = true;
grid.material.opacity = 0.55;
scene.add(grid);

// distances are multiples of the distance that fits the piece in the frame, so every piece gets the same three views
const view = { distant: { dist: 1.5, elev: 20 }, medium: { dist: 1.05, elev: 14 }, close: { dist: 0.62, elev: 9 } };
const state = {
  id: null, view: 'distant', lod: 'LOD0', az: -0.72, dist: 1.5, elev: 0.35,
  target: new THREE.Vector3(), size: new THREE.Vector3(1, 1, 1), radius: 1,
};
const cache = new Map();
const loader = new GLTFLoader();
let manifest = null;
let group = null;
let needsRender = true;
const requestRender = () => { needsRender = true; };

function frameCamera(animate = false) {
  const el = state.elev;
  // distance at which the piece just fits, in both axes: the views are multiples of it
  const vFov = THREE.MathUtils.degToRad(camera.fov);
  const hFov = 2 * Math.atan(Math.tan(vFov / 2) * Math.max(camera.aspect, 0.25));
  const span = Math.max(state.size.x, state.size.z);
  const fit = Math.max((state.size.y / 2) / Math.tan(vFov / 2), (span / 2) / Math.tan(hFov / 2));
  const r = fit * state.dist;
  const p = new THREE.Vector3(
    Math.sin(state.az) * Math.cos(el),
    Math.sin(el),
    Math.cos(state.az) * Math.cos(el),
  ).multiplyScalar(r).add(state.target);
  camera.position.copy(p);
  camera.lookAt(state.target);
  camera.near = Math.max(0.02, r * 0.005);
  camera.far = r * 40 + 60;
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

function showLod() {
  if (!group) return;
  group.traverse((o) => {
    if (o.name.startsWith('log_') && o.name.includes('_LOD')) {
      o.visible = o.name.endsWith(state.lod);
    }
  });
  requestRender();
}

function facts() {
  const piece = manifest?.pieces?.[state.id];
  if (!piece) return [];
  const lod = piece.lods[state.lod];
  const size = lod.size.map((v) => v.toFixed(2)).join(' × ');
  return [
    ['Triangles', `${lod.triangles.toLocaleString('en-GB')} (${state.lod})`],
    ['Size', `${size} m`],
    ['Materials', lod.materials.join(', ')],
    ['Texture', piece.textures.map((t) => `${t.size} ${t.mime?.replace('image/', '') ?? ''}`).join(', ') || '—'],
    ['Pivot', piece.pivot === 'hub' ? 'hub centre (shown resting)' : piece.pivot === 'centre' ? 'centre' : 'ground centre'],
    ['File', `${(piece.bytes / 1024).toFixed(0)} KB`],
  ];
}

function renderFacts() {
  const piece = manifest?.pieces?.[state.id];
  nameEl.textContent = piece?.label ?? state.id;
  factsEl.innerHTML = '';
  for (const [k, v] of facts()) {
    const dt = document.createElement('dt');
    dt.textContent = k;
    const dd = document.createElement('dd');
    dd.textContent = v;
    factsEl.append(dt, dd);
  }
}

async function load(id) {
  state.id = id;
  statusEl.classList.remove('error');
  statusEl.textContent = 'Loading…';
  for (const b of listEl.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.id === id));
  try {
    if (!cache.has(id)) {
      const gltf = await loader.loadAsync(`${MODEL_DIR}${id}.glb`);
      cache.set(id, gltf);
    }
    if (group) scene.remove(group);
    group = cache.get(id).scene;
    group.position.y = 0;
    group.traverse((o) => {
      if (o.isMesh) {
        o.castShadow = true;
        o.receiveShadow = true;
      }
    });
    scene.add(group);
    showLod();

    const lodNode = group.getObjectByName(`log_${id}_LOD0`) ?? group;
    const box = new THREE.Box3().setFromObject(lodNode);
    const size = box.getSize(new THREE.Vector3());
    const centre = box.getCenter(new THREE.Vector3());
    state.size.copy(size);
    state.radius = Math.max(size.x, size.y, size.z) * 0.5;
    // wheel and rope pivot at their centre, not on the ground: lift them to rest on the bench
    const lift = LIFT.has(id) ? size.y * 0.5 - centre.y : 0;
    group.position.y = lift;
    state.target.copy(centre);
    state.target.y += lift;
    applyView(state.view);
    renderFacts();
    statusEl.textContent = 'Approval pass 1 — cart and cargo. Animals and extra cart variants are not modelled.';
  } catch (err) {
    statusEl.classList.add('error');
    statusEl.textContent = `Could not load ${id}.glb: ${err.message}`;
    console.error(err);
  }
}

function buildList() {
  listEl.innerHTML = '';
  for (const [id, piece] of Object.entries(manifest.pieces)) {
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.id = id;
    b.innerHTML = `<span>${piece.label}</span><span>${piece.lods.LOD0.triangles.toLocaleString('en-GB')}</span>`;
    b.addEventListener('click', () => load(id));
    listEl.append(b);
  }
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
lodSelect.addEventListener('change', () => { state.lod = lodSelect.value; showLod(); renderFacts(); });
wireInput.addEventListener('change', () => {
  group?.traverse((o) => { if (o.isMesh) o.material.wireframe = wireInput.checked; });
  requestRender();
});

let lastW = 0;
let lastH = 0;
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

function tick() {
  if (needsRender) {
    needsRender = false;
    renderer.render(scene, camera);
  }
  requestAnimationFrame(tick);
}

(async function start() {
  resize();
  tick();
  try {
    manifest = await (await fetch(MANIFEST_URL)).json();
    buildList();
    await load('cart');
  } catch (err) {
    statusEl.classList.add('error');
    statusEl.textContent = `Could not load the manifest: ${err.message}`;
    console.error(err);
  }
})();
