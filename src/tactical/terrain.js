// G1.5 — terreno dos campos táticos: grelha de alturas e de tipos de terreno, pré-calculada a partir da definição de um
// mapa (desenhado à mão hoje; um gerador pode produzir a mesma definição, ou a grelha diretamente). Puro: sem DOM nem
// Three.js. A simulação e a vista leem só a grelha pré-calculada, nunca o ruído, para os resultados não dependerem do
// motor de JavaScript. Os valores por tipo passam para data.js quando a simulação os usar (G1.5a).
// Determinismo entre motores: a pré-calculação usa só operações IEEE exatas (+ − × ÷, sqrt, floor, imul); nada de
// hypot, exp, pow ou trigonometria, cujos últimos bits podem variar de um browser para outro.

/** Tipos de terreno: o que cada um faz na simulação (G1.5a) e como se pinta (vista). */
export const KINDS = {
  prado: { id: 0, cover: 0, conceal: 0, speed: 1, passable: true },
  seco: { id: 1, cover: 0, conceal: 0, speed: 1, passable: true },
  urze: { id: 2, cover: 0, conceal: 0.7, speed: 0.85, passable: true },          // esconde quem se agacha, não protege
  souto: { id: 3, cover: 1, conceal: 1, speed: 0.6, passable: true, rough: true }, // denso: esconde, protege, desfaz a formação
  sobreiral: { id: 4, cover: 0.45, conceal: 0.5, speed: 0.95, passable: true },    // ralo
  granito: { id: 5, cover: 0.8, conceal: 0.6, speed: 0.4, passable: false, blocksLos: true },
  agua: { id: 6, cover: 0, conceal: 0, speed: 0.35, passable: true },
  vau: { id: 7, cover: 0, conceal: 0, speed: 0.6, passable: true },
  estrada: { id: 8, cover: 0, conceal: 0, speed: 1.1, passable: true },
  trilho: { id: 9, cover: 0, conceal: 0.2, speed: 1.15, passable: true },
  socalco: { id: 10, cover: 0.5, conceal: 0.3, speed: 0.75, passable: true },
  clareira: { id: 11, cover: 0, conceal: 0, speed: 1, passable: true },
};
const BY_ID = Object.values(KINDS).sort((a, b) => a.id - b.id);
export const KIND_NAMES = Object.keys(KINDS).sort((a, b) => KINDS[a].id - KINDS[b].id);

// --- ruído determinista (inteiros e polinómios; usado só para pré-calcular) ---
function hash(x, y, s) {
  let h = (Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(s | 0, 1274126177)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177); h ^= h >>> 16;
  return (h >>> 0) / 4294967295;
}
/** Ruído de valor suave em [0, 1], com semente. */
export function noise(x, y, s = 0) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi, u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = hash(xi, yi, s), b = hash(xi + 1, yi, s), c = hash(xi, yi + 1, s), d = hash(xi + 1, yi + 1, s);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
/** Ruído fractal (4 oitavas) em [0, 1]. */
export const fbm = (x, y, s = 0) => (noise(x, y, s) * 0.5 + noise(x * 2.03, y * 2.03, s + 1) * 0.25 + noise(x * 4.1, y * 4.1, s + 2) * 0.125 + noise(x * 8.3, y * 8.3, s + 3) * 0.0625) / 0.9375;
export const smooth = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
/** Comprimento de (x, y) com sqrt (exato em IEEE 754). */
export const len = (x, y) => Math.sqrt(x * x + y * y);
/** Lomba suave ≈ exp(−u²), só com aritmética exata (série de e^{u²} truncada no denominador). */
export const bump = u => { const q = u * u; return 1 / (1 + q + q * q / 2 + q * q * q / 6); };

/** Distância de p ao segmento ab e o parâmetro t ∈ [0, 1] do ponto mais perto. */
function seg(px, py, a, b) {
  const dx = b.x - a.x, dy = b.y - a.y, l2 = dx * dx + dy * dy;
  const t = l2 ? Math.max(0, Math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / l2)) : 0;
  return { d: len(px - a.x - t * dx, py - a.y - t * dy), t };
}
/** Distância a uma linha quebrada e a distância percorrida até ao ponto mais perto. */
export function lineDist(px, py, pts) {
  let best = { d: Infinity, along: 0 }, acc = 0;
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i], s = seg(px, py, a, b), l = len(b.x - a.x, b.y - a.y);
    if (s.d < best.d) best = { d: s.d, along: acc + s.t * l };
    acc += l;
  }
  return best;
}
/** Ponto dentro de um polígono (par-ímpar). */
export function inPoly(px, py, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const a = poly[i], b = poly[j];
    if ((a.y > py) !== (b.y > py) && px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x) inside = !inside;
  }
  return inside;
}
/** Ponto a `along` metros ao longo de uma linha quebrada, com a direção (rad, x→y). */
export function pointAlong(pts, along) {
  let acc = 0;
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i], l = len(b.x - a.x, b.y - a.y);
    if (acc + l >= along || i === pts.length - 1) {
      const t = Math.max(0, Math.min(1, (along - acc) / l));
      return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, facing: Math.atan2(b.y - a.y, b.x - a.x) };   // a direção não entra na grelha
    }
    acc += l;
  }
  return { ...pts[0], facing: 0 };
}
export const lineLength = pts => pts.slice(1).reduce((s, p, i) => s + len(p.x - pts[i].x, p.y - pts[i].y), 0);

