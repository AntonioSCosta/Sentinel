// G1.5a — o campo «O Vau» como campo jogável: o mapa (terreno pré-calculado, uma só definição para a simulação e para a
// vista), a navegação, as saídas, a zona de colocação, o bando por omissão e a coluna romana de cada semente.
// Puro (sem DOM nem Three.js) e determinista. O campo M1.2 (`proto/field.js`) não muda: este é um campo novo.
import { makeRng } from '../../campaign/rng.js';
import { makeVau } from './vau.js';
import { makeNav } from '../nav.js';
import { lineDist, pointAlong, lineLength, len } from '../terrain.js';
import { VISION } from '../data.js';

/** Quantas colunas há (por semente): a ordem de marcha e a neblina variam; o desenho do vale não. */
export const VAU_VARIANTS = 3;
export const vauVariant = seed => makeRng(((seed | 0) ^ 0xa17) >>> 0 || 1).int(0, VAU_VARIANTS - 1);

let cached = null;
/** O campo do Vau (calculado uma vez). */
export function vauField() {
  if (cached) return cached;
  const map = makeVau('240'), nav = makeNav(map), d = map.def, W = map.w, H = map.h;
  const roadLen = lineLength(d.road);
  /** Ponto da estrada a `a` metros do início, com prolongamento em linha reta antes do início e depois do fim. */
  const roadAt = a => {
    if (a < 0) { const p = pointAlong(d.road, 0); return { x: p.x + Math.cos(p.facing) * a, y: p.y + Math.sin(p.facing) * a, facing: p.facing }; }
    if (a > roadLen) { const p = pointAlong(d.road, roadLen); return { x: p.x + Math.cos(p.facing) * (a - roadLen), y: p.y + Math.sin(p.facing) * (a - roadLen), facing: p.facing }; }
    return pointAlong(d.road, a);
  };
  const exits = {
    romanos: [{ x: -14, y: d.road[0].y }, { x: W + 14, y: d.road[d.road.length - 1].y }],
    lusitanos: [{ x: 0.2 * W, y: H + 10 }, { x: 0.65 * W, y: H + 10 }, { x: 0.55 * W, y: -10 }, { x: 0.9 * W, y: -10 }],
  };
  const roadGate = (id, point, station, direction) => {
    const end = roadAt(station);
    const x = Math.cos(end.facing), y = Math.sin(end.facing);
    const centre = roadAt(station + (point.x - end.x) / x);
    return { id, x: centre.x, y: centre.y, nx: direction * x, ny: direction * y, halfWidth: 2 };
  };
  const exitGates = {
    romanos: [roadGate('roman-west', exits.romanos[0], 0, -1), roadGate('roman-east', exits.romanos[1], roadLen, 1)],
    lusitanos: exits.lusitanos.map((point, i) => ({
      id: `band-${i + 1}`, ...point, nx: 0, ny: point.y > H ? 1 : -1, halfWidth: 2,
    })),
  };
  const tuning = { minX: 0.14 * W, maxX: 0.97 * W, margin: 5, roadClear: 7 };
  const canPlace = (x, y) => {
    if (x < tuning.minX || x > tuning.maxX || y < tuning.margin || y > H - tuning.margin) return false;
    if (!nav.passable(x, y)) return false;
    const kind = map.kindNameAt(x, y);
    if (kind === 'agua' || kind === 'vau' || kind === 'estrada') return false;
    return lineDist(x, y, d.road).d >= tuning.roadClear && nav.clearAt(x, y) >= 2;
  };
  const nearestPlaceable = (x, y) => {
    if (canPlace(x, y)) return { x, y };
    for (let r = 2; r <= 80; r += 2) {
      let best = null;
      for (let k = 0; k < 32; k++) {
        const a = k / 32 * 6.283185307179586, px = x + r * Math.cos(a), py = y + r * Math.sin(a);   // só a vista usa isto: não entra na simulação
        if (canPlace(px, py) && (!best || len(px - x, py - y) < best.d)) best = { x: Math.round(px * 10) / 10, y: Math.round(py * 10) / 10, d: len(px - x, py - y) };
      }
      if (best) return { x: best.x, y: best.y };
    }
    return { x: Math.max(tuning.minX, Math.min(tuning.maxX, x)), y: Math.max(tuning.margin, Math.min(H - tuning.margin, y)) };
  };
  const concealAt = map.concealSmooth, startsHidden = (x, y) => concealAt(x, y) > 0.5;

  // o bando por omissão: sete grupos de cinco em sítios com cobertura (a urze da encosta, o souto, os socalcos, a crista)
  const ford = d.ford, at = a => roadAt(a);
  const spots = [
    ['lobos', 'guerreiro', ford.x + 20, ford.y - 60], ['javalis', 'guerreiro', ford.x - 12, ford.y + 26], ['corvos', 'guerreiro', ford.x - 34, ford.y + 28],
    ['ursos', 'guerreiro', at(d.fordAlong - 34).x - 4, at(d.fordAlong - 34).y + 22], ['linces', 'guerreiro', at(d.fordAlong - 52).x + 2, at(d.fordAlong - 52).y + 24],
    ['fundeiros', 'fundeiro', d.ridge[3].x, d.ridge[3].y + 16], ['aguias', 'fundeiro', d.terraces[2].x - 8, d.terraces[2].y + 6],
  ];
  /** O sítio com cobertura (ocultação ≥ `min`) mais perto de (x, y), onde se pode colocar um grupo. */
  /** Um batedor vê o que tem esta ocultação a tanto (m): o alcance de quem vigia a estrada. */
  const scoutSees = c => Math.max(VISION.floor, VISION.range * VISION.scout * (1 - VISION.conceal * c));
  const coverSpot = (x, y, min = 0.6, safe = false) => {
    for (let r = 0; r <= 80; r += 2) {
      let best = null;
      for (let k = 0; k < (r ? 32 : 1); k++) {
        const a = k / 32 * 6.283185307179586, px = x + r * Math.cos(a), py = y + r * Math.sin(a);
        if (canPlace(px, py) && concealAt(px, py) >= min && (!safe || lineDist(px, py, d.road).d >= 1.15 * scoutSees(concealAt(px, py))) && (!best || len(px - x, py - y) < best.d)) best = { x: Math.round(px * 10) / 10, y: Math.round(py * 10) / 10, d: len(px - x, py - y) };
      }
      if (best) return best;
    }
    return nearestPlaceable(x, y);
  };
  const defaultBand = () => spots.map(([id, role, x, y]) => { const p = coverSpot(x, y, 0.6, true); return { id, role, men: 5, x: p.x, y: p.y }; });

  /** Caminho de marcha da coluna a partir de `x`: os pontos da estrada ainda à frente e o fim, fora do campo. */
  const roadAhead = (x, stopAtGate = false) => {
    const gateX = exitGates.romanos[1].x;
    const pts = d.road.filter(p => p.x > x + 1 && (!stopAtGate || p.x < gateX));
    pts.push(roadAt(roadLen + 24));
    return pts.map(p => ({ x: p.x, y: p.y }));
  };

  /**
   * A coluna romana desta semente: grupos em marcha pela estrada, de leste (batedores) a oeste (retaguarda). Cada
   * variante muda a ordem de marcha e a neblina (alcance de visão). `along`: metros ao longo da estrada.
   */
  const COLUMNS = [
    [['exploradores', 'velite', 3, 54, 'batedor'], ['batedores', 'velite', 3, 38, 'batedor'], ['vanguarda', 'legionario', 8, 14], ['hastados', 'legionario', 8, -3],
      ['velites', 'velite', 6, -20], ['escolta1', 'legionario', 8, -38], ['escolta2', 'legionario', 8, -56], ['escolta3', 'legionario', 8, -74], ['velites2', 'velite', 6, -90], ['retaguarda', 'legionario', 8, -106]],
    [['exploradores', 'velite', 3, 62, 'batedor'], ['batedores', 'velite', 3, 46, 'batedor'], ['velites', 'velite', 6, 26], ['vanguarda', 'legionario', 8, 8], ['hastados', 'legionario', 8, -9],
      ['escolta1', 'legionario', 8, -26], ['escolta2', 'legionario', 8, -43], ['velites2', 'velite', 6, -60], ['escolta3', 'legionario', 8, -76], ['retaguarda', 'legionario', 8, -94]],
    [['exploradores', 'velite', 3, 48, 'batedor'], ['batedores', 'velite', 3, 34, 'batedor'], ['vanguarda', 'legionario', 8, 12], ['hastados', 'legionario', 8, -2],
      ['velites', 'velite', 6, -16], ['escolta1', 'legionario', 8, -30], ['escolta2', 'legionario', 8, -44], ['escolta3', 'legionario', 8, -58], ['velites2', 'velite', 6, -72], ['retaguarda', 'legionario', 8, -86]],
  ];
  const mistOf = variant => (variant === 2 ? 0.7 : 1);
  const column = (seed, stopAtGate = false) => COLUMNS[vauVariant(seed)].map(([id, role, men, along, tag]) => {
    const p = roadAt(along);
    return { id, role, men, x: p.x, y: p.y, facing: p.facing, ...(tag ? { tag } : {}),
      order: { type: 'mover', path: roadAhead(p.x, stopAtGate), pace: 'marcha', leave: true, exitId: 'roman-east' } };
  });

  cached = { id: 'vau', FIELD: { w: W, h: H }, EXITS: exits, exitGates, map, nav, roadAt, roadLen, roadAhead, canPlace, nearestPlaceable, coverSpot, startsHidden, defaultBand, column, mistOf,
    tuning, coverAt: map.coverAt, concealAt, los: map.los, ford, fordAlong: d.fordAlong, groupIds: { band: spots.map(s => s[0]) } };
  return cached;
}
