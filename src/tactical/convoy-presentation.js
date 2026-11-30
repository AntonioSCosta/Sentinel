import { freezeData } from './convoy-scenario.js';

/**
 * Build a JSON frame on the simulation side of the presentation boundary.
 * Visibility is supplied by the battlefield, and omitted IDs are hidden.
 * Pose x/y are ground coordinates in metres, and facing is radians from
 * +x toward +y. A +Y-up client maps ground x/y to world X/Z and aims the
 * asset's local +Z along (cos(facing), 0, sin(facing)).
 */
export function convoyPresentationFrame(setup, snapshot, {
  cartIds = [], groupIds = [], looseCargoIds = [],
} = {}) {
  const visibleCarts = new Set(cartIds);
  const visibleGroups = new Set(groupIds);
  const visibleLooseCargo = new Set(looseCargoIds);
  const carts = snapshot.carts.filter(cart => !cart.delivered && visibleCarts.has(cart.id)).map(cart => ({
    id: cart.id, x: cart.x, y: cart.y, facing: cart.facing,
    control: cart.control, immobilised: cart.immobilised,
    moving: cart.moving ?? false, distanceTravelled: cart.distanceTravelled ?? 0, bundles: [],
  }));
  const byCartId = new Map(carts.map(cart => [cart.id, cart]));
  const looseCargo = [];
  const carriedCargo = [];
  for (const { id, type, quantity, state } of snapshot.cargo) {
    const bundle = { id, type, quantity };
    if (state.kind === 'onCart') {
      byCartId.get(state.cartId)?.bundles.push(bundle);
    } else if (state.kind === 'dropped' && visibleLooseCargo.has(id)) {
      const { x, y } = state.position;
      looseCargo.push({ ...bundle, x, y });
    } else if (state.kind === 'carried' && visibleGroups.has(state.groupId)) {
      carriedCargo.push({ ...bundle, groupId: state.groupId });
    }
  }
  return freezeData({
    version: 1,
    encounterId: setup.encounterId,
    tick: snapshot.tick,
    assets: { ...setup.presentationAssets },
    carts, looseCargo, carriedCargo,
    actions: snapshot.actions.filter(action => visibleGroups.has(action.actorId)
      && (action.target.kind === 'cart' ? visibleCarts.has(action.target.id)
        : visibleLooseCargo.has(action.target.id) || carts.some(cart => cart.bundles.some(bundle => bundle.id === action.target.id))))
      .map(({ actorId, kind, target, ticks }) => ({ actorId, kind, target: { ...target }, ticks, total: setup.tuning.timing[kind] })),
  });
}