/**
 * Pré-calcula um mapa. `def` = { id, w, h, cell, margin, height(x, y) (altura bruta, em metros), regions: [{ kind, poly |
 * line: { pts, width } | circle: { x, y, r }, mask?(x, y) }], road, stream, ... }. As regiões pintam-se por ordem (as
 * últimas ganham). A grelha cobre o campo mais a margem do diorama (`margin`, fora do campo jogável).
 * Devolve o mapa: dimensões, grelhas e as funções de consulta.
 */
export function bakeMap(def) {
  const { w, h, cell = 2, margin = 0 } = def;
  const x0 = -margin, y0 = -margin, nx = Math.ceil((w + 2 * margin) / cell) + 1, ny = Math.ceil((h + 2 * margin) / cell) + 1;
  const height = new Float32Array(nx * ny), kind = new Uint8Array(nx * ny);
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
    const x = x0 + i * cell, y = y0 + j * cell, k = j * nx + i;
    height[k] = def.height(x, y);
    let kd = def.base?.(x, y) ?? 'prado';
    for (const r of def.regions) {
      let hit = false;
      if (r.poly) hit = inPoly(x, y, r.poly);
      else if (r.line) { const s = lineDist(x, y, r.line.pts); hit = s.d <= (r.line.widthAt ? r.line.widthAt(s.along) : r.line.width) / 2; }   // widthAt: variable-width rivers
      else if (r.circle) hit = len(x - r.circle.x, y - r.circle.y) <= r.circle.r;
      if (hit && (!r.mask || r.mask(x, y))) kd = r.kind;
    }
    kind[k] = KINDS[kd].id;
  }
  const idx = (x, y) => {
    const i = Math.max(0, Math.min(nx - 1, Math.round((x - x0) / cell))), j = Math.max(0, Math.min(ny - 1, Math.round((y - y0) / cell)));
    return j * nx + i;
  };
  /** Altura em (x, y), interpolada na grelha. */
  function heightAt(x, y) {
    const fx = Math.max(0, Math.min(nx - 1.001, (x - x0) / cell)), fy = Math.max(0, Math.min(ny - 1.001, (y - y0) / cell));
    const i = Math.floor(fx), j = Math.floor(fy), u = fx - i, v = fy - j, k = j * nx + i;
    return height[k] * (1 - u) * (1 - v) + height[k + 1] * u * (1 - v) + height[k + nx] * (1 - u) * v + height[k + nx + 1] * u * v;
  }
  const kindAt = (x, y) => BY_ID[kind[idx(x, y)]];
  const kindNameAt = (x, y) => KIND_NAMES[kind[idx(x, y)]];
  /** Linha de vista entre dois pontos (olhos a 1,6 m): o relevo e o granito tapam. Amostra a cada célula. */
  function los(a, b, eye = 1.6) {
    const ha = heightAt(a.x, a.y) + eye, hb = heightAt(b.x, b.y) + eye, d = len(b.x - a.x, b.y - a.y), n = Math.ceil(d / cell);
    for (let s = 1; s < n; s++) {
      const t = s / n, x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t;
      const ground = heightAt(x, y) + (kindAt(x, y).blocksLos ? 2.5 : 0);
      if (ground > ha + (hb - ha) * t) return false;
    }
    return true;
  }
  return {
    id: def.id, w, h, cell, margin, x0, y0, nx, ny, grid: { height, kind }, def,
    heightAt, kindAt, kindNameAt, los,
    coverAt: (x, y) => kindAt(x, y).cover, concealAt: (x, y) => kindAt(x, y).conceal,
    /** Ocultação sentida por um grupo (média do centro e de quatro pontos a 1,8 m): sem bordas de uma célula a esconder e a mostrar. */
    concealSmooth: (x, y) => (kindAt(x, y).conceal * 2 + kindAt(x + 1.8, y).conceal + kindAt(x - 1.8, y).conceal + kindAt(x, y + 1.8).conceal + kindAt(x, y - 1.8).conceal) / 6,
    speedAt: (x, y) => kindAt(x, y).speed, passable: (x, y) => kindAt(x, y).passable,
    /** Declive (m/m) em (x, y): a vista usa-o para expor rocha nas encostas fortes. */
    slopeAt(x, y) { const e = cell; return len(heightAt(x + e, y) - heightAt(x - e, y), heightAt(x, y + e) - heightAt(x, y - e)) / (2 * e); },
  };
}
