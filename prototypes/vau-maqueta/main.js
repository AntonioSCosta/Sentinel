// PROTOTYPE - NOT FOR PRODUCTION — maqueta visual do G1.5 «Campo vivo» (etapa 0): o campo «O Vau» em duas escalas,
// lusitanos e romanos com esqueleto, câmara de diorama e medições. Os módulos reutilizáveis vivem em src/ (troops.js,
// terrain.js, maps/vau.js, flora.js); esta página só monta a cena e os controlos. Ver README.md.
import * as THREE from 'three';
import { loadTroops, OUTFITS } from '../../src/tactical/proto/troops.js';

const $ = id => document.getElementById(id);
window.__maqueta = {};   // ganchos para as capturas e as medições (a cena acrescenta view, tick e map)
const params = new URLSearchParams(location.search);
const state = {
  mode: params.get('mode') ?? 'cena', scale: params.get('escala') ?? '240', view: params.get('vista') ?? 'meio',
  perf: params.has('perf'), paused: params.has('parado'), quality: params.get('q') ?? 'media',
};
/**
 * Qualidade (sem mexer no número de tropas): sombras, distâncias de detalhe da flora, densidade do mato e da erva,
 * distância a que os homens projetam sombra e o ritmo das animações ao longe.
 */
export const QUALITY = {
  baixa: { pixelRatio: 1, shadowMap: 1024, lodNear: 35, scrubKeep: 0.45, grass: false, cullFar: 260, troopShadow: 0, animNear: 25, animFar: 1 / 12 },
  media: { pixelRatio: 1.5, shadowMap: 2048, lodNear: 60, scrubKeep: 0.75, grass: true, cullFar: 340, troopShadow: 45, animNear: 40, animFar: 1 / 15 },
  alta: { pixelRatio: 2, shadowMap: 4096, lodNear: 95, scrubKeep: 1, grass: true, cullFar: 420, troopShadow: 90, animNear: 60, animFar: 1 / 20 },
};
const Q = () => QUALITY[state.quality] ?? QUALITY.media;

// --- renderer, luz e câmara ---
const canvas = $('view');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(Q().pixelRatio, window.devicePixelRatio || 1));
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.08;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(36, 1, 0.3, 1600);
const cam = { tx: 0, ty: 0, tz: 0, dist: 60, yaw: 0.6, pitch: 0.75 };
const groundAt = { fn: () => 0 };   // altura do chão sob o alvo da câmara (o terreno troca-a)

function place() {
  cam.pitch = Math.min(1.45, Math.max(0.3, cam.pitch));
  cam.dist = Math.min(cam.maxDist ?? 320, Math.max(4, cam.dist));
  cam.tz = groundAt.fn(cam.tx, cam.ty);
  camera.position.set(cam.tx + Math.sin(cam.yaw) * Math.cos(cam.pitch) * cam.dist, cam.tz + Math.sin(cam.pitch) * cam.dist,
    cam.ty + Math.cos(cam.yaw) * Math.cos(cam.pitch) * cam.dist);
  camera.lookAt(cam.tx, cam.tz + 0.8, cam.ty);
}
function resize() {
  const w = innerWidth, h = innerHeight;
  if (canvas.width !== Math.floor(w * renderer.getPixelRatio()) || canvas.height !== Math.floor(h * renderer.getPixelRatio())) {
    renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix();
  }
}

// --- controlos: arrastar desloca, botão direito ou do meio roda e inclina, roda zoom ---
let drag = null;
const keys = new Set();
canvas.addEventListener('contextmenu', e => e.preventDefault());
canvas.addEventListener('pointerdown', e => { drag = { x: e.clientX, y: e.clientY, rotate: e.button !== 0 }; canvas.setPointerCapture(e.pointerId); });
canvas.addEventListener('pointermove', e => {
  if (!drag) return;
  const dx = e.clientX - drag.x, dy = e.clientY - drag.y; drag.x = e.clientX; drag.y = e.clientY;
  if (drag.rotate) { cam.yaw -= dx * 0.006; cam.pitch += dy * 0.004; }
  else { const k = cam.dist / 900, c = Math.cos(cam.yaw), s = Math.sin(cam.yaw); cam.tx += (-dx * c - dy * s) * k; cam.ty += (dx * s - dy * c) * k; }
});
canvas.addEventListener('pointerup', () => { drag = null; });
canvas.addEventListener('wheel', e => { e.preventDefault(); cam.dist *= e.deltaY > 0 ? 1.12 : 0.89; }, { passive: false });
addEventListener('keydown', e => keys.add(e.code));
addEventListener('keyup', e => keys.delete(e.code));
function keyboard(dt) {
  const k = cam.dist * 0.9 * dt, c = Math.cos(cam.yaw), s = Math.sin(cam.yaw);
  if (keys.has('KeyW')) { cam.tx -= s * k; cam.ty -= c * k; }
  if (keys.has('KeyS')) { cam.tx += s * k; cam.ty += c * k; }
  if (keys.has('KeyA')) { cam.tx -= c * k; cam.ty += s * k; }
  if (keys.has('KeyD')) { cam.tx += c * k; cam.ty -= s * k; }
  if (keys.has('KeyQ')) cam.yaw += dt * 1.2;
  if (keys.has('KeyE')) cam.yaw -= dt * 1.2;
  if (keys.has('KeyR')) cam.pitch += dt * 0.8;
  if (keys.has('KeyF')) cam.pitch -= dt * 0.8;
}

