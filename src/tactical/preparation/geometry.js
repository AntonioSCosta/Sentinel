import { dist } from '../combat.js';
import { cartDistance, convoyFootprintTraversable } from '../convoy-traffic.js';
import { lineDist } from '../terrain.js';

export const metres = ({ xDm, yDm }) => ({ x: xDm / 10, y: yDm / 10 });
export const groundPoint = ({ x, y }) => ({ xDm: Math.round(x * 10), yDm: Math.round(y * 10) });

function onMap(field, point, extent = 0) {
  const { w, h } = field.FIELD;
  return point.x >= extent && point.x <= w - extent && point.y >= extent && point.y <= h - extent;
}

// Check every baked nav cell intersecting the circle. The gate approach may
// continue onto the same off-map padding that the tactical simulator uses.
function circleClear(field, at, extent) {
  const { nav, map } = field;
  const { cell, x0, y0, nx, ny } = nav;
  const minX = Math.floor((at.x - extent - x0) / cell), maxX = Math.floor((at.x + extent - x0) / cell);
  const minY = Math.floor((at.y - extent - y0) / cell), maxY = Math.floor((at.y + extent - y0) / cell);
  if (minX < 0 || maxX >= nx || minY < 0 || maxY >= ny) return false;
  for (let i = minX; i <= maxX; i++) for (let j = minY; j <= maxY; j++) {
    const x = x0 + i * cell, y = y0 + j * cell;
    const dx = Math.max(0, x - at.x, at.x - x - cell);
    const dy = Math.max(0, y - at.y, at.y - y - cell);
    if (Math.hypot(dx, dy) > extent) continue;
    const cx = x + cell / 2, cy = y + cell / 2;
    if (!nav.passable(cx, cy) || map.kindNameAt(cx, cy) === 'agua') return false;
  }
  return true;
}

export function fitsOnField(field, point, extent) {
  return onMap(field, point, extent) && circleClear(field, point, extent);
}

export function canReach(field, from, to, men) {
  if (!onMap(field, from) || !onMap(field, to)
    || !field.nav.passable(from.x, from.y) || !field.nav.passable(to.x, to.y)) return false;
  const path = field.nav.findPath(from, to, men);
  return !!path && path.every(point => onMap(field, point)) && Number.isFinite(field.nav.polyCost(path));
}

function samples(from, to, spacing) {
  const steps = Math.max(1, Math.ceil((to - from) / spacing));
  return Array.from({ length: steps + 1 }, (_, i) => from + (to - from) * i / steps);
}

function lineSamples(a, b, spacing) {
  const length = dist(a, b);
  if (!length) return [a];
  return samples(0, length, spacing).map(d => ({
    x: a.x + (b.x - a.x) * d / length, y: a.y + (b.y - a.y) * d / length,
  }));
}

function fitsCartRoute(field, anchor, route) {
  if (!route) return anchor.kind !== 'obstruction';
  const step = field.nav.cell / 2;
  const at = metres(anchor.at), extent = anchor.radiusDm / 10;
  const pocket = anchor.laneEnd ? lineSamples(at, metres(anchor.laneEnd), step) : [at];
  const cartAt = station => ({ ...field.roadAt(station), footprint: route.footprint });
  const roadIsClear = route.stations.every(station => {
    const cart = cartAt(station);
    return pocket.every(point => cartDistance(cart, point) >= extent + step * (anchor.laneEnd ? 2 : 1));
  });
  if (!roadIsClear || anchor.kind !== 'obstruction') return roadIsClear;

  const { fromDm, toDm } = anchor.road;
  const from = fromDm / 10, to = toDm / 10;
  const stationAtAnchor = lineDist(at.x, at.y, field.map.def.road).along;
  return from >= route.start && to <= route.end && from < to
    && from <= stationAtAnchor && stationAtAnchor <= to
    && !route.restricted.some(range => from - route.footprint.rear <= range.to
      && to + route.footprint.front >= range.from)
    && samples(from, to, step).every(station => convoyFootprintTraversable(field, cartAt(station)));
}

export function cartRoute(field, footprint, { start, end, restricted }) {
  return { footprint, start, end, restricted, stations: samples(0, field.roadLen, field.nav.cell / 2) };
}

export function anchorFits(map, anchor, groupExtent) {
  const { field, route } = map;
  const at = metres(anchor.at), extent = anchor.radiusDm / 10;
  if (extent < groupExtent || !field.canPlace(at.x, at.y) || !fitsOnField(field, at, extent)) return false;
  if (!fitsCartRoute(field, anchor, route)) return false;
  if (anchor.kind === 'screen' && !field.startsHidden(at.x, at.y)) return false;
  if (anchor.kind !== 'withdrawalMark') return true;

  const gate = field.exitGates.lusitanos.find(exit => exit.id === anchor.exitId);
  if (!gate) return false;
  const end = metres(anchor.laneEnd), step = field.nav.cell / 2;
  const depth = p => (p.x - gate.x) * gate.nx + (p.y - gate.y) * gate.ny;
  const lateral = p => Math.abs((p.y - gate.y) * gate.nx - (p.x - gate.x) * gate.ny);
  if (depth(at) >= depth(end) || depth(end) >= 0 || lateral(end) + groupExtent > gate.halfWidth) return false;
  const beyond = { x: gate.x + gate.nx * step, y: gate.y + gate.ny * step };
  return lineSamples(at, end, step).every(point => fitsOnField(field, point, extent + step / 2))
    && lineSamples(end, beyond, step).every(point => circleClear(field, point, groupExtent + step / 2));
}

export function anchorsOverlap(a, b) {
  const [lane, other] = b.laneEnd ? [b, a] : [a, b];
  const at = metres(lane.at), point = metres(other.at);
  const distance = lane.laneEnd ? lineDist(point.x, point.y, [at, metres(lane.laneEnd)]).d : dist(at, point);
  return distance < (a.radiusDm + b.radiusDm) / 10;
}
