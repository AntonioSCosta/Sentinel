// Isolated presentation page for the Lusitanian environment prototype. Loads only vendored Three.js, the six generated
// GLBs and the existing game character art / Roman draft team, all read-only. No game module imports this page.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { buildEnvironment, SKY, FOG } from './scene.js';
import { SCENE } from './layout.js';

const MODEL_DIR = './assets/lusitanian-environment/models/';
const MANIFEST_URL = './assets/lusitanian-environment/manifest.json';
const ROMAN_MANIFEST_URL = './assets/roman-logistics/manifest.json';
const ROMAN_MODEL_DIR = './assets/roman-logistics/models/';

const canvas = document.getElementById('view');
const factsEl = document.getElementById('facts');
const statusEl = document.getElementById('status');
const countsEl = document.getElementById('counts');
const lodSelect = document.getElementById('lod');
const compareInput = document.getElementById('compare');
const wireInput = document.getElementById('wire');

const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.75));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.26;

const scene = new THREE.Scene();
scene.background = SKY.clone();
scene.fog = new THREE.Fog(SKY.clone(), FOG.near, FOG.far);

const camera = new THREE.PerspectiveCamera(38, 1, 0.25, 500);

const hemi = new THREE.HemisphereLight('#c9d6d8', '#5a4a2e', 1.7);
scene.add(hemi);
const sun = new THREE.DirectionalLight('#ffdca8', 2.7);
sun.position.set(-62, 40, 38);
sun.target.position.set(0, 0, 2);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -86, right: 86, top: 86, bottom: -86, near: 1, far: 200 });
sun.shadow.bias = -0.0004;
sun.shadow.normalBias = 0.6;
scene.add(sun, sun.target);
scene.add(new THREE.AmbientLight('#8a8f7e', 0.26));
// a weak warm bounce from the camera side keeps the shaded cork canopies from going black
const bounce = new THREE.DirectionalLight('#ffe9c8', 0.45);
bounce.position.set(22, 12, 40);
scene.add(bounce);

const state = {
  view: 'distant', az: SCENE.cameras.distant.az, elev: SCENE.cameras.distant.elev,
  dist: SCENE.cameras.distant.dist, target: new THREE.Vector3(...SCENE.cameras.distant.target),
  lod: 'LOD0', comparing: false, wireframe: false,
};
let manifest = null;
let environment = null;
let needsRender = true;
let lastW = 0;
let lastH = 0;
let last = performance.now();
let frameStats = { calls: 0, triangles: 0 };
let factTimer = 0;
let firstFrame = true;
const requestRender = () => { needsRender = true; };

function frameCamera() {
  camera.position.set(
    Math.sin(state.az) * Math.cos(state.elev),
    Math.sin(state.elev),
    Math.cos(state.az) * Math.cos(state.elev),
  ).multiplyScalar(state.dist).add(state.target);
  camera.lookAt(state.target);
  camera.fov = 38;
  camera.updateProjectionMatrix();
  requestRender();
}

function applyView(name) {
  const preset = SCENE.cameras[name];
  state.view = name;
  state.az = preset.az;
  state.elev = preset.elev;
  state.dist = preset.dist;
  state.target.set(...preset.target);
  frameCamera();
  for (const b of document.querySelectorAll('[data-view]')) b.setAttribute('aria-pressed', String(b.dataset.view === name));
  renderFacts();
}

function rows() {
  if (!environment || !manifest) return [];
  const c = environment.counts();
  const comparison = environment.comparing;
  return [
    ['Scene', `${SCENE.size} × ${SCENE.size} m tactical diorama`],
    ['Woodland', `${c.cork} cork oaks, ${c.iberian} Iberian oaks (${c.trees} trees)`],
    ['Understory', `${c.heather} heather, ${c.fern} bracken, ${c.grass} grass tufts`],
    ['Granite', `${c.outcrops} outcrops, ${c.boulders} boulders`],
    ['For scale', `${c.romans} legionaries, ${c.lusitanians} Lusitanian warriors, ${c.carts} cart + ${c.oxen} oxen`],
    ['Triangles', `${frameStats.triangles.toLocaleString('en-GB')} drawn · ${environment.vegetationTriangles.toLocaleString('en-GB')} vegetation (${state.lod})`],
    ['Draw calls', `${frameStats.calls} this frame`],
    ['Style', comparison ? `O Vau recipe (${environment.vegetationTriangles.toLocaleString('en-GB')} tri)` : `Lusitanian pack (${environment.vegetationTriangles.toLocaleString('en-GB')} tri)`],
    ['Assets', `${manifest.totals.assets} GLBs · ${manifest.totals.trianglesLOD0.toLocaleString('en-GB')}/${manifest.totals.trianglesLOD1.toLocaleString('en-GB')} tri LOD0/LOD1`],
    ['Materials', `${manifest.totals.materials} shared materials · ${Object.keys(manifest.textures).length} textures`],
    ['Shadows', '2048² sun · alpha-clipped foliage casters'],
    ['Camera', `${state.dist.toFixed(0)} m, ${(state.elev * 180 / Math.PI).toFixed(0)}° down, fov 38°`],
  ];
}

