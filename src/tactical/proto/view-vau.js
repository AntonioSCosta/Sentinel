// G1.5a — a vista do Vau: paisagem (flora.js), tropas com esqueleto (troops.js) e câmara de diorama. Só desenha o estado que a
// simulação lhe dá: recebe apenas os grupos que o bando vê, nunca decide quem vê quem, e nada que a câmara faça revela mais.
// Mesma interface que `view.js` (M1.2), que continua como está. Qualidade baixa/média/alta: nunca muda o número de tropas.
import * as THREE from 'three';
import { loadTroops } from './troops.js';
import { buildLandscape } from './flora.js';
import { loadRoundhouse } from '../../campaign-map-3d/roundhouse.js';
import { radius } from '../combat.js';

/** Qualidade: sombras, distâncias de detalhe, densidade do mato, sombras dos homens e ritmo das animações ao longe. */
export const QUALITY = {
  baixa: { pixelRatio: 1, shadowMap: 1024, lodNear: 35, scrubKeep: 0.45, grass: false, cullFar: 260, troopShadow: 0, animNear: 25, animFar: 1 / 12 },
  media: { pixelRatio: 1.5, shadowMap: 2048, lodNear: 60, scrubKeep: 0.75, grass: true, cullFar: 340, troopShadow: 45, animNear: 40, animFar: 1 / 15 },
  alta: { pixelRatio: 2, shadowMap: 4096, lodNear: 95, scrubKeep: 1, grass: true, cullFar: 420, troopShadow: 90, animNear: 60, animFar: 1 / 20 },
};
const FIG = 1.15;   // as figuras são desenhadas um pouco maiores do que o real, para se lerem no diorama
const hash = (a, b) => { const s = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return s - Math.floor(s); };
const COLORS = { lus: '#efe0b0', rom: '#d8483c', sel: '#ffcf4a', threat: '#ff5a3c', broken: '#f0a23a' };

/** Traje de cada homem: o chefe no grupo dos Lobos, o centurião à frente da vanguarda, o resto por papel e por posição. */
function outfitOf(g, i) {
  if (g.side === 'lusitanos') {
    if (g.role === 'fundeiro') return 'fundeiro';
    if (g.id === 'lobos' && i === 0) return 'chefe';
    return ['lanceiro', 'espadeiro', 'guerreiro'][(i + g.id.length) % 3];
  }
  if (g.role === 'velite') return 'velite';
  return g.id === 'vanguarda' && i === 0 ? 'centuriao' : 'legionario';
}

/**
 * Cria a vista do Vau. Devolve a interface da vista do M1.2 mais `ready` (promessa: o modelo das tropas carregou).
 * `opts.quality`: 'baixa' | 'media' | 'alta'.
 */
