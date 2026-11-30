import { radius } from './combat.js';
import { CARGO, DT } from './data.js';

export const activeGroup = group => group.left === null && group.state === 'ativo';

export function cartPoint(cart, along, lateral = 0) {
  const ux = Math.cos(cart.facing), uy = Math.sin(cart.facing);
  return { x: cart.x + along * ux - lateral * uy, y: cart.y + along * uy + lateral * ux };
}

export function cartDistance(cart, point) {
  const ux = Math.cos(cart.facing), uy = Math.sin(cart.facing);
  const dx = point.x - cart.x, dy = point.y - cart.y;
  const longitudinal = dx * ux + dy * uy;
  const lateral = Math.abs(dy * ux - dx * uy);
  const { front, rear, width } = cart.footprint;
  return Math.hypot(Math.max(0, -rear - longitudinal, longitudinal - front), Math.max(0, lateral - width / 2));
}

const corners = cart => [-cart.footprint.rear, cart.footprint.front].flatMap(
  along => [-cart.footprint.width / 2, cart.footprint.width / 2].map(lateral => cartPoint(cart, along, lateral)),
);

export function crossedDeliveryGate(previous, next, gate) {
  const depth = p => (p.x - gate.x) * gate.nx + (p.y - gate.y) * gate.ny;
  if (depth(next) <= depth(previous)) return false;
  const footprint = corners(next);
  return corners(previous).some(p => depth(p) < 0)
    && footprint.every(p => depth(p) >= 0
      && Math.abs((p.y - gate.y) * gate.nx - (p.x - gate.x) * gate.ny) <= gate.halfWidth);
}

export function cartBlocksGroup(carts, group, x, y) {
  const next = { x, y }, extent = radius(group.men);
  return carts.some(cart => !cart.delivered && cartDistance(cart, next) < extent
    && cartDistance(cart, next) <= cartDistance(cart, group));
}

export function convoyFootprintTraversable(field, cart) {
  const { rear, front, width } = cart.footprint;
  // Sample the whole envelope, including the team ahead of the axle.
  for (const along of [-rear, 0, front / 2, front]) {
    for (const lateral of [-width / 2, 0, width / 2]) {
      const p = cartPoint(cart, along, lateral);
      if (!field.nav.passable(p.x, p.y) || field.map.kindNameAt(p.x, p.y) === 'agua') return false;
    }
  }
  return true;
}

/**
 * Advance cart poses in march order. The convoy reducer owns the returned
 * poses and delivery transitions. Neither road geometry nor occupancy depend on a client.
 */
export function moveConvoyTraffic(field, gate, carts, groups, held, adjustMove) {
  const next = [];
  let leader = null;
  const living = groups.filter(activeGroup).map(group => ({ group, extent: radius(group.men) }));
  for (const cart of carts) {
    if (cart.delivered) { next.push(cart); continue; }
    const stopped = cart.control !== 'roman' || cart.immobilised || held.has(cart.id);
    const stride = CARGO.cartSpeed * field.nav.speedAt(cart.x, cart.y) * DT;
    const limit = leader ? leader.station - leader.footprint.rear - cart.footprint.front - 1 : field.roadLen + 24;
    const permitted = Math.max(cart.station, Math.min(cart.station + stride, limit));
    let pose = { ...cart, moving: false };
    if (!stopped && permitted > cart.station) {
      const adjustment = adjustMove?.(cart, permitted);
      const station = adjustment?.station ?? permitted;
      const candidate = { ...cart, ...field.roadAt(station), station, moving: true };
      if (station > cart.station && convoyFootprintTraversable(field, candidate) && !living.some(({ group, extent }) => cartDistance(candidate, group) < extent
        && cartDistance(candidate, group) <= cartDistance(cart, group))) {
        pose = { ...candidate, distanceTravelled: (cart.distanceTravelled ?? 0) + station - cart.station,
          delivered: crossedDeliveryGate(cart, candidate, gate) };
        adjustment?.moved();
      }
    }
    if (!pose.delivered) leader = pose;
    next.push(pose);
  }
  return next;
}