// --- etiquetas (uma por grupo; só transform, sem ler o layout) ---
const labels = [];
function label(text, sub, x, y, z, cls = '') {
  const el = document.createElement('div');
  el.className = `lbl ${cls}`; el.innerHTML = `<b>${text}</b>${sub ? `<div class="s">${sub}</div>` : ''}`;
  $('labels').appendChild(el);
  const entry = { el, p: new THREE.Vector3(x, y, z) };
  labels.push(entry);
  return entry;
}
const tmp = new THREE.Vector3();
function drawLabels() {
  for (const l of labels) {
    tmp.copy(l.p).project(camera);
    const vis = tmp.z < 1 && Math.abs(tmp.x) < 1.1 && Math.abs(tmp.y) < 1.1;
    l.el.style.display = vis ? '' : 'none';
    if (vis) l.el.style.transform = `translate(${(tmp.x + 1) / 2 * innerWidth}px, ${(1 - tmp.y) / 2 * innerHeight}px) translate(-50%, -100%)`;
  }
}

// --- luz comum ---
function lighting({ sky = '#c8cdb8', fogNear = 160, fogFar = 520, sunAt = [-90, 140, 110], span = 160 } = {}) {
  scene.background = new THREE.Color(sky);
  scene.fog = new THREE.Fog(sky, fogNear, fogFar);
  scene.add(new THREE.HemisphereLight('#e6ecef', '#5d4c33', 1.05));
  const sun = new THREE.DirectionalLight('#ffe3b8', 2.6);
  sun.position.set(...sunAt); sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -span, right: span, top: span, bottom: -span, near: 10, far: 600 });
  sun.shadow.mapSize.set(Q().shadowMap, Q().shadowMap); sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.5;
  scene.add(sun, sun.target);
  return sun;
}

// --- figuras: lista viva para animar, com ritmo menor longe da câmara ---
const figures = [];
let animMs = 0;
function animate(dt, paused) {
  const t0 = performance.now(), q = Q();
  for (const f of figures) {
    const s = f.soldier, d = camera.position.distanceTo(s.object.position);
    if (s.mesh) s.mesh.castShadow = d < q.troopShadow;   // sombras dos homens só perto: longe são pontos
    if (paused) { if (s.dirty) s.pose(); continue; }      // em pausa a pose fica; só se aplica uma mudança pedida
    f.acc += dt;
    const every = d < q.animNear ? 0 : d < q.animNear * 2.25 ? 1 / 30 : q.animFar;   // perto: todos os fotogramas; longe, menos
    if (f.acc >= every) { s.update(f.acc); f.acc = 0; }
  }
  animMs = animMs * 0.9 + (performance.now() - t0) * 0.1;
}
function addFigure(troops, outfit, i, x, y, z, facing, clip, opts = {}) {
  const s = troops.make(outfit, i);
  s.object.position.set(x, y, z);
  s.object.rotation.y = facing;
  s.object.scale.setScalar(opts.scale ?? FIG);
  s.play(clip, { fade: 0, offset: (i * 0.37) % 1.7, ...opts.play });
  s.pose();   // a primeira pose já aplicada: nunca a pose em T, nem em pausa
  if (opts.ghost) s.addGhost(opts.ghost);
  scene.add(s.object);
  figures.push({ soldier: s, acc: 0 });
  return s;
}
const FIG = 1.15;   // um pouco maiores do que o real, para se lerem no diorama

