import { freezeData } from './convoy-scenario.js';

/**
 * Build a JSON frame on the simulation side of the presentation boundary.
 * Visibility is supplied by the battlefield, and omitted IDs are hidden.
 * Pose x/y are ground coordinates in metres, and facing is radians from
 * +x toward +y. A +Y-up client maps ground x/y to world X/Z and aims the
 * asset's local +Z along (cos(facing), 0, sin(facing)).
 * The Stage 2A cart poses are spawn poses until the movement adapter is wired.
 */
export function convoyPresentationFrame(setup, snapshot, {
  cartIds = [], groupIds = [], looseCargoIds = [],
} = {}) {
  const visibleCarts = new Set(cartIds);
  const visibleGroups = new Set(groupIds);
  const visibleLooseCargo = new Set(looseCargoIds);
  const carts = snapshot.carts.filter(cart => visibleCarts.has(cart.id)).map(cart => ({
    id: cart.id, x: cart.x, y: cart.y, facing: cart.facing,
    control: cart.control, immobilised: cart.immobilised, bundles: [],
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
  });
}
