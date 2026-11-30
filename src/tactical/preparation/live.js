import { dist, inContact } from '../combat.js';
import { activeGroup } from '../convoy-traffic.js';
import { freezeData } from '../convoy-scenario.js';
import { groupOf } from '../sim.js';
import { lineDist } from '../terrain.js';
import { sees } from '../vision.js';
import { metres } from './geometry.js';
import { validatePreparationOrder } from './plan.js';

const exists = group => !!group && activeGroup(group);
const terminal = state => state === 'spent' || state === 'cleared';
const own = g => g.side === 'lusitanos';
const contact = (battle, group) => group.engaged
  || battle.groups.some(other => !own(other) && activeGroup(other) && inContact(group, other));

export function createLivePreparation(plan, anchors, tuning) {
  if (plan.items.some(item => item.kind !== 'obstruction' && item.kind !== 'withdrawalMark')) {
    throw new Error('unsupportedPreparation');
  }
  const items = plan.items.map(item => {
    const anchor = anchors.find(a => a.id === item.anchorId);
    return { ...item, anchor, at: metres(anchor.at), extent: anchor.radiusDm / 10,
      tuning: tuning.tools[item.kind].effect, state: 'ready', known: 'ready', reason: null };
  });
  const road = items.find(item => item.kind === 'obstruction');
  const withdrawal = items.find(item => item.kind === 'withdrawalMark');
  const changes = [];
  let tick = 0, cachedFrame;

  function remember(item, state, reason, atTick = tick) {
    if (item.known === state && item.reason === reason) return;
    item.known = state;
    item.reason = reason;
    changes.push({ tick: atTick, id: item.id, state, ...(reason && { reason }) });
    cachedFrame = null;
  }

  function inLane(group) {
    return lineDist(group.x, group.y, [withdrawal.at, metres(withdrawal.anchor.laneEnd)]).d <= withdrawal.extent;
  }

  function finishWithdrawal() {
    withdrawal.state = 'spent';
    remember(withdrawal, 'spent', 'withdrawalEnded');
  }

  function beforeTick(battle) {
    tick = battle.tick + 1;
    cachedFrame = null;
    if (road && (road.state === 'armed' || road.state === 'active') && tick > road.until) road.state = 'spent';
    if (withdrawal?.state === 'active') {
      const group = groupOf(battle, withdrawal.groupId);
      if (!exists(group) || group.order.type !== 'retirar' || !inLane(group) || tick > withdrawal.until) finishWithdrawal();
    }
  }

  function give(battle, order) {
    const check = validatePreparationOrder(plan, order);
    if (!check.ok) return check;
    if (battle.over || road?.id !== order.target.id) return { ok: false, code: 'unavailableItem' };
    const group = groupOf(battle, order.group);
    if (!exists(group) || dist(group, road.at) > road.extent) return { ok: false, code: 'operatorOutOfPosition' };
    if (contact(battle, group)) return { ok: false, code: 'operatorInContact' };
    if (road.state !== 'ready') return { ok: false, code: 'unavailableItem' };
    road.state = 'armed';
    road.until = battle.tick + road.tuning.armTicks;
    remember(road, 'armed', null, battle.tick);
    return { ok: true };
  }

  function cartMove(cart, permitted) {
    if (!road || (road.state !== 'armed' && road.state !== 'active')) return;
    const { fromDm, toDm } = road.anchor.road;
    const from = fromDm / 10, to = toDm / 10;
    const entering = road.state === 'armed' && cart.station < from && permitted >= from;
    if (!entering && (road.state !== 'active' || road.cartId !== cart.id || cart.station >= to)) return;
    const start = Math.max(cart.station, from);
    const remaining = permitted - start, inside = to - start, factor = road.tuning.speedFactor;
    const station = remaining * factor <= inside ? start + remaining * factor : to + remaining - inside / factor;
    return { station, moved() {
      if (entering) {
        road.cartId = cart.id;
        road.state = 'active';
        road.until = tick + road.tuning.slowTicks - 1;
      }
      if (station >= to) road.state = 'spent';
    } };
  }

  // Roman sight and duties determine whether a scout can inspect the point.
  // Each inspection needs consecutive decisions in reach, and has a cap.
  function scoutOrder(battle, scout, cadence) {
    if (!road || terminal(road.state) || road.state === 'active' || road.passedScout?.has(scout.id)
      || dist(scout, road.at) > road.tuning.scoutRange || !sees(battle, scout, road.at)) return;
    if (road.inspection && battle.tick - road.inspection.last > cadence) road.inspection = null;
    if (road.inspection && road.inspection.id !== scout.id) return;
    const work = road.inspection ??= { id: scout.id, last: battle.tick, until: battle.tick + road.tuning.scoutLimitTicks, start: null };
    work.last = battle.tick;
    if (battle.tick >= work.until) {
      (road.passedScout ??= new Set()).add(scout.id);
      road.inspection = null;
      return;
    }
    if (dist(scout, road.at) > road.tuning.scoutReach) {
      work.start = null;
      return { type: 'mover', path: [road.at], pace: 'marcha', intent: 'inspection' };
    }
    work.start ??= battle.tick;
    if (battle.tick - work.start >= road.tuning.clearTicks) {
      road.state = 'cleared';
      road.clearedBy = scout.id;
      road.clearedAt = battle.tick;
      return;
    }
    return { type: 'manter', intent: 'inspection' };
  }

  function withdrawalFactor(battle, group, exitId) {
    if (!withdrawal || group.id !== withdrawal.groupId || terminal(withdrawal.state)) return 1;
    if (exitId !== withdrawal.anchor.exitId || !inLane(group) || contact(battle, group)) {
      if (withdrawal.state === 'active') finishWithdrawal();
      return 1;
    }
    if (withdrawal.state === 'ready') {
      withdrawal.state = 'active';
      withdrawal.until = tick + withdrawal.tuning.boostTicks - 1;
      remember(withdrawal, 'active', 'withdrawalBegun');
    }
    return withdrawal.tuning.speedFactor;
  }

  function observe(battle) {
    if (withdrawal?.state === 'active') {
      const group = groupOf(battle, withdrawal.groupId);
      if (!exists(group) || !inLane(group) || contact(battle, group)) finishWithdrawal();
    }
    if (!road) return;
    const observers = battle.groups.filter(g => own(g) && exists(g));
    const witnesses = point => !!point && observers.some(group => sees(battle, group, point));
    road.inSight = witnesses(road.at);
    if (road.state === 'cleared' && road.inSight) {
      const seenScout = road.clearedAt === battle.tick && witnesses(groupOf(battle, road.clearedBy));
      remember(road, 'cleared', seenScout ? 'scoutCleared' : (road.reason ?? 'markerCleared'));
    } else if (road.state === 'active') {
      const cart = battle.env.convoy.snapshot().carts.find(cart => cart.id === road.cartId);
      if (witnesses(cart)) remember(road, 'active', 'cartSlowed');
    } else if (road.state === 'spent' && road.inSight) {
      remember(road, 'spent', 'obstructionSpent');
    }
  }

  function frame(battle) {
    return cachedFrame ??= freezeData({
      version: 1, tick: battle.tick,
      items: items.map(item => {
        const group = groupOf(battle, item.groupId);
        const inPosition = !!group && exists(group) && dist(item.at, group) <= item.extent;
        const canArm = !battle.over && item === road && item.known === 'ready';
        const activationBlock = canArm
          ? (!inPosition ? 'operatorOutOfPosition' : contact(battle, group) ? 'operatorInContact' : null) : null;
        return { id: item.id, kind: item.kind, groupId: item.groupId, anchor: item.anchor,
          state: item.known, reason: item.reason,
          uncertain: item === road && !item.inSight && !terminal(item.known),
          canActivate: canArm && !activationBlock, activationBlock };
      }),
      events: changes.slice(),
    });
  }

  return { beforeTick, give, cartMove, scoutOrder, withdrawalFactor, observe, frame };
}
