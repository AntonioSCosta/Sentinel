import { dist, radius } from '../combat.js';
import { createConvoy } from '../convoy.js';
import { convoyPresentationFrame } from '../convoy-presentation.js';
import { activeGroup, cartBlocksGroup, cartDistance, cartPoint, moveConvoyTraffic } from '../convoy-traffic.js';
import { command, groupOf, reveal } from '../sim.js';
import { sees } from '../vision.js';

const workReach = 1.35;
const guardReach = 6;
const escortReach = 14;
const playerActions = ['immobilise', 'pickup', 'destroy'];
const byDistance = (origin, entries) => [...entries].sort(
  (a, b) => dist(origin, a) - dist(origin, b) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0),
);

export function createVauConvoy(setup, field, preparation) {
  const convoy = createConvoy(setup, {
    moveTraffic: (carts, groups, held) => moveConvoyTraffic(field, setup.exits.delivery, carts, groups, held, preparation?.cartMove),
  });
  const pending = new Map(), immediate = [];
  let snapshot = convoy.snapshot(), frame = null;

  function resolve(target) {
    if (target?.kind === 'cart') {
      const cart = snapshot.carts.find(c => c.id === target.id && !c.delivered);
      return cart && { point: cart, cart };
    }
    if (target?.kind !== 'cargo') return null;
    const bundle = snapshot.cargo.find(c => c.id === target.id);
    if (bundle?.state.kind === 'dropped') return { point: bundle.state.position, bundle };
    if (bundle?.state.kind !== 'onCart') return null;
    const cart = snapshot.carts.find(c => c.id === bundle.state.cartId && !c.delivered);
    return cart && { point: cart, cart, bundle };
  }

  const visibleTo = (battle, side, point) => battle.groups.some(group => group.side === side && sees(battle, group, point));
  const workDistance = (group, target) => {
    if (!target.cart) return dist(group, target.point);
    const cart = target.cart;
    // Cargo is reached at the bed, rather than from across the oxen or drawbar.
    return cartDistance({ ...cart, footprint: { ...cart.footprint, front: 0.7 } }, group);
  };
  const inReach = (battle, group, target) => workDistance(group, target) <= workReach + radius(group.men)
    && battle.env.los(group, target.point);
  function canInteract(battle, group, ref, kind) {
    const target = resolve(ref);
    if (!target || !inReach(battle, group, target)) return false;
    if (kind === 'immobilise') return true;
    return !battle.groups.some(guard => guard.side !== group.side && activeGroup(guard) && !guard.engaged
      && workDistance(guard, target) <= guardReach && sees(battle, guard, group));
  }

  function visibleFrame(battle) {
    if (battle.over) return convoyPresentationFrame(setup, snapshot);
    if (frame?.tick === snapshot.tick) return frame;
    const own = battle.groups.filter(g => g.side === 'lusitanos' && activeGroup(g));
    const visible = point => own.some(group => sees(battle, group, point));
    frame = convoyPresentationFrame(setup, snapshot, {
      cartIds: snapshot.carts.filter(c => !c.delivered && visible(c)).map(c => c.id),
      groupIds: own.map(g => g.id),
      looseCargoIds: snapshot.cargo.filter(c => c.state.kind === 'dropped' && visible(c.state.position)).map(c => c.id),
    });
    return frame;
  }

  function give(battle, cmd) {
    const actor = groupOf(battle, cmd.group);
    if (!actor || actor.side !== 'lusitanos' || !activeGroup(actor) || battle.over) return { ok: false, why: 'grupo' };
    if (cmd.kind === 'drop') {
      if (convoy.speedMultiplier(actor.id) === 1) return { ok: false, why: 'carga' };
      cancel(actor.id);
      immediate.push({ actorId: actor.id, kind: 'drop' });
      battle.log.push({ t: battle.t, side: actor.side, ...cmd });
      return { ok: true };
    }
    const target = resolve(cmd.target);
    const valid = cmd.kind === 'immobilise' ? actor.role === 'guerreiro' && target?.cart && !target.bundle && !target.cart.immobilised
      : playerActions.includes(cmd.kind) && target?.bundle && (cmd.kind !== 'pickup' || convoy.speedMultiplier(actor.id) === 1);
    if (!valid || !visibleTo(battle, actor.side, target.point)) return { ok: false, why: 'alvo' };
    const previous = pending.get(actor.id);
    if (previous?.kind === cmd.kind && previous.target.id === cmd.target.id) return { ok: true };
    cancel(actor.id);
    pending.set(actor.id, { actorId: actor.id, kind: cmd.kind, target: { ...cmd.target } });
    battle.log.push({ t: battle.t, side: actor.side, ...cmd });
    return { ok: true };
  }

  function cancel(id) {
    if (pending.delete(id) || snapshot.actions.some(action => action.actorId === id)) immediate.push({ actorId: id, kind: 'cancel' });
  }

  function approach(battle, actor, target, order) {
    if (actor.engaged || (battle.tick % 5 !== 0 && order.approach)) return;
    const cart = target.cart;
    const points = cart ? [-1, 1].flatMap(side => [0, -0.85].map(offset => (
      cartPoint(cart, offset, side * (cart.footprint.width / 2 + radius(actor.men) + 0.35))
    ))) : [target.point];
    const destination = byDistance(actor, points).find(p => field.nav.passable(p.x, p.y)
      && !cartBlocksGroup(snapshot.carts, actor, p.x, p.y));
    if (!destination || (actor.order.type === 'mover' && order.approach && dist(order.approach, destination) < 1)) return;
    command(battle, actor.side, { type: 'mover', group: actor.id, path: [destination], pace: actor.hidden ? 'furtivo' : 'corrida' });
    order.approach = destination;
  }

  function recoveryOf(battle, guard) {
    const candidates = [
      ...snapshot.carts.filter(c => !c.delivered && c.control === 'abandoned' && dist(guard, c) <= escortReach)
        .map(c => ({ ...c, kind: 'secureCart', target: { kind: 'cart', id: c.id } })),
      ...snapshot.cargo.filter(c => c.state.kind === 'dropped' && dist(guard, c.state.position) <= escortReach)
        .map(c => ({ id: c.id, ...c.state.position, kind: 'recover', target: { kind: 'cargo', id: c.id } })),
    ];
    return byDistance(guard, candidates).find(c => visibleTo(battle, guard.side, c));
  }

  function guardOrder(battle, guard, seen) {
    if (guard.tag === 'batedor') return null;
    const cart = snapshot.carts.find(c => !c.delivered && c.escortIds.includes(guard.id) && dist(c, guard) <= escortReach);
    const threat = cart && byDistance(cart, seen).find(enemy => cartDistance(cart, enemy) <= guardReach);
    if (threat) {
      cancel(guard.id);
      return { type: 'atacar', target: threat.id, intent: 'support' };
    }
    const recovery = recoveryOf(battle, guard);
    if (!recovery) return null;
    if (!pending.has(guard.id)) pending.set(guard.id, { actorId: guard.id, kind: recovery.kind, target: recovery.target });
    return { type: 'manter', intent: 'recover' };
  }

  function afterCombat(battle, orderlyExits) {
    const commands = immediate.splice(0);
    const replacing = new Set(commands.filter(c => c.kind === 'cancel').map(c => c.actorId));
    const active = new Set(snapshot.actions.map(action => action.actorId));
    for (const [id, order] of pending) {
      const actor = groupOf(battle, id), target = resolve(order.target);
      if (!activeGroup(actor) || !target) { pending.delete(id); continue; }
      if (active.has(id) && !replacing.has(id)) continue;
      if (!visibleTo(battle, actor.side, target.point)) { pending.delete(id); continue; }
      if (!inReach(battle, actor, target)) { approach(battle, actor, target, order); continue; }
      if (actor.engaged || !canInteract(battle, actor, order.target, order.kind)) continue;
      if (actor.hidden) reveal(battle, actor.id);
      if (actor.order.type !== 'manter') command(battle, actor.side, { type: 'manter', group: id });
      commands.push(order);
    }
    const romans = battle.groups.filter(g => g.side === 'romanos' && activeGroup(g));
    const abandonedCartIds = snapshot.carts.filter(cart => !cart.delivered
      && !romans.some(group => cart.escortIds.includes(group.id) || dist(group, cart) <= escortReach)).map(c => c.id);
    const events = convoy.applyTick({
      tick: battle.tick, groups: battle.groups, commands, orderlyExits, abandonedCartIds,
      canInteract: (group, ref, kind) => canInteract(battle, group, ref, kind),
    });
    snapshot = convoy.snapshot();
    const survivingActions = new Set(snapshot.actions.map(action => action.actorId));
    for (const event of events) {
      if (event.type === 'interactionCompleted' || (event.type === 'interactionCancelled'
        && !replacing.has(event.actorId) && !survivingActions.has(event.actorId))) pending.delete(event.actorId);
    }
    return events;
  }

  return {
    result: convoy.result, speedMultiplier: convoy.speedMultiplier,
    blocksGroup: (g, x, y) => cartBlocksGroup(snapshot.carts, g, x, y),
    afterCombat, give, cancel, guardOrder, presentation: visibleFrame, snapshot: () => snapshot,
  };
}
