// G1.5 — mapa «O Vau»: uma coluna romana desce uma garganta de granito, atravessa um ribeiro num vau e sobe para leste
// entre socalcos. A norte, uma crista com penedos e urze; a sul, um souto denso (sudoeste) e um sobreiral ralo (sudeste).
// Desenho em coordenadas normalizadas (0–1), posto em metros para cada escala: a mesma composição em 160 × 110 m e em
// 240 × 180 m (larguras de estrada, ribeiro e taludes ficam em metros). Puro: produz a definição que terrain.js pré-calcula.
import { bakeMap, fbm, noise, smooth, lineDist, lineLength, pointAlong, len, bump } from '../terrain.js';

/** Escalas em teste na etapa 0 (a escolha final decide-se com as capturas). */
export const VAU_SCALES = { 160: { w: 160, h: 110 }, 240: { w: 240, h: 180 } };

const N = {   // desenho normalizado (x para leste, y para sul)
  road: [[-0.08, 0.40], [0.08, 0.42], [0.2, 0.46], [0.33, 0.53], [0.47, 0.56], [0.58, 0.54], [0.7, 0.47], [0.84, 0.41], [1.08, 0.38]],
  stream: [[0.53, -0.1], [0.51, 0.12], [0.46, 0.3], [0.44, 0.44], [0.47, 0.56], [0.53, 0.7], [0.5, 0.86], [0.56, 1.1]],
  souto: [[0.05, 0.62], [0.17, 0.58], [0.3, 0.62], [0.38, 0.72], [0.36, 0.86], [0.27, 0.97], [0.12, 1.02], [0.02, 0.9]],
  sobreiral: [[0.6, 0.64], [0.76, 0.6], [0.95, 0.64], [1.02, 0.84], [0.92, 1.0], [0.7, 1.0], [0.6, 0.84]],
  socalcos: [[0.72, 0.1], [0.92, 0.08], [0.95, 0.27], [0.76, 0.31]],
  trails: [
    [[0.27, 0.78], [0.32, 0.64], [0.36, 0.5], [0.33, 0.37], [0.38, 0.24], [0.47, 0.15], [0.6, 0.12]],
    [[0.82, 0.76], [0.68, 0.66], [0.62, 0.5], [0.56, 0.36], [0.48, 0.3], [0.41, 0.22]],
  ],
  ridge: [[0.02, 0.12], [0.16, 0.1], [0.3, 0.14], [0.42, 0.1], [0.58, 0.16], [0.7, 0.08]],   // crista norte (penedos)
};

/** A definição do mapa em metros para `w` × `h`. */
export function vauDef({ w, h }) {
  const P = ([x, y]) => ({ x: x * w, y: y * h });
  const road = N.road.map(P), stream = N.stream.map(P), ridge = N.ridge.map(P);
  const trails = N.trails.map(t => t.map(P));
  const ford = crossing(road, stream);
  const margin = Math.round(Math.max(w, h) * 0.4);

  // relevo bruto: vale ao longo do ribeiro, crista a norte, maciço da garganta a oeste, colinas a sul, ruído
  const raw = (x, y) => {
    const nx = x / w, ny = y / h, ds = lineDist(x, y, stream).d;
    // relevo exagerado de propósito (diorama): lê-se de cima e dá alturas que contam
    let z = 1.5 + 15 * smooth(4, Math.max(w, h) * 0.42, ds);
    z += 19 * bump((ny - 0.11) / 0.15) * smooth(1.0, 0.62, nx);
    z += 15 * smooth(0.3, 0.04, nx) * smooth(0.95, 0.55, ny);
    z += 9 * bump((ny - 1.0) / 0.18);
    z += (fbm(x / 36, y / 36, 11) - 0.5) * 7 + (noise(x / 8, y / 8, 12) - 0.5) * 0.8;
    const out = len(Math.max(0, -x, x - w), Math.max(0, -y, y - h));   // fora do campo: encostas do diorama
    if (out > 0) z += out * 0.26 * (1 + out * 0.0105) + fbm(x / 20, y / 20, 13) * out * 0.08;
    return z;
  };
  // perfis: o ribeiro desce sempre para sul; a estrada é o relevo alisado, rente à água no vau
  const streamProf = profile(stream, raw, 30, true);
  const fordAt = lineDist(ford.x, ford.y, road).along, fordZ = streamProf.at(lineDist(ford.x, ford.y, stream).along) + 0.35;
  const roadProf = profile(road, raw, 24, false, { at: fordAt, z: fordZ, span: 26 });
  const terr = N.socalcos.map(P);

  const height = (x, y) => {
    let z = raw(x, y);
    const s = lineDist(x, y, stream), r = lineDist(x, y, road);
    // margens do ribeiro: a água corre num leito abaixo das margens; no vau o leito é raso
    const bank = streamProf.at(s.along), nearFord = smooth(18, 8, len(x - ford.x, y - ford.y));
    const bed = bank - (1.1 - 0.8 * nearFord) * (1 - smooth(1.2, 3.2, s.d));
    const sides = bank + 2.2 * smooth(2.6, 11, s.d);
    z = z * smooth(7, 16, s.d) + Math.min(z, Math.max(bed, s.d < 4 ? bed : sides)) * (1 - smooth(7, 16, s.d));
    // estrada: o leito alisado; na garganta os taludes ficam altos e a pique (estrada encaixada)
    const t = 1 - smooth(2.6, 7.5, r.d);
    z = z + (roadProf.at(r.along) - z) * t;
    // socalcos: degraus de 1,3 m na encosta nordeste
    if (inside(x, y, terr)) { const step = 1.3, q = Math.floor(z / step) * step; z = q + smooth(0.75, 1, (z - q) / step) * step; }
    return z;
  };

  const tors = ridge.flatMap((p, i) => [{ x: p.x + (i % 2 ? 3 : -2), y: p.y + (i % 3) * 2, r: 4 + (i % 3) }]);
  const gorgeEnd = 0.24 * w;
  const regions = [
    { kind: 'souto', poly: N.souto.map(P), mask: (x, y) => fbm(x / 16, y / 16, 21) > 0.33 },
    { kind: 'sobreiral', poly: N.sobreiral.map(P) },
    { kind: 'socalco', poly: terr },
    { kind: 'clareira', circle: { x: ford.x, y: ford.y, r: 15 } },
    ...tors.map(t => ({ kind: 'granito', circle: t })),
    // taludes de granito da garganta, dos dois lados da estrada
    ...[-1, 1].map(side => ({ kind: 'granito', line: { pts: offsetLine(road.filter(p => p.x < gorgeEnd + 10), side * 8.5), width: 5 }, mask: (x, y) => x < gorgeEnd && fbm(x / 7, y / 7, 31) > 0.3 })),
    ...trails.map(pts => ({ kind: 'trilho', line: { pts, width: 1.6 } })),
    { kind: 'estrada', line: { pts: road, width: 5 } },
    { kind: 'agua', line: { pts: stream, width: 5 } },
    { kind: 'vau', circle: { x: ford.x, y: ford.y, r: 7.5 } },
  ];
  // fundo: prado, urze nas encostas altas, erva seca aos retalhos
  const base = (x, y) => {
    const z = raw(x, y), heath = fbm(x / 22, y / 22, 41), dry = fbm(x / 30, y / 30, 42);
    if (z > 7 && heath > 0.5) return 'urze';
    if (dry > 0.58) return 'seco';
    return 'prado';
  };
  return {
    id: 'vau', w, h, cell: 1, margin, height, regions, base,
    road, stream, ford, trails, ridge, tors, terraces: terr, gorgeEnd,
    roadLength: lineLength(road), streamProf, roadAt: along => pointAlong(road, along), fordAlong: fordAt,
  };
}