// --- modos ---
async function modeTroops(troops) {
  lighting({ fogNear: 80, fogFar: 260, span: 30 });
  const g = new THREE.Mesh(new THREE.CircleGeometry(40, 48).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ color: '#8d9563', roughness: 1 }));
  g.receiveShadow = true; scene.add(g);
  const rows = [['Idle_Loop', 'parados'], ['Walk_Loop', 'em marcha'], ['Sword_Regular_A', 'em combate']];
  const names = Object.keys(OUTFITS);
  names.forEach((name, c) => rows.forEach(([clip], r) => {
    const x = (c - (names.length - 1) / 2) * 2.4, z = (r - 1) * 3.2;
    addFigure(troops, name, c + r, x, 0, z, 0, clip);
    if (r === 0) label(name, OUTFITS[name].side === 'romanos' ? 'Roma' : 'Lusitanos', x, 2.6, z - 3.6, OUTFITS[name].side === 'romanos' ? 'rom' : '');
  }));
  Object.assign(cam, { tx: 0, ty: 0.5, dist: 17, yaw: 0, pitch: 0.32, maxDist: 60 });
}
// Teste do escudo romano em combate (?mode=escudo): golpes parados em três momentos, com o tronco a seguir o golpe (antes)
// ou na guarda (agora). Parado de propósito: mostra também que a pausa guarda a pose.
async function modeShield(troops) {
  lighting({ fogNear: 80, fogFar: 260, span: 30 });
  const g = new THREE.Mesh(new THREE.CircleGeometry(40, 48).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ color: '#8d9563', roughness: 1 }));
  g.receiveShadow = true; scene.add(g);
  const cols = ['Sword_Regular_A', 'Sword_Regular_B', 'Sword_Attack'].flatMap(c => [0.25, 0.5, 0.75].map(t => [c, t]));
  cols.forEach(([clip, t], c) => ['golpe', 'guarda'].forEach((torso, r) => {
    const x = (c - (cols.length - 1) / 2) * 2.1, z = r * 3.6, dur = troops.clips[clip].duration;
    addFigure(troops, 'legionario', c, x, 0, z, 0, clip, { play: { torso, rate: 0, offset: t * dur } });
    if (r === 0) label(clip.replace('Sword_', '').replace(/_/g, ' '), `${Math.round(t * 100)} %`, x, 2.4, z - 1.2, 'clip');
  }));
  label('Tronco a seguir o golpe (antes)', '', -9.6, 1.2, -0.4, 'clip'); label('Tronco na guarda (agora)', '', -9.6, 1.2, 3.2, 'clip');
  state.paused = true;
  Object.assign(cam, { tx: 0, ty: 1.8, dist: 14, yaw: 0.35, pitch: 0.32, maxDist: 60 });
}
async function modeAnims(troops) {
  lighting({ fogNear: 80, fogFar: 260, span: 40 });
  const g = new THREE.Mesh(new THREE.CircleGeometry(60, 48).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ color: '#8d9563', roughness: 1 }));
  g.receiveShadow = true; scene.add(g);
  troops.names.forEach((clip, i) => {
    const col = i % 10, row = Math.floor(i / 10), x = (col - 4.5) * 2.8, z = row * 10 - 5;
    addFigure(troops, 'guerreiro', i, x, 0, z, 0, clip);
    addFigure(troops, 'legionario', i, x, 0, z + 2.6, 0, clip);
    label(clip.replace(/_/g, ' '), '', x, 2.4, z - 0.4, 'clip');
  });
  Object.assign(cam, { tx: 0, ty: 2, dist: 31, yaw: 0, pitch: 0.55, maxDist: 80 });
}