function renderFacts() {
  factsEl.innerHTML = '';
  for (const [k, v] of rows()) {
    const dt = document.createElement('dt');
    dt.textContent = k;
    const dd = document.createElement('dd');
    dd.textContent = v;
    factsEl.append(dt, dd);
  }
}

function renderCounts() {
  if (!environment) return;
  const c = environment.counts();
  countsEl.innerHTML = '';
  for (const [k, v] of [['Cork oaks', c.cork], ['Iberian oaks', c.iberian], ['Heather', c.heather],
    ['Bracken', c.fern], ['Boulders', c.boulders], ['Outcrops', c.outcrops], ['Grass', c.grass]]) {
    const row = document.createElement('div');
    row.className = 'count';
    row.innerHTML = `<span>${k}</span><b>${v}</b>`;
    countsEl.append(row);
  }
}

function fail(what, err) {
  statusEl.classList.add('error');
  const frame = (err.stack || '').split('\n').find((l) => l.includes('/src/') || l.includes('/assets/'))?.trim();
  statusEl.textContent = `Could not load ${what}: ${err.message}${frame ? ` — ${frame}` : ''}`;
  console.error(err.stack || err);
}

function setLod(lod) {
  state.lod = lod;
  environment?.setLod(lod);
  renderFacts();
  requestRender();
}

compareInput.addEventListener('change', () => {
  state.comparing = compareInput.checked;
  environment?.setComparison(state.comparing);
  renderFacts();
  requestRender();
});
lodSelect.addEventListener('change', () => setLod(lodSelect.value));
wireInput.addEventListener('change', () => {
  state.wireframe = wireInput.checked;
  environment?.group.traverse((o) => { if (o.isMesh) o.material.wireframe = wireInput.checked; });
  requestRender();
});
for (const b of document.querySelectorAll('[data-view]')) b.addEventListener('click', () => applyView(b.dataset.view));

// orbit and zoom
let dragging = false;
let lastPointer = { x: 0, y: 0 };
canvas.addEventListener('pointerdown', (e) => {
  dragging = true;
  lastPointer = { x: e.clientX, y: e.clientY };
  canvas.setPointerCapture(e.pointerId);
});
canvas.addEventListener('pointermove', (e) => {
  if (!dragging) return;
  state.az -= (e.clientX - lastPointer.x) * 0.006;
  state.elev = THREE.MathUtils.clamp(state.elev + (e.clientY - lastPointer.y) * 0.005, 0.08, 1.32);
  lastPointer = { x: e.clientX, y: e.clientY };
  frameCamera();
});
canvas.addEventListener('pointerup', () => { dragging = false; });
canvas.addEventListener('pointercancel', () => { dragging = false; });
canvas.addEventListener('wheel', (e) => {
  e.preventDefault();
  state.dist = THREE.MathUtils.clamp(state.dist * Math.exp(e.deltaY * 0.0012), 5, 140);
  frameCamera();
}, { passive: false });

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

function tick(now) {
  const dt = Math.min(0.05, (now - last) / 1000);
  last = now;
  if (environment) {
    environment.update(dt);
    renderer.render(scene, camera);
    frameStats = { calls: renderer.info.render.calls, triangles: renderer.info.render.triangles };
    factTimer += dt;
    if (firstFrame || factTimer > 0.4) { firstFrame = false; factTimer = 0; renderFacts(); }
    requestAnimationFrame(tick);
    return;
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
    statusEl.textContent = 'Loading the six assets…';
    const [m, romanManifest] = await Promise.all([
      fetch(MANIFEST_URL).then((r) => r.json()),
      fetch(ROMAN_MANIFEST_URL).then((r) => r.json()),
    ]);
    manifest = m;
    environment = await buildEnvironment({
      manifest, modelDir: MODEL_DIR, romanManifest, romanModelDir: ROMAN_MODEL_DIR, renderer,
    });
    scene.add(environment.group);
    environment.setLod('LOD0');
    // the close framing follows the halted draft team, wherever the layout put it
    const team = environment.layout.team;
    SCENE.cameras.close.target = [team.x, 1.25, team.z];
    SCENE.cameras.medium.target = [team.x - 2, 1.5, team.z - 2];
    window.__environment = {
      scene, camera, renderer, state, manifest, layout: environment.layout,
      get env() { return environment; },
      view: applyView,
      stats: () => ({ ...frameStats, vegetation: environment.vegetationTriangles, figures: environment.figureTriangles, counts: environment.counts() }),
    };
    applyView('distant');
    renderCounts();
    renderFacts();
    statusEl.textContent = '60 × 60 m prototype — road, cork-oak wood, granite rise, heather and bracken. O Vau comparison swaps the old recipe on the same placements.';
  } catch (err) {
    fail('the environment', err);
  }
})();