/** O mapa pré-calculado para uma escala ('160' ou '240'). */
export const makeVau = scale => bakeMap(vauDef(VAU_SCALES[scale]));

/** Perfil de altura alisado ao longo de uma linha (média móvel de `win` metros); `down`: nunca sobe ao avançar. */
function profile(pts, raw, win, down, pin) {
  const len = lineLength(pts), step = 2, n = Math.ceil(len / step) + 1, z = [];
  for (let i = 0; i < n; i++) { const p = pointAlong(pts, i * step); z.push(raw(p.x, p.y)); }
  const half = Math.round(win / step / 2), sm = z.map((_, i) => { let s = 0, c = 0; for (let k = Math.max(0, i - half); k <= Math.min(n - 1, i + half); k++) { s += z[k]; c++; } return s / c; });
  if (down) for (let i = 1; i < n; i++) sm[i] = Math.min(sm[i], sm[i - 1] - 0.02);
  if (pin) for (let i = 0; i < n; i++) { const d = Math.abs(i * step - pin.at); if (d < pin.span) sm[i] += (pin.z - sm[i]) * smooth(pin.span, pin.span * 0.35, d); }
  return { at: a => { const f = Math.max(0, Math.min(n - 1.001, a / step)), i = Math.floor(f), u = f - i; return sm[i] * (1 - u) + sm[i + 1] * u; } };
}
function crossing(a, b) {   // primeiro cruzamento entre duas linhas quebradas
  for (let i = 1; i < a.length; i++) for (let j = 1; j < b.length; j++) {
    const p = a[i - 1], r = { x: a[i].x - p.x, y: a[i].y - p.y }, q = b[j - 1], s = { x: b[j].x - q.x, y: b[j].y - q.y };
    const den = r.x * s.y - r.y * s.x; if (!den) continue;
    const t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / den, u = ((q.x - p.x) * r.y - (q.y - p.y) * r.x) / den;
    if (t >= 0 && t <= 1 && u >= 0 && u <= 1) return { x: p.x + t * r.x, y: p.y + t * r.y };
  }
  return { ...a[Math.floor(a.length / 2)] };
}
function offsetLine(pts, off) {
  return pts.map((p, i) => { const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)], l = len(b.x - a.x, b.y - a.y) || 1; return { x: p.x - (b.y - a.y) / l * off, y: p.y + (b.x - a.x) / l * off }; });
}
function inside(x, y, poly) {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) if ((poly[i].y > y) !== (poly[j].y > y) && x < (poly[j].x - poly[i].x) * (y - poly[i].y) / (poly[j].y - poly[i].y) + poly[i].x) c = !c;
  return c;
}