// --- arranque: os botões reconstroem a cena na mesma página (a página publicada não recebe parâmetros na URL) ---
const troops = await loadTroops();
let sceneMod = null;
async function build() {
  window.__maqueta.ready = false;
  scene.traverse(o => {   // liberta a paisagem anterior; as malhas das tropas são partilhadas e ficam
    if (o.isSkinnedMesh) return;
    o.geometry?.dispose?.();
    for (const m of [].concat(o.material ?? [])) { m.map?.dispose?.(); m.dispose?.(); }
  });
  scene.clear(); scene.fog = null; figures.length = 0;
  for (const l of labels) l.el.remove(); labels.length = 0;
  window.__maqueta.tick = null; window.__maqueta.landStats = null; groundAt.fn = () => 0;
  if (state.mode === 'tropas') await modeTroops(troops);
  else if (state.mode === 'animacoes') await modeAnims(troops);
  else if (state.mode === 'escudo') await modeShield(troops);
  else { sceneMod ??= await import('./scene.js'); await sceneMod.modeScene({ THREE, scene, cam, groundAt, lighting, addFigure, label, troops, state }); }
  for (const b of document.querySelectorAll('[data-mode]')) b.classList.toggle('on', b.dataset.mode === state.mode);
  for (const b of document.querySelectorAll('[data-scale]')) b.classList.toggle('on', state.mode === 'cena' && b.dataset.scale === state.scale);
  for (const b of document.querySelectorAll('[data-view]')) b.classList.toggle('on', state.mode === 'cena' && b.dataset.view === state.view);
  window.__maqueta.ready = true;
}
let busy = false;
const rebuild = async patch => { if (busy) return; busy = true; Object.assign(state, patch); try { await build(); } finally { busy = false; } };
for (const b of document.querySelectorAll('[data-mode]')) b.addEventListener('click', () => rebuild({ mode: b.dataset.mode }));
for (const b of document.querySelectorAll('[data-scale]')) b.addEventListener('click', () => rebuild({ mode: 'cena', scale: b.dataset.scale }));
for (const b of document.querySelectorAll('[data-view]')) b.addEventListener('click', () => (state.mode === 'cena' ? window.__maqueta.view(b.dataset.view) : rebuild({ mode: 'cena', view: b.dataset.view })));
addEventListener('keydown', e => {
  if (e.code === 'KeyP' && e.shiftKey) { state.perf = !state.perf; $('perf').hidden = !state.perf; }   // Shift+P: medições
  else if (e.code === 'Space') { e.preventDefault(); state.paused = !state.paused; }                     // Espaço: pausa (a pose fica)
});
await build();

// --- ciclo e medições ---
let last = performance.now(), frameMs = 16, renderMs = 0, frames = 0;
function frame(now) {
  const dt = Math.min(0.1, (now - last) / 1000); last = now;
  frameMs = frameMs * 0.95 + (dt * 1000) * 0.05; frames++;
  resize(); keyboard(dt); place();
  animate(dt, state.paused);
  window.__maqueta.tick?.(dt);
  const r0 = performance.now();
  renderer.render(scene, camera);
  renderMs = renderMs * 0.9 + (performance.now() - r0) * 0.1;
  drawLabels();
  if (state.perf && frames % 15 === 0) $('perf').textContent = perfText();
  requestAnimationFrame(frame);
}
function perfText() {
  const i = renderer.info.render;
  return `figuras    ${figures.length}\nchamadas   ${i.calls}\ntriângulos ${(i.triangles / 1000).toFixed(0)} k\nfotograma  ${frameMs.toFixed(1)} ms (${(1000 / frameMs).toFixed(0)} fps)\nanimações  ${animMs.toFixed(2)} ms\nrender CPU ${renderMs.toFixed(2)} ms\n${navigator.userAgent.match(/Chrome\/[\d.]+|Firefox\/[\d.]+|Safari\/[\d.]+/)?.[0] ?? ''}`;
}
$('perf').hidden = !state.perf;
window.__maqueta = Object.assign(window.__maqueta ?? {}, {
  cam, renderer, figures, troops, state, rebuild, scene, camera, Q,
  /** Medições: corre `seconds` de animação e render reais e devolve médias (para o relatório). */
  async measure(seconds = 6) {
    const t = [], a = [], r = [];
    const end = performance.now() + seconds * 1000;
    let prev = performance.now();
    while (performance.now() < end) {
      await new Promise(res => requestAnimationFrame(res));
      const now = performance.now(); t.push(now - prev); prev = now; a.push(animMs); r.push(renderMs);
    }
    const avg = v => v.reduce((s, x) => s + x, 0) / v.length, sorted = [...t].sort((x, y) => x - y);
    const info = renderer.info.render;
    return { figures: figures.length, calls: info.calls, triangles: info.triangles, frameMsAvg: avg(t), frameMsP95: sorted[Math.floor(sorted.length * 0.95)], animMs: avg(a), renderCpuMs: avg(r), frames: t.length,
      gl: (() => { const gl = renderer.getContext(), ext = gl.getExtension('WEBGL_debug_renderer_info'); return ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER); })() };
  },
});
requestAnimationFrame(frame);
