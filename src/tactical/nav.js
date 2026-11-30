// G1.5a — navegação dos grupos num mapa com terreno: grelha de custos e de folgas (pré-calculada do mapa), caminhos A*
// deterministas e movimento com separação entre grupos do mesmo lado. Módulo puro (sem DOM nem Three.js) e determinista:
// só aritmética exata e ordens de desempate fixas, sem sorteios. O simulador (`sim.js`) usa-o quando o campo traz mapa.
import { DT, NAV, TUNING } from './data.js';
import { dist, radius } from './combat.js';

const DIRS = [[1, 0, 10], [-1, 0, 10], [0, 1, 10], [0, -1, 10], [1, 1, 14], [1, -1, 14], [-1, 1, 14], [-1, -1, 14]];
/** Rotações (cos, sin) de 0°, ±30°, ±60° e ±75°: constantes, sem trigonometria no movimento. */
const TURNS = [[1, 0], [0.8660254037844386, 0.5], [0.8660254037844386, -0.5], [0.5, 0.8660254037844386], [0.5, -0.8660254037844386], [0.25881904510252074, 0.9659258262890683], [0.25881904510252074, -0.9659258262890683]];

/**
 * Cria a navegação de um mapa (terrain.js `bakeMap`): `cost` por célula (0 = intransponível), `speed` (tipo de terreno e
 * declive) e `clear` (distância ao obstáculo mais perto, em décimos de célula). `cfg`: NAV.
 */
