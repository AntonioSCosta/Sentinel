import assert from 'node:assert/strict';
import { test } from 'node:test';
import { dist } from '../src/tactical/combat.js';
import { cartBlocksGroup, crossedDeliveryGate } from '../src/tactical/convoy-traffic.js';
import { vauField } from '../src/tactical/maps/vau-field.js';
import { createVauSession } from '../src/tactical/proto/session-vau.js';

const field = vauField();
const create = seed => createVauSession({ seed, placement: field.defaultBand(), convoy: true });
const snapshot = session => session.battle.env.convoy.snapshot();

function playRaid(cartId, action, seed = 2) {
  const session = create(seed);
  const group = 'ursos', trace = [];
  const order = (kind, target) => session.order({ type: 'convoy', group, kind, target });
  const runUntil = (until, budget) => {
    for (let i = 0; i < budget && !until() && !session.battle.over; i++) {
      for (const event of session.tick()) {
        if (['cargo', 'interactionCompleted', 'interactionCancelled', 'saiu'].includes(event.type)) trace.push(event);
      }
    }
    return until();
  };
  assert.ok(runUntil(() => session.battle.tick >= 1150, 1200));
  const cart = session.carts().find(c => c.id === cartId);
  assert.ok(cart);
  const enemies = session.battle.groups.filter(g => session.visibleIds().includes(g.id)).sort((a, b) => dist(a, cart) - dist(b, cart));
  assert.ok(enemies.length);
  assert.ok(session.order({ type: 'sinal' }).ok);
  for (const [i, id] of ['lobos', 'javalis', 'corvos', 'linces'].entries()) {
    assert.ok(session.order({ type: 'atacar', group: id, target: enemies[i % Math.min(2, enemies.length)].id }).ok);
  }
  assert.ok(order('immobilise', { kind: 'cart', id: cartId }).ok);
  if (!runUntil(() => snapshot(session).carts.find(c => c.id === cartId).immobilised, 750)) return { trace, result: null };
  const work = action === 'recover' ? 'pickup' : action;
  assert.ok(order(work, { kind: 'cargo', id: `${cartId}-1` }).ok);
  const touched = work === 'pickup' ? 'carried' : 'destroyed';
  assert.ok(runUntil(() => snapshot(session).cargo.some(c => c.id === `${cartId}-1` && c.state.kind === touched), 300));
  if (work === 'pickup') assert.equal(session.battle.env.convoy.speedMultiplier(group), 0.75);
  if (action === 'recover') assert.ok(order('drop').ok);
  assert.ok(session.order({ type: 'retirar-bando' }).ok);
  assert.ok(runUntil(() => !!session.convoyResult(), 1500));
  return { result: session.convoyResult(), trace };
}

test('each O Vau convoy layout delivers six finite bundles once through the eastern gate', () => {
  for (const seed of [1, 2, 3]) {
    const session = create(seed), delivered = [];
    let previous = snapshot(session);
    assert.deepEqual(session.convoyFrame().carts, []);
    for (let i = 0; i < 4200 && delivered.length < 6; i++) {
      const events = session.tick();
      const current = snapshot(session), gate = field.exitGates.romanos[1];
      for (const e of events.filter(e => e.type === 'cargo' && e.kind === 'delivered')) {
        assert.equal(e.exitId, gate.id);
        assert.ok(crossedDeliveryGate(previous.carts.find(c => c.id === e.cartId), current.carts.find(c => c.id === e.cartId), gate));
        delivered.push(e.bundleId);
      }
      previous = current;
    }
    assert.equal(new Set(delivered).size, 6, `seed ${seed}`);
    assert.equal(session.convoyResult(), null); // passing carts do not end the player's withdrawal opportunity
    session.order({ type: 'retirar-bando' });
    for (let i = 0; i < 1200 && !session.convoyResult(); i++) session.tick();
    assert.equal(session.convoyResult()?.grade, 'withdrawal');
    assert.equal(session.convoyResult().cargo.filter(c => c.state.kind === 'delivered').length, 6);
  }
});

test('the team nose and pivot can cross while cargo remains in play', () => {
  const gate = { x: 10, y: 5, nx: 1, ny: 0, halfWidth: 2 };
  const cart = x => ({ x, y: 5, facing: 0, footprint: { rear: 1.45, front: 3.65, width: 2 } });
  assert.equal(crossedDeliveryGate(cart(6), cart(7), gate), false);
  assert.equal(crossedDeliveryGate(cart(9.9), cart(10.1), gate), false);
  assert.equal(crossedDeliveryGate(cart(11.4), cart(11.5), gate), true);
  assert.equal(crossedDeliveryGate(cart(11.5), cart(11.4), gate), false);
  assert.equal(crossedDeliveryGate(cart(11.4), { ...cart(11.5), y: 6.1 }, gate), false);
  const infantry = { x: 10, y: 8, men: 5 };
  assert.equal(cartBlocksGroup([cart(10)], infantry, 10, 7.6), true);
  assert.equal(cartBlocksGroup([cart(10)], infantry, 10, 8.1), false);
});

test('a repeatable centre-cart raid extracts one bundle and leaves living Roman soldiers', () => {
  const a = playRaid('centre', 'pickup');
  assert.deepEqual(a, playRaid('centre', 'pickup'));
  assert.equal(a.result.grade, 'limited');
  assert.equal(a.result.cargo.filter(c => c.state.kind === 'secured').length, 1);
  assert.equal(a.result.cargo.find(c => c.state.kind === 'secured').state.groupId, 'ursos');
  assert.ok(a.result.groups.some(g => g.side === 'romanos' && g.survivors > 0));
  assert.ok(a.result.groups.every(g => g.initial === g.dead + g.survivors));
  for (const seed of [1, 2, 3]) {
    const frontal = playRaid('forward', 'pickup', seed);
    assert.equal(frontal.result, null);
    assert.ok(!frontal.trace.some(event => event.type === 'cargo' && event.kind === 'secured'));
  }
});

test('destroying a bundle can earn limited success without granting supplies', () => {
  const { result } = playRaid('centre', 'destroy');
  assert.equal(result.grade, 'limited');
  assert.equal(result.cargo.filter(c => c.state.kind === 'destroyed').length, 1);
  assert.equal(result.cargo.filter(c => c.state.kind === 'secured').length, 0);
});

test('a local Roman guard can recover a dropped load through the normal simulation', () => {
  const { result, trace } = playRaid('centre', 'recover');
  assert.equal(result.grade, 'withdrawal');
  assert.deepEqual(trace.filter(e => e.type === 'cargo' && e.bundleId === 'centre-1').map(e => e.kind),
    ['carried', 'dropped', 'romanRecovered']);
  assert.equal(result.cargo.find(b => b.id === 'centre-1').state.kind, 'romanRecovered');
  assert.ok(result.cargo.every(b => b.state.kind !== 'secured'));
});
