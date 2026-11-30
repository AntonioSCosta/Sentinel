// PROTOTYPE - NOT FOR PRODUCTION — a cena da maqueta: o vale «O Vau» numa das duas escalas, a coluna romana (66 homens,
// 10 grupos) a descer a garganta e a amontoar-se no vau, e o bando lusitano (35 homens, 7 grupos) na crista, na urze, no
// souto e no vau. Momento encenado (não é a simulação): serve para julgar a arte, a escala das tropas e a câmara.
import { makeVau } from '../../src/tactical/maps/vau.js';
import { buildLandscape } from '../../src/tactical/proto/flora.js';
import { loadRoundhouse } from '../../src/campaign-map-3d/roundhouse.js';
import { pointAlong, lineLength } from '../../src/tactical/terrain.js';

export async function modeScene({ THREE, scene, cam, groundAt, lighting, addFigure, label, troops, state }) {
  const t0 = performance.now();
  const map = makeVau(state.scale), d = map.def;
  const bakeMs = performance.now() - t0;
  const [roundhouse] = await loadRoundhouse().catch(() => [null]);
  const land = buildLandscape(map, { seed: 7, roundhouse });
  scene.add(land.group);
  const span = Math.max(map.w, map.h) * 0.8;
  const sun = lighting({ sky: '#cfd3c0', fogNear: Math.max(map.w, map.h) * 1.1, fogFar: Math.max(map.w, map.h) * 3.2, span });
  sun.position.set(map.w * 0.5 - span * 0.85, span * 0.8, map.h * 0.5 - span * 0.6);   // tarde: sombras compridas que mostram o relevo
  sun.target.position.set(map.w / 2, 0, map.h / 2);
  groundAt.fn = (x, y) => map.heightAt(x, y);

  // --- posições: ao longo da estrada (com prolongamento para trás da entrada) e formações ---
  const roadLen = lineLength(d.road);
  const roadAt = a => {
    if (a >= 0) return pointAlong(d.road, Math.min(a, roadLen));
    const p = pointAlong(d.road, 0); return { x: p.x + Math.cos(p.facing) * a, y: p.y + Math.sin(p.facing) * a, facing: p.facing };
  };
  const rng = (() => { let s = 12345; return () => ((s = (s * 16807) % 2147483647) / 2147483647); })();
  /** Lugares dos homens: `files` lado a lado, filas para trás de `facing`; os lusitanos com mais folga e desalinho. */
  function slots(n, x, y, facing, files, loose) {
    const out = [], fx = Math.cos(facing), fy = Math.sin(facing), sx = -fy, sy = fx, gap = loose ? 1.9 : 1.35;
    for (let i = 0; i < n; i++) {
      const row = Math.floor(i / files), file = i % files, lat = (file - (Math.min(files, n) - 1) / 2) * gap, back = row * (loose ? 1.9 : 1.5);
      const j = loose ? 0.6 : 0.12;
      out.push({ x: x + sx * lat - fx * back + (rng() - 0.5) * j * 2, y: y + sy * lat - fy * back + (rng() - 0.5) * j * 2 });
    }
    return out;
  }
  const H = (x, y) => map.heightAt(x, y);
  const face = f => Math.PI / 2 - f;   // direção no mapa → rotação da figura (que olha para +Z)
  const groups = [];
  // os anéis do bando veem-se através das copas; os romanos não (nenhuma ajuda visual revela inimigos tapados)
  const ringMat = side => new THREE.MeshBasicMaterial({ color: side === 'romanos' ? '#d8483c' : '#efe0b0', transparent: true, opacity: 0.75, depthTest: side === 'romanos', depthWrite: false });
  const ringGeo = new THREE.RingGeometry(0.9, 1, 48).rotateX(-Math.PI / 2);
  function group({ name, side, outfits, n, x, y, facing, files, clip, state: st, path, speed = 0, until, then }) {
    const men = [], g = { name, side, men, path, along: path?.start ?? 0, speed, until, then, facing, files };
    const pts = slots(n, x, y, facing, files, side === 'lusitanos');
    pts.forEach((p, i) => {
      const outfit = typeof outfits === 'function' ? outfits(i) : outfits;
      const f = st === 'morto' ? 'Death01' : clip;
      const s = addFigure(troops, outfit, i + name.length, p.x, H(p.x, p.y), p.y, face(facing + (rng() - 0.5) * (side === 'lusitanos' ? 0.5 : 0.12)), f,
        { play: f === 'Death01' ? { once: true, offset: 2.3 } : { rate: 0.9 + rng() * 0.2 }, ghost: side === 'lusitanos' && st !== 'morto' ? '#d9cba6' : undefined });
      men.push({ s, dx: p.x - x, dy: p.y - y });
    });
    const r = Math.sqrt(n) * (side === 'lusitanos' ? 1.25 : 1.0) + 1.2;
    const ring = new THREE.Mesh(ringGeo, ringMat(side)); ring.renderOrder = 20; ring.scale.setScalar(r); scene.add(ring);
    g.ring = ring; g.r = r; g.x = x; g.y = y;
    if (name) g.label = label(name, `${n} · ${st}`, x, H(x, y) + 3.4, y, side === 'romanos' ? 'rom' : '');
    groups.push(g); syncRing(g);
    return g;
  }
  function syncRing(g) { g.ring.position.set(g.x, H(g.x, g.y) + 0.15, g.y); }

  // --- coluna romana: da cabeça (passado o vau) à retaguarda (na garganta) ---
  const F = d.fordAlong, col = [];
  const roman = (name, outfits, n, along, clip, st, files = 2, moving = true) => {
    const p = roadAt(along);
    const g = group({ name, side: 'romanos', outfits, n, x: p.x, y: p.y, facing: p.facing, files, clip, state: st,
      path: moving ? { start: along } : null, speed: moving ? 1.25 : 0 });
    if (moving) col.push(g);
    return g;
  };
  const leg = i => (i === 0 ? 'centuriao' : 'legionario');
  // exploradores: à frente na estrada e um par a espreitar a encosta dos socalcos
  roman('Exploradores', 'velite', 3, F + 46, 'Jog_Fwd_Loop', 'à frente', 1, false);
  const sc = { x: d.terraces[0].x + 6, y: d.terraces[0].y + 18 };
  group({ name: 'Batedores', side: 'romanos', outfits: 'velite', n: 3, x: sc.x, y: sc.y, facing: -1.9, files: 3, clip: 'Walk_Loop', state: 'a espreitar' });
  const van = roman('Vanguarda', leg, 8, F + 9, 'Sword_Regular_A', 'em combate', 3, false);
  roman('Hastados', leg, 8, F - 4, 'Sword_Idle', 'no vau', 3, false);
  roman('Vélites', 'velite', 6, F - 17, 'OverhandThrow', 'a lançar', 3, false);
  roman('Escolta I', leg, 8, F - 33, 'Walk_Loop', 'em marcha');
  roman('Escolta II', leg, 8, F - 49, 'Walk_Loop', 'em marcha');
  roman('Escolta III', leg, 8, F - 65, 'Walk_Loop', 'em marcha');
  roman('Vélites II', 'velite', 6, F - 80, 'Walk_Loop', 'em marcha');
  roman('Retaguarda', leg, 8, F - 94, 'Walk_Loop', 'na garganta');

  // --- bando lusitano ---
  const lus = (name, outfits, n, x, y, facing, clip, st, extra = {}) => group({ name, side: 'lusitanos', outfits, n, x, y, facing, files: 3, clip, state: st, ...extra });
  const toward = (a, b) => Math.atan2(b.y - a.y, b.x - a.x);
  const vanP = { x: van.x, y: van.y };
  const north = { x: van.x + 3, y: van.y - 6 }, chiefP = { x: van.x + 5, y: van.y + 4 };
  lus('Lobos', i => (i === 0 ? 'chefe' : 'espadeiro'), 5, chiefP.x, chiefP.y, toward(chiefP, vanP), 'Sword_Regular_B', 'em combate');
  lus('Javalis', 'lanceiro', 5, north.x, north.y, toward(north, vanP), 'Sword_Attack', 'pelo flanco');
  const tor = d.tors[Math.min(3, d.tors.length - 1)], slingP = { x: tor.x + 4, y: tor.y + 8 };
  lus('Falcões', 'fundeiro', 5, slingP.x, slingP.y, toward(slingP, d.ford), 'OverhandThrow', 'na crista');
  const heathP = roadAt(F - 45), hide = { x: heathP.x + 4, y: heathP.y - Math.min(22, map.h * 0.16) };
  lus('Corvos', 'lanceiro', 5, hide.x, hide.y, toward(hide, heathP), 'Crouch_Idle_Loop', 'escondidos na urze');
  const wood = roadAt(F - 30), woodP = { x: wood.x - 2, y: wood.y + Math.min(20, map.h * 0.15) };
  lus('Ursos', 'guerreiro', 5, woodP.x, woodP.y, toward(woodP, wood), 'Crouch_Idle_Loop', 'escondidos no souto');
  const trail = d.trails[0], tStart = lineLength(trail) * 0.12;
  const tp = pointAlong(trail, tStart);
  lus('Linces', 'espadeiro', 5, tp.x, tp.y, tp.facing, 'Sprint_Loop', 'pelo trilho', { path: { line: trail, start: tStart }, speed: 4.2, until: lineLength(trail) * 0.32, then: 'Crouch_Idle_Loop' });
  const terr = { x: d.terraces[2].x - 6, y: d.terraces[2].y + 4 };
  lus('Águias', 'fundeiro', 5, terr.x, terr.y, toward(terr, sc), 'OverhandThrow', 'nos socalcos');
  // mortos do primeiro choque
  group({ name: '', side: 'romanos', outfits: 'legionario', n: 3, x: van.x - 2, y: van.y + 2, facing: 2.4, files: 3, clip: 'Death01', state: 'morto' }).ring.visible = false;
  group({ name: '', side: 'lusitanos', outfits: 'espadeiro', n: 2, x: van.x + 3, y: van.y + 1, facing: -0.8, files: 2, clip: 'Death01', state: 'morto' }).ring.visible = false;

  // --- movimento: a coluna avança e amontoa-se atrás de quem parou no vau; os Linces descem o trilho ---
  const stopped = new Set();
  window.__maqueta.tick = dt => {
    col.forEach((g, i) => {
      if (stopped.has(g)) return;
      const ahead = i === 0 ? null : col[i - 1];
      const limit = ahead.along - 13;   // pára 13 m atrás do grupo da frente
      const nextA = Math.min(g.along + g.speed * dt, limit);
      if (nextA >= limit - 0.01) { stopped.add(g); for (const m of g.men) m.s.play('Sword_Idle', { fade: 0.4 }); g.label.el.querySelector('.s').textContent = `${g.men.length} · alerta, parados`; }
      move(g, roadAt(nextA), nextA);
    });
    for (const g of groups) if (g.path?.line && !stopped.has(g)) {
      const a = g.along + g.speed * dt;
      if (a >= g.until) { stopped.add(g); for (const m of g.men) m.s.play(g.then, { fade: 0.4 }); g.label.el.querySelector('.s').textContent = `${g.men.length} · emboscados junto à estrada`; }
      move(g, pointAlong(g.path.line, Math.min(a, g.until)), a);
    }
  };
  function move(g, p, along) {
    const dx = p.x - g.x, dy = p.y - g.y;
    g.x = p.x; g.y = p.y; g.along = along;
    const rot = p.facing !== undefined ? p.facing : g.facing, c = Math.cos(rot - g.facing), s = Math.sin(rot - g.facing);
    for (const m of g.men) {
      const ox = m.dx * c - m.dy * s, oy = m.dx * s + m.dy * c, x = g.x + ox, y = g.y + oy;
      m.s.object.position.set(x, H(x, y), y);
      if (dx || dy) m.s.object.rotation.y = face(rot);
    }
    syncRing(g);
    g.label?.p.set(g.x, H(g.x, g.y) + 3.4, g.y);
  }
  // a cabeça da coluna em marcha pára atrás dos Vélites (quietos no vau)
  col.splice(0, 0, { along: F - 17, speed: 0, men: [], label: null });
  stopped.add(col[0]);

  // --- câmara: três vistas por escala ---
  const D = Math.max(map.w, map.h);
  const melee = { x: (van.x + chiefP.x) / 2, y: (van.y + chiefP.y) / 2 };
  const VIEWS = {
    longe: { tx: map.w * 0.5, ty: map.h * 0.55, dist: D * 1.2, yaw: 0.35, pitch: 0.95 },
    meio: { tx: d.ford.x - 6, ty: d.ford.y - 2, dist: D * 0.42, yaw: 0.75, pitch: 0.62 },
    perto: { tx: melee.x, ty: melee.y, dist: 13, yaw: 2.2, pitch: 0.3 },
  };
  cam.maxDist = D * 2.2;
  window.__maqueta.view = v => { Object.assign(cam, VIEWS[v]); state.view = v; for (const b of document.querySelectorAll('[data-view]')) b.classList.toggle('on', b.dataset.view === v); };
  window.__maqueta.view(state.view);
  // os anéis esbatem-se com a câmara perto (vê-se os guerreiros) e ficam nítidos de longe (comandar)
  const camTick = window.__maqueta.tick;
  // o que o bando vê: um grupo romano só tem anel e etiqueta se algum grupo lusitano o vê (linha de vista pelo relevo e pelo
  // granito, a menos de 110 m, e não escondido em mato a mais de 30 m). Regra provisória da maqueta; no G1.5a vem da simulação.
  const band = groups.filter(g => g.side === 'lusitanos' && g.name);
  const TALL = new Set(['souto', 'sobreiral', 'granito']);
  const seen = g => band.some(b => { const d = Math.hypot(b.x - g.x, b.y - g.y); return d < 110 && (d < 30 || map.concealAt(g.x, g.y) < 0.5) && map.los(b, g); });
  let seenT = 0;
  window.__maqueta.tick = dt => {
    camTick(dt);
    const k = Math.min(1, Math.max(0.12, (cam.dist - 10) / 60));
    if ((seenT -= dt) <= 0) {
      seenT = 0.5;
      for (const g of groups) if (g.side === 'romanos' && g.name) g.seen = seen(g);
      // silhuetas só onde algo alto pode tapar o homem (copas, penedos): poupa a passagem quando ele está à vista
      for (const g of band) for (const m of g.men) if (m.s.ghost) { const p = m.s.object.position; m.s.ghost.visible = TALL.has(map.kindNameAt(p.x, p.z)); }
    }
    for (const g of groups) {
      g.ring.material.opacity = 0.8 * k;
      if (g.side === 'romanos' && g.name) { g.ring.visible = g.seen; if (g.label) g.label.el.style.visibility = g.seen ? '' : 'hidden'; }
    }
    land.update(window.__maqueta.camera, window.__maqueta.Q());
  };
  window.__maqueta.map = map;
  window.__maqueta.land = land;
  window.__maqueta.landStats = { ...land.stats, bakeMs: Math.round(bakeMs), field: `${map.w}×${map.h}`, romans: groups.filter(g => g.side === 'romanos' && g.name).reduce((s, g) => s + g.men.length, 0), lusitanians: groups.filter(g => g.side === 'lusitanos' && g.name).reduce((s, g) => s + g.men.length, 0) };
}