export function makeNav(map, cfg = NAV) {
  const cs = cfg.cell, x0 = -cfg.pad, y0 = -cfg.pad;
  const nx = Math.ceil((map.w + 2 * cfg.pad) / cs) + 1, ny = Math.ceil((map.h + 2 * cfg.pad) / cs) + 1, n = nx * ny;
  const speed = new Float32Array(n), cost = new Uint8Array(n), clear = new Uint16Array(n);
  const { from, k, min } = cfg.slope;
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
    const c = j * nx + i, x = x0 + (i + 0.5) * cs, y = y0 + (j + 0.5) * cs, kind = map.kindAt(x, y);
    if (!kind.passable) { speed[c] = 0; cost[c] = 0; continue; }
    const slope = map.slopeAt(x, y), f = kind.speed * (slope > from ? Math.max(min, 1 - k * (slope - from)) : 1);
    speed[c] = f; cost[c] = Math.min(250, Math.max(8, Math.round(10 / f)));
  }
  // distância ao obstáculo (chanfro 10/14): duas passagens
  for (let c = 0; c < n; c++) clear[c] = cost[c] === 0 ? 0 : 65535;
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
    const c = j * nx + i; let v = clear[c];
    if (i > 0) v = Math.min(v, clear[c - 1] + 10);
    if (j > 0) { v = Math.min(v, clear[c - nx] + 10); if (i > 0) v = Math.min(v, clear[c - nx - 1] + 14); if (i < nx - 1) v = Math.min(v, clear[c - nx + 1] + 14); }
    clear[c] = v;
  }
  for (let j = ny - 1; j >= 0; j--) for (let i = nx - 1; i >= 0; i--) {
    const c = j * nx + i; let v = clear[c];
    if (i < nx - 1) v = Math.min(v, clear[c + 1] + 10);
    if (j < ny - 1) { v = Math.min(v, clear[c + nx] + 10); if (i < nx - 1) v = Math.min(v, clear[c + nx + 1] + 14); if (i > 0) v = Math.min(v, clear[c + nx - 1] + 14); }
    clear[c] = v;
  }
  const cellOf = (x, y) => Math.max(0, Math.min(ny - 1, Math.floor((y - y0) / cs))) * nx + Math.max(0, Math.min(nx - 1, Math.floor((x - x0) / cs)));
  const centerOf = c => ({ x: x0 + ((c % nx) + 0.5) * cs, y: y0 + (Math.floor(c / nx) + 0.5) * cs });
  const passable = (x, y) => cost[cellOf(x, y)] !== 0;
  const speedAt = (x, y) => speed[cellOf(x, y)];
  const clearAt = (x, y) => clear[cellOf(x, y)] / 10 * cs;   // metros

  // --- A* ---
  const G = new Int32Array(n), P = new Int32Array(n), seen = new Uint32Array(n), done = new Uint32Array(n);
  let stamp = 0;
  const heap = { f: [], h: [], id: [] };
  const lt = (a, b) => heap.f[a] < heap.f[b] || (heap.f[a] === heap.f[b] && (heap.h[a] < heap.h[b] || (heap.h[a] === heap.h[b] && heap.id[a] < heap.id[b])));
  const swap = (a, b) => { for (const key of ['f', 'h', 'id']) { const t = heap[key][a]; heap[key][a] = heap[key][b]; heap[key][b] = t; } };
  const push = (f, h, id) => {
    heap.f.push(f); heap.h.push(h); heap.id.push(id);
    let i = heap.f.length - 1;
    while (i > 0) { const p = (i - 1) >> 1; if (!lt(i, p)) break; swap(i, p); i = p; }
  };
  const pop = () => {
    const id = heap.id[0], last = heap.f.length - 1;
    swap(0, last); heap.f.pop(); heap.h.pop(); heap.id.pop();
    let i = 0;
    for (;;) {
      const l = 2 * i + 1, r = l + 1; let m = i;
      if (l < heap.f.length && lt(l, m)) m = l;
      if (r < heap.f.length && lt(r, m)) m = r;
      if (m === i) break;
      swap(i, m); i = m;
    }
    return id;
  };
  /** A célula transponível mais perto de `c` (varrimento em anéis, ordem fixa). */
  function snap(c) {
    if (cost[c] !== 0) return c;
    const cx = c % nx, cy = Math.floor(c / nx);
    for (let r = 1; r <= 8; r++) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
      if (Math.max(Math.abs(dx), Math.abs(dy)) !== r) continue;
      const x = cx + dx, y = cy + dy;
      if (x >= 0 && y >= 0 && x < nx && y < ny && cost[y * nx + x] !== 0) return y * nx + x;
    }
    return c;
  }
  const octile = (a, b) => { const dx = Math.abs((a % nx) - (b % nx)), dy = Math.abs(Math.floor(a / nx) - Math.floor(b / nx)); return (10 * Math.max(dx, dy) + 4 * Math.min(dx, dy)) * 8; };
  /** Custo de percorrer uma linha quebrada (amostras a meia célula), ou Infinity se cruza um obstáculo. */
  function polyCost(pts, a = 0, b = pts.length - 1) {
    let total = 0;
    for (let i = a; i < b; i++) {
      const p = pts[i], q = pts[i + 1], len = dist(p, q), m = Math.max(1, Math.ceil(len / (cs * 0.5)));
      for (let s = 0; s < m; s++) {
        const t = (s + 0.5) / m, c = cost[cellOf(p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t)];
        if (c === 0) return Infinity;
        total += c * len / m;
      }
    }
    return total;
  }
  /**
   * Caminho de custo mínimo entre dois pontos para um grupo de `men` homens: lista de pontos {x, y} (o primeiro é a
   * origem, o último o destino) ou null se não há. Os grupos grandes pagam mais para passar rente a obstáculos.
   */
  function findPath(a, b, men = 5) {
    const s = snap(cellOf(a.x, a.y)), t = snap(cellOf(b.x, b.y)), need = Math.round(radius(men) * 10 / cs);
    stamp++;
    heap.f.length = heap.h.length = heap.id.length = 0;
    G[s] = 0; seen[s] = stamp; P[s] = -1; push(octile(s, t), octile(s, t), s);
    let found = false;
    while (heap.f.length) {
      const c = pop();
      if (done[c] === stamp) continue;
      done[c] = stamp;
      if (c === t) { found = true; break; }
      const cx = c % nx, cy = Math.floor(c / nx);
      for (const [dx, dy, step] of DIRS) {
        const x = cx + dx, y = cy + dy;
        if (x < 0 || y < 0 || x >= nx || y >= ny) continue;
        const d = y * nx + x;
        if (cost[d] === 0 || done[d] === stamp) continue;
        if (dx !== 0 && dy !== 0 && (cost[cy * nx + x] === 0 || cost[y * nx + cx] === 0)) continue;   // não corta esquinas
        const squeeze = clear[d] < need ? need - clear[d] : 0;
        const g = G[c] + cost[d] * step + squeeze * 4;
        if (seen[d] === stamp && g >= G[d]) continue;
        seen[d] = stamp; G[d] = g; P[d] = c;
        const h = octile(d, t);
        push(g + h, h, d);
      }
    }
    if (!found) return null;
    const cells = [];
    for (let c = t; c !== -1; c = P[c]) cells.push(c);
    cells.reverse();
    let pts = cells.map(centerOf);
    pts[0] = { x: a.x, y: a.y }; pts[pts.length - 1] = { x: b.x, y: b.y };
    // alisa o caminho: salta pontos desde que a linha reta não custe mais do que o caminho que substitui
    const out = [pts[0]];
    let i = 0;
    while (i < pts.length - 1) {
      let j = pts.length - 1;
      for (; j > i + 1; j--) { const direct = polyCost([pts[i], pts[j]]); if (direct <= polyCost(pts, i, j) * 1.03) break; }
      out.push(pts[j]); i = j;
    }
    return out;
  }

  /**
   * Um passo de movimento do grupo `g` para `to`, à velocidade `speed` (m/s, antes do terreno). Segue o caminho de custo
   * mínimo, abranda no que custa e nos sítios estreitos, não entra em obstáculos nem sobre grupos do mesmo lado
   * (contorna-os; se não há por onde, espera e, passados `stuckTicks`, refaz o caminho e deixa passar). Devolve true
   * quando chegou (à distância `TUNING.arrive`). Atualiza a frente e `g.run` como o movimento reto da simulação.
   */
  function move(battle, g, to, speed, charging = true) {
    const nv = g.nav ??= { goal: null, path: null, i: 1, at: -99, still: 0, pass: 0, side: 0 };
    const d = dist(g, to);
    if (d <= 1e-9) return true;
    // caminho: refaz-se se o destino mudou, ou se não há, e no máximo de `replan` em `replan` passos
    if (d > cs * 1.5) {
      const moved = !nv.goal || dist(nv.goal, to) > cfg.goalMove;
      if (!nv.path || (moved && battle.tick - nv.at >= cfg.replan) || nv.still >= cfg.stuckTicks) {
        nv.path = findPath(g, to, g.men) ?? [{ x: g.x, y: g.y }, { x: to.x, y: to.y }];
        nv.goal = { x: to.x, y: to.y }; nv.i = 1; nv.at = battle.tick;
        if (nv.still >= cfg.stuckTicks) { nv.pass = cfg.passTicks; nv.still = 0; }
      }
    } else { nv.path = [{ x: g.x, y: g.y }, { x: to.x, y: to.y }]; nv.goal = { x: to.x, y: to.y }; nv.i = 1; }
    const path = nv.path;
    nv.path[path.length - 1] = { x: nv.goal.x, y: nv.goal.y };
    while (nv.i < path.length - 1 && dist(g, path[nv.i]) <= cs * 0.6) nv.i++;
    const wp = path[Math.min(nv.i, path.length - 1)], dw = dist(g, wp);
    if (dw <= 1e-9) return dist(g, to) <= TUNING.arrive;
    const dx = (wp.x - g.x) / dw, dy = (wp.y - g.y) / dw;
    // velocidade: terreno (tipo e declive) e passagens estreitas
    let f = speed * speedAt(g.x, g.y);
    const r = radius(g.men), room = clearAt(g.x, g.y);
    if (room < r) f *= Math.max(cfg.squeezeMin, room / r);
    const stepLen = Math.min(f * DT, dw);
    // companheiros do mesmo lado: nunca sobrepor os seus círculos
    const mates = nv.pass > 0 ? [] : battle.groups.filter(o => o !== g && o.side === g.side && o.left === null && o.state === 'ativo');
    const free = (x, y) => {
      if (cost[cellOf(x, y)] === 0) return false;
      if (battle.env.convoy?.blocksGroup(g, x, y)) return false;
      for (const o of mates) {
        const need = r + radius(o.men) + cfg.gap, nowD = dist(g, o), newD = Math.hypot(o.x - x, o.y - y);
        if (newD < need && newD < nowD) return false;   // já sobrepostos: só se pode afastar
      }
      return true;
    };
    if (nv.side === 0) nv.side = (battle.groups.indexOf(g) & 1) ? 1 : -1;
    const order = nv.side > 0 ? TURNS : [TURNS[0], TURNS[2], TURNS[1], TURNS[4], TURNS[3], TURNS[6], TURNS[5]];
    let moved = 0;
    for (const [c, s] of order) {
      const vx = dx * c - dy * s, vy = dx * s + dy * c, x = g.x + vx * stepLen, y = g.y + vy * stepLen;
      if (!free(x, y)) continue;
      g.facing = Math.atan2(vy, vx); g.x = x; g.y = y; moved = stepLen;
      break;
    }
    if (nv.pass > 0) nv.pass--;
    nv.still = moved > 0 ? 0 : nv.still + 1;
    g.run = charging ? g.run + moved : 0;
    return dist(g, to) <= TUNING.arrive;
  }

  return { cell: cs, nx, ny, x0, y0, cost, speed, clear, cellOf, passable, speedAt, clearAt, findPath, polyCost, move, map };
}