export function createVauView(canvas, field, opts = {}) {
  const map = field.map, Q = () => QUALITY[opts.quality] ?? QUALITY.media;
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(Q().pixelRatio, window.devicePixelRatio || 1));
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.08;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  const scene = new THREE.Scene(), sky = new THREE.Color('#cfd3c0');
  scene.background = sky; scene.fog = new THREE.Fog(sky, 260, 760);
  const camera = new THREE.PerspectiveCamera(36, 1, 0.3, 1600);
  scene.add(new THREE.HemisphereLight('#e6ecef', '#5d4c33', 1.05));
  const sun = new THREE.DirectionalLight('#ffe3b8', 2.6);
  sun.castShadow = true; sun.shadow.mapSize.set(Q().shadowMap, Q().shadowMap); sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.5;
  scene.add(sun, sun.target);
  const W = map.w, H = map.h;
  const cam = { tx: field.ford.x - 26, ty: field.ford.y - 10, dist: 118, yaw: 0.4, pitch: 0.82, shake: 0 };

  // --- paisagem: a mesma definição de terreno que a simulação usa ---
  const land = buildLandscape(map, { seed: 7 });
  scene.add(land.group);
  loadRoundhouse().then(([lod]) => {   // a casa de pastor nos socalcos, assim que o modelo carrega
    const h = lod.clone(), t = map.def.terraces, cx = t.reduce((a, p) => a + p.x, 0) / t.length, cy = t.reduce((a, p) => a + p.y, 0) / t.length;
    h.scale.multiplyScalar(0.5); h.position.set(cx + 4, map.heightAt(cx + 4, cy) - 0.2, cy); h.rotation.y = 0.6;
    h.traverse(o => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
    land.group.add(h);
  }).catch(() => {});

  // --- camada da preparação: o que não se pode ocupar (estrada, água, rochas, orla) ---
  const prepLayer = new THREE.Group();
  {
    const pos = [], idx = [], step = 1;
    for (let y = 0; y < H; y += step) for (let x = 0; x < W; x += step) {
      if (field.canPlace(x + 0.5, y + 0.5)) continue;
      const b = pos.length / 3;
      for (const [dx, dy] of [[0, 0], [step, 0], [0, step], [step, step]]) pos.push(x + dx, map.heightAt(x + dx, y + dy) + 0.25, y + dy);
      idx.push(b, b + 2, b + 1, b + 1, b + 2, b + 3);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx);
    const m = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: '#c0392b', transparent: true, opacity: 0.2, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4 }));
    m.renderOrder = 3; prepLayer.add(m);
  }
  scene.add(prepLayer);

  // --- tropas ---
  let troops = null;
  const visuals = new Map(), corpses = [], shots = [], parts = [];
  const ringGeo = new THREE.RingGeometry(0.86, 1, 48).rotateX(-Math.PI / 2);
  const ringMat = side => new THREE.MeshBasicMaterial({ color: side === 'lusitanos' ? COLORS.lus : COLORS.rom, transparent: true, opacity: 0.85, depthTest: false, depthWrite: false });
  const lineMat = () => new THREE.LineDashedMaterial({ color: '#f4e7c0', dashSize: 1.6, gapSize: 1, transparent: true, opacity: 0.9, depthTest: false });
  const MAXLINE = 160;

  function makeVisual(g) {
    const men = [];
    for (let i = 0; i < g.men; i++) {
      const s = troops.make(outfitOf(g, i), i + g.id.length);
      const arm = s.object.getObjectByName('upperarm_l'), rest = arm?.quaternion.clone();   // a pose em repouso (T), para provar que ninguém fica nela
      s.object.scale.setScalar(FIG); s.object.position.set(g.x, map.heightAt(g.x, g.y), g.y);
      s.play(g.side === 'lusitanos' && g.hidden ? 'Crouch_Idle_Loop' : 'Idle_Loop', { fade: 0, offset: hash(i, 3) * 2 });
      s.pose();
      if (g.side === 'lusitanos') s.addGhost('#d9cba6');   // silhueta, desenhada só onde algo alto tapa o homem
      scene.add(s.object);
      men.push({ s, arm, rest, x: g.x + (hash(i, 1) - 0.5) * 3, y: g.y + (hash(i, 2) - 0.5) * 3, yaw: g.facing ?? 0, alive: true, acc: 0, once: 0, phase: hash(i, 9) });
    }
    const ring = new THREE.Mesh(ringGeo, ringMat(g.side)); ring.renderOrder = 20; scene.add(ring);
    const line = new THREE.Line(new THREE.BufferGeometry().setAttribute('position', new THREE.Float32BufferAttribute(new Float32Array(MAXLINE * 3), 3)), lineMat());
    line.renderOrder = 19; line.frustumCulled = false; line.visible = false; scene.add(line);
    return { id: g.id, side: g.side, role: g.role, men, ring, line, x: g.x, y: g.y, vel: 0, stale: false, lastMen: g.men, volleyT: 0 };
  }
  function dropVisual(v) {
    for (const m of v.men) { scene.remove(m.s.object); m.s.mixer.stopAllAction(); m.s.mixer.uncacheRoot(m.s.object); }
    scene.remove(v.ring, v.line); v.ring.material.dispose(); v.line.geometry.dispose(); v.line.material.dispose();
  }

  /** Lugares dos homens: formação (legionários e vélites em ordem), coluna (em marcha ou em sítios estreitos) ou bando solto (lusitanos). */
  function slots(n, g, v) {
    const out = [], loose = g.side === 'lusitanos', fx = Math.cos(g.facing ?? 0), fy = Math.sin(g.facing ?? 0), sx = -fy, sy = fx;
    const narrow = field.nav.clearAt(g.x, g.y) < radius(g.men) * 1.6, marching = v.vel > 0.5 && !g.engaged;
    const files = loose ? Math.max(2, Math.ceil(Math.sqrt(n))) : g.rough ? 3 : narrow || marching ? 2 : Math.ceil(Math.sqrt(n * 2));
    const gap = loose ? (g.hidden ? 1.3 : 1.9) : g.rough ? 1.9 : 1.3, back = loose ? 1.7 : 1.45;
    for (let i = 0; i < n; i++) {
      const row = Math.floor(i / files), file = i % files, lat = (file - (Math.min(files, n - row * files) - 1) / 2) * gap, bk = row * back - (Math.ceil(n / files) - 1) * back / 2;
      const j = loose ? 0.45 : g.rough ? 0.6 : 0.08;
      out.push({ x: g.x + sx * lat - fx * bk + (hash(i, 5) - 0.5) * j * 2, y: g.y + sy * lat - fy * bk + (hash(i, 6) - 0.5) * j * 2 });
    }
    return out;
  }
  /** A animação de um homem pelo estado do grupo (movimento, combate, cobertura, debandada). */
  function clipOf(g, v, m, i) {
    if (g.state === 'debandada') return ['Sprint_Loop', 1];
    const sneak = g.order?.type === 'mover' && g.order.pace === 'furtivo';
    if (g.engaged) return [g.side === 'romanos' ? (i & 1 ? 'Sword_Regular_B' : 'Sword_Regular_A') : (i % 3 === 0 ? 'Sword_Attack' : i & 1 ? 'Sword_Regular_B' : 'Sword_Regular_A'), 0.9 + m.phase * 0.2];
    if (v.vel > 0.25) {
      if (g.side === 'lusitanos' && g.hidden) return ['Crouch_Fwd_Loop', Math.max(0.6, v.vel / 1.1)];
      if (v.vel < 2.2 || sneak) return ['Walk_Loop', Math.max(0.55, v.vel / 1.35)];
      return [v.vel < 3.6 ? 'Jog_Fwd_Loop' : 'Sprint_Loop', Math.max(0.7, v.vel / (v.vel < 3.6 ? 3.3 : 5.6))];
    }
    if (g.side === 'lusitanos') return [g.hidden ? 'Crouch_Idle_Loop' : 'Idle_Loop', 1];
    return [g.alerted ? 'Sword_Idle' : 'Idle_Loop', 1];
  }

  // --- partículas e projéteis ---
  const PN = 500, pGeo = new THREE.BufferGeometry(), pPos = new Float32Array(PN * 3), pCol = new Float32Array(PN * 3);
  pGeo.setAttribute('position', new THREE.BufferAttribute(pPos, 3)); pGeo.setAttribute('color', new THREE.BufferAttribute(pCol, 3));
  const points = new THREE.Points(pGeo, new THREE.PointsMaterial({ size: 0.5, vertexColors: true, sizeAttenuation: true, depthWrite: false }));
  points.frustumCulled = false; scene.add(points);
  for (let i = 0; i < PN; i++) pPos[i * 3 + 1] = -100;
  const stones = new THREE.InstancedMesh(new THREE.SphereGeometry(0.14, 6, 4), new THREE.MeshStandardMaterial({ color: '#6d6a64' }), 160);
  const javs = new THREE.InstancedMesh(new THREE.BoxGeometry(1.4, 0.05, 0.05), new THREE.MeshStandardMaterial({ color: '#8a6a3a' }), 48);
  for (const m of [stones, javs]) { m.count = 0; m.frustumCulled = false; scene.add(m); }
  function burst(x, y, n, color, speed = 4, up = 3) {
    const c = new THREE.Color(color), z = map.heightAt(x, y);
    for (let i = 0; i < n && parts.length < PN; i++) parts.push({ x, y: z + 0.8, z: y, vx: (Math.random() - 0.5) * speed, vy: Math.random() * up, vz: (Math.random() - 0.5) * speed, life: 0.5 + Math.random() * 0.6, c });
  }

  // --- anéis de alcance de deteção, a seguir o relevo ---
  const rangeLines = []; let rangeKey = '';
  const rangeMats = { exposed: new THREE.LineDashedMaterial({ color: '#ff7a5c', dashSize: 1.2, gapSize: 0.8, transparent: true, opacity: 0.85, depthTest: false }),
    hidden: new THREE.LineDashedMaterial({ color: '#f3dd8c', dashSize: 1.6, gapSize: 1.2, transparent: true, opacity: 0.5, depthTest: false }) };

  const ray = new THREE.Raycaster(), ndc = new THREE.Vector2(), tmpV = new THREE.Vector3();
  const quality = () => ({ lodNear: Q().lodNear, cullFar: Q().cullFar, scrubKeep: Q().scrubKeep, grass: Q().grass });
  let clock = 0;
  const ready = loadTroops().then(t => { troops = t; });

  function placeCamera() {
    cam.tx = Math.min(W + 20, Math.max(-20, cam.tx)); cam.ty = Math.min(H + 20, Math.max(-20, cam.ty));
    cam.pitch = Math.min(1.45, Math.max(0.28, cam.pitch)); cam.dist = Math.min(240, Math.max(9, cam.dist));
    const tz = map.heightAt(cam.tx, cam.ty), s = cam.shake > 0 ? cam.shake : 0, jx = (Math.random() - 0.5) * s, jy = (Math.random() - 0.5) * s;
    camera.position.set(cam.tx + Math.sin(cam.yaw) * Math.cos(cam.pitch) * cam.dist + jx, tz + Math.sin(cam.pitch) * cam.dist + jy, cam.ty + Math.cos(cam.yaw) * Math.cos(cam.pitch) * cam.dist);
    // a câmara nunca fica dentro do relevo
    const floor = map.heightAt(camera.position.x, camera.position.z) + 2.5;
    if (camera.position.y < floor) camera.position.y = floor;
    camera.lookAt(cam.tx + jx * 0.5, tz + 0.8, cam.ty);
    const span = Math.min(170, Math.max(40, cam.dist * 0.95));
    Object.assign(sun.shadow.camera, { left: -span, right: span, top: span, bottom: -span, near: 10, far: 700 }); sun.shadow.camera.updateProjectionMatrix();
    sun.target.position.set(cam.tx, tz, cam.ty); sun.position.set(cam.tx - 95, tz + 105, cam.ty - 70);
    scene.fog.near = 200 + cam.dist * 1.2; scene.fog.far = 700 + cam.dist * 2;
  }
  function resize() {
    const w = canvas.clientWidth || innerWidth, h = canvas.clientHeight || innerHeight, pr = renderer.getPixelRatio();
    if (canvas.width !== Math.floor(w * pr) || canvas.height !== Math.floor(h * pr)) { renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix(); }
  }
  const linePath = (v, g, to, opts2) => {   // a ordem desenhada pelo caminho real que o grupo vai seguir
    const a = v.line.geometry.attributes.position; let n = 0;
    const put = (x, y) => { if (n < MAXLINE) { a.setXYZ(n++, x, map.heightAt(x, y) + 0.5, y); } };
    put(g.x, g.y);
    const path = g.nav?.path, i = g.nav?.i;
    if (path && path.length > 1) for (let k = Math.max(1, i ?? 1); k < path.length; k++) put(path[k].x, path[k].y);
    else if (to) put(to.x, to.y);
    v.line.geometry.setDrawRange(0, n); a.needsUpdate = true; v.line.computeLineDistances(); v.line.visible = n > 1;
  };

  return {
    ready,
    dispose() { renderer.dispose(); renderer.forceContextLoss(); },
    setPrep(on) { prepLayer.visible = on; },
    /** Anéis de alcance de deteção: [{ x, y, r, kind: 'exposed' | 'hidden' }]; só se refazem quando mudam. */
    setRanges(rings) {
      const key = rings.map(r => `${Math.round(r.x)},${Math.round(r.y)},${Math.round(r.r)},${r.kind}`).join('|');
      if (key === rangeKey) return;
      rangeKey = key;
      rings.forEach((r, i) => {
        let l = rangeLines[i];
        if (!l) { l = rangeLines[i] = new THREE.LineLoop(new THREE.BufferGeometry(), rangeMats.hidden); l.renderOrder = 18; l.frustumCulled = false; scene.add(l); }
        const pts = [];
        for (let k = 0; k < 120; k++) { const a = k / 120 * 6.283185307179586, x = r.x + Math.cos(a) * r.r, y = r.y + Math.sin(a) * r.r; pts.push(new THREE.Vector3(x, map.heightAt(x, y) + 0.4, y)); }
        l.geometry.dispose(); l.geometry = new THREE.BufferGeometry().setFromPoints(pts); l.computeLineDistances();
        l.material = rangeMats[r.kind] || rangeMats.hidden; l.visible = true;
      });
      for (let i = rings.length; i < rangeLines.length; i++) rangeLines[i].visible = false;
    },
    reset() {
      for (const v of visuals.values()) dropVisual(v); visuals.clear();
      for (const c of corpses) { scene.remove(c.m.s.object); c.m.s.mixer.stopAllAction(); } corpses.length = 0; shots.length = 0; parts.length = 0;
    },
    /** Sincroniza com o estado: `groups` são só os que o ecrã pode mostrar (os romanos que o bando vê). Os outros desaparecem. */
    sync(groups, dt, o = {}) {
      if (!troops) return;
      clock += dt;
      const shown = new Set(), q = Q();
      for (const g of groups) {
        shown.add(g.id);
        let v = visuals.get(g.id);
        if (!v) { v = makeVisual(g); visuals.set(g.id, v); }
        const off = g.left !== null && g.left !== undefined;
        if (v.stale) { for (const m of v.men) { m.x = g.x; m.y = g.y; } v.stale = false; v.x = g.x; v.y = g.y; }   // voltou a ser visto: sem deslizar desde onde estava
        if (dt > 0) v.vel = v.vel * 0.7 + Math.hypot(g.x - v.x, g.y - v.y) / dt * 0.3;
        v.x = g.x; v.y = g.y; v.volleyT = Math.max(0, v.volleyT - dt);
        const living = v.men.filter(m => m.alive);
        if (g.men < living.length) {   // morreram homens: os últimos caem onde estão
          for (const m of living.slice(g.men)) {
            m.alive = false; m.s.play('Death01', { fade: 0.05, once: true }); m.s.pose();
            if (m.s.ghost) m.s.ghost.visible = false;
            corpses.push({ m, t: 0 }); burst(m.x, m.y, 8, '#8d221f', 3, 2);
          }
        }
        const alive = v.men.filter(m => m.alive);
        for (const m of v.men) { m.s.object.visible = !off || !m.alive; if (m.s.ghost && !m.alive) m.s.ghost.visible = false; }
        v.ring.visible = !off && alive.length > 0;
        if (off) { v.line.visible = false; continue; }
        const sl = slots(alive.length, g, v);
        alive.forEach((m, i) => {
          const t = sl[i], dx = t.x - m.x, dy = t.y - m.y, d = Math.hypot(dx, dy);
          const sp = d > 12 ? d : Math.min(d, (g.state === 'debandada' ? 9 : 6.5) * dt + d * Math.min(1, dt * 5));
          if (d > 1e-3) { m.x += dx / d * sp; m.y += dy / d * sp; }
          let want = g.facing ?? 0;
          const tgt = g.engaged && g.target && o.lookup ? o.lookup(g.target) : null;
          if (tgt) want = Math.atan2(tgt.y - m.y, tgt.x - m.x); else if (d > 0.4) want = Math.atan2(dy, dx);
          let dyaw = want - m.yaw; dyaw = Math.atan2(Math.sin(dyaw), Math.cos(dyaw)); m.yaw += dyaw * Math.min(1, dt * 8);
          const obj = m.s.object;
          obj.position.set(m.x, map.heightAt(m.x, m.y), m.y); obj.rotation.y = Math.PI / 2 - m.yaw;
          if (m.once > 0) { m.once -= dt; if (m.once <= 0) m.s.clip = null; }
          if (m.once <= 0) { const [clip, rate] = clipOf(g, v, m, i); m.s.play(clip, { fade: 0.25, rate, offset: m.phase * 1.7 }); }
          m.s.mesh && (m.s.mesh.castShadow = camera.position.distanceTo(obj.position) < q.troopShadow);
          if (m.s.ghost) m.s.ghost.visible = g.side === 'lusitanos' && field.nav.passable(m.x, m.y) && ['souto', 'sobreiral', 'granito'].includes(map.kindNameAt(m.x, m.y));
          // animação: perto a cada imagem, longe com menos frequência; em pausa só se aplica uma mudança pedida
          const dcam = camera.position.distanceTo(obj.position);
          if (dt > 0) { m.acc += dt; const every = dcam < q.animNear ? 0 : dcam < q.animNear * 2.25 ? 1 / 30 : q.animFar; if (m.acc >= every) { m.s.update(m.acc); m.acc = 0; } }
          else if (m.s.dirty) m.s.pose();
        });
        // anel e linha da ordem
        const r = radius(Math.max(1, alive.length)) * 1.15 + 0.9, sel = o.selected === g.id, threat = o.threats?.has(g.id);
        v.ring.position.set(g.x, map.heightAt(g.x, g.y) + 0.15, g.y);
        v.ring.scale.setScalar(r * (sel ? 1 + Math.sin(clock * 6) * 0.05 : 1));
        v.ring.material.color.set(sel ? COLORS.sel : threat ? COLORS.threat : g.side === 'lusitanos' ? COLORS.lus : g.rough ? COLORS.broken : COLORS.rom);
        const k = Math.min(1, Math.max(0.25, (cam.dist - 12) / 50));   // de perto, os anéis esbatem-se: veem-se os guerreiros
        v.ring.material.opacity = (g.hidden ? 0.45 : g.state === 'debandada' ? 0.35 : threat ? 0.6 + Math.abs(Math.sin(clock * 7)) * 0.4 : 0.9) * k;
        if (threat && !sel) v.ring.scale.setScalar(r * (1.05 + Math.abs(Math.sin(clock * 7)) * 0.12));
        v.line.visible = false;
        const mine = g.side === 'lusitanos';
        if (mine && (sel || o.showPlans) && g.order && ['atacar', 'mover', 'retirar'].includes(g.order.type)) {
          let to = null;
          if (g.order.type === 'atacar') to = g.order.target !== undefined ? o.lookup?.(g.order.target) : { x: g.order.x, y: g.order.y };
          else if (g.order.type === 'mover') to = g.order.path[g.order.path.length - 1];
          else if (g.order.x !== undefined) to = { x: g.order.x, y: g.order.y };
          else to = field.EXITS.lusitanos.reduce((b, e) => (!b || Math.hypot(e.x - g.x, e.y - g.y) < Math.hypot(b.x - g.x, b.y - g.y) ? e : b), null);
          if (to && to.left == null) {
            linePath(v, g, to);
            v.line.material.color.set(g.order.type === 'retirar' ? (g.order.x !== undefined ? '#8fd0a8' : '#9fc3d6') : g.order.pace === 'furtivo' ? '#c9b8e8' : g.order.type === 'atacar' && g.order.target !== undefined ? '#ff8a6a' : '#f4e7c0');
            v.line.material.opacity = g.hidden ? 0.6 : 0.9;
          }
        } else if (!mine && g.order?.type === 'atacar' && g.order.target !== undefined && !g.engaged && g.state === 'ativo') {   // ameaça romana visível
          const to = o.lookup?.(g.order.target);
          if (to && to.left == null && !to.hidden) { linePath(v, { x: g.x, y: g.y }, to); v.line.material.color.set('#ff4a33'); v.line.material.opacity = 0.75; }
        }
      }
      for (const [id, v] of visuals) if (!shown.has(id)) {   // fora de vista: nem figuras, nem anel
        for (const m of v.men) { m.s.object.visible = false; if (m.s.ghost) m.s.ghost.visible = false; }
        v.ring.visible = false; v.line.visible = false; v.stale = true;
      }
      // cadáveres: os mais velhos somem
      for (const c of corpses) { c.t += dt; if (dt > 0) c.m.s.update(dt); }
      while (corpses.length > 60) { const c = corpses.shift(); scene.remove(c.m.s.object); c.m.s.mixer.stopAllAction(); }
      // projéteis
      let si = 0, ji = 0; const m4 = new THREE.Matrix4(), qn = new THREE.Quaternion(), one = new THREE.Vector3(1, 1, 1), pv = new THREE.Vector3();
      for (let i = shots.length - 1; i >= 0; i--) {
        const s = shots[i]; s.t += dt;
        if (s.t < 0) continue;
        const u = s.t / s.dur;
        if (u >= 1) { burst(s.tx, s.ty, 3, '#8a7a5a', 2, 1.5); shots.splice(i, 1); continue; }
        const x = s.fx + (s.tx - s.fx) * u, y = s.fy + (s.ty - s.fy) * u, h = map.heightAt(x, y) + 1.4 + Math.sin(u * Math.PI) * s.arc;
        if (s.kind === 'stone' && si < 160) { m4.makeTranslation(x, h, y); stones.setMatrixAt(si++, m4); }
        if (s.kind === 'jav' && ji < 48) {
          const vy = Math.cos(u * Math.PI) * s.arc * Math.PI / s.dur;
          qn.setFromUnitVectors(new THREE.Vector3(1, 0, 0), tmpV.set((s.tx - s.fx) / s.dur, vy, (s.ty - s.fy) / s.dur).normalize());
          javs.setMatrixAt(ji++, m4.compose(pv.set(x, h, y), qn, one));
        }
      }
      stones.count = si; javs.count = ji; stones.instanceMatrix.needsUpdate = true; javs.instanceMatrix.needsUpdate = true;
      for (let i = parts.length - 1; i >= 0; i--) { const p = parts[i]; p.life -= dt; if (p.life <= 0) { parts.splice(i, 1); continue; } p.vy -= 9 * dt; p.x += p.vx * dt; p.y = Math.max(map.heightAt(p.x, p.z) + 0.05, p.y + p.vy * dt); p.z += p.vz * dt; }
      for (let i = 0; i < PN; i++) {
        const p = parts[i];
        if (p) { pPos.set([p.x, p.y, p.z], i * 3); const f = Math.min(1, p.life / 0.4); pCol.set([p.c.r * f + sky.r * (1 - f), p.c.g * f + sky.g * (1 - f), p.c.b * f + sky.b * (1 - f)], i * 3); } else pPos[i * 3 + 1] = -100;
      }
      pGeo.attributes.position.needsUpdate = true; pGeo.attributes.color.needsUpdate = true;
      cam.shake = Math.max(0, cam.shake - dt * 2.5);
    },
    syncCarts() {},
    flare(x, y) { burst(x, y, 30, '#f0772e', 5, 5); },
    volley(from, to, kind, men) {
      const n = Math.min(kind === 'stone' ? 8 : 4, Math.max(1, men));
      for (let i = 0; i < n; i++) {
        const sx = from.x + (Math.random() - 0.5) * 3, sy = from.y + (Math.random() - 0.5) * 3, d = Math.hypot(to.x - sx, to.y - sy);
        shots.push({ kind: kind === 'stone' ? 'stone' : 'jav', fx: sx, fy: sy, tx: to.x + (Math.random() - 0.5) * 3, ty: to.y + (Math.random() - 0.5) * 3, t: -i * 0.07, dur: 0.35 + d / 45, arc: kind === 'stone' ? 1.5 + d * 0.07 : 2 + d * 0.12 });
      }
      const v = visuals.get(from.id);   // quem atira, atira: o gesto de arremesso
      if (v) for (const m of v.men) if (m.alive) { m.s.play('OverhandThrow', { fade: 0.1, once: true }); m.once = 0.9; }
    },
    hit(id, n) {
      const v = visuals.get(id); if (!v) return;
      burst(v.x, v.y, 10 + n * 8, '#d9572e', 5, 3);
      const alive = v.men.filter(m => m.alive).slice(0, 2);
      for (const m of alive) { m.s.play('Hit_Chest', { fade: 0.05, once: true }); m.once = 0.4; }
    },
    charge(id) { const v = visuals.get(id); if (v) { burst(v.x, v.y, 30, '#b59b6a', 8, 2.2); cam.shake = Math.max(cam.shake, 0.6); } },
    shake(s) { cam.shake = Math.max(cam.shake, s); },
    where(id) { const v = visuals.get(id); return v && v.ring.visible ? { x: v.x, y: v.y } : null; },
    /** Converte um ponto do ecrã em coordenadas do campo ({x, y}) seguindo o raio pelo relevo: com desníveis, o plano plano erraria. */
    pick(clientX, clientY) {
      const r = canvas.getBoundingClientRect();
      ndc.set(((clientX - r.left) / r.width) * 2 - 1, -((clientY - r.top) / r.height) * 2 + 1);
      ray.setFromCamera(ndc, camera);
      const o = ray.ray.origin, d = ray.ray.direction;
      let prev = 0;
      for (let t = 0; t < 900; t += 1.5) {
        const x = o.x + d.x * t, y = o.y + d.y * t, z = o.z + d.z * t;
        if (y <= map.heightAt(x, z)) {
          let a = prev, b = t;
          for (let k = 0; k < 14; k++) { const m = (a + b) / 2; if (o.y + d.y * m <= map.heightAt(o.x + d.x * m, o.z + d.z * m)) b = m; else a = m; }
          return { x: o.x + d.x * b, y: o.z + d.z * b };
        }
        prev = t;
      }
      return null;
    },
    project(x, y, h = 0) {
      tmpV.set(x, map.heightAt(x, y) + h, y).project(camera);
      const r = canvas.getBoundingClientRect();
      return { x: (tmpV.x + 1) / 2 * r.width, y: (1 - tmpV.y) / 2 * r.height, visible: tmpV.z < 1 };
    },
    pan(dx, dy) { const c = Math.cos(cam.yaw), s = Math.sin(cam.yaw); cam.tx += dx * c + dy * s; cam.ty += -dx * s + dy * c; },
    zoom(f) { cam.dist *= f; },
    rotate(a) { cam.yaw += a; },
    tilt(a) { cam.pitch += a; },
    /** Centra a câmara num ponto (por omissão, sem mexer na distância). */
    focus(x, y, dist) { cam.tx = x; cam.ty = y; if (dist) cam.dist = dist; },
    get camera() { return cam; },
    get threeCamera() { return camera; },
    render() {
      resize(); placeCamera();
      camera.updateMatrixWorld(); land.update(camera, quality());
      renderer.render(scene, camera);
    },
    info: () => ({ calls: renderer.info.render.calls, triangles: renderer.info.render.triangles }),
    /** Ids dos grupos com figuras visíveis e quantos homens (para provar que a câmara nada revela: só há figuras do que a simulação deixa ver). */
    visibleMen() {
      const out = {};
      for (const [id, v] of visuals) { const n = v.men.filter(m => m.alive && m.s.object.visible).length; if (n && v.ring.visible) out[id] = n; }
      return out;
    },
    /** Quantos homens vivos e visíveis estão na pose em T (braço esquerdo exatamente no repouso): deve ser sempre 0. */
    poseStats() {
      let total = 0, tpose = 0;
      for (const v of visuals.values()) for (const m of v.men) if (m.alive && m.s.object.visible && m.arm && m.rest) { total++; if (m.arm.quaternion.angleTo(m.rest) < 0.02) tpose++; }
      return { total, tpose };
    },
    renderer, scene,
  };
}
