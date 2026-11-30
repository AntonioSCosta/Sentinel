// Regression tests for the Vau movement hotfix.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { dist } from '../src/tactical/combat.js';
import { NAV, TUNING } from '../src/tactical/data.js';
import { vauField } from '../src/tactical/maps/vau-field.js';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { command, createBattle, step } from '../src/tactical/sim.js';

const field = vauField();
const [west, east] = field.exitGates.romanos;
const at = (g, depth, lateral = 0) => ({
  x: g.x + g.nx * depth - g.ny * lateral,
  y: g.y + g.ny * depth + g.nx * lateral,
});

function fixture(position, { blocker, nav = field.nav } = {}) {
  const groups = [
    { id: 'probe', role: 'velite', men: 3, ...position },
    ...(blocker ? [{ id: 'blocker', role: 'legionario', men: 8, ...blocker }] : []),
    { id: 'opponent', role: 'guerreiro', men: 5, x: 65, y: 110, hidden: true },
  ];
  const battle = createBattle({ seed: 2, groups, exits: field.EXITS,
    terrain: { nav, exitGates: field.exitGates, concealAt: field.concealAt } });
  return { battle, group: battle.groups[0],
    order: cmd => command(battle, 'romanos', { group: 'probe', ...cmd }) };
}

test('all 66 Romans leave through the eastern gate in the unopposed fixture', () => {
  const session = createVauSession({ seed: 2, placement: field.defaultBand() });
  const { battle } = session;
  for (let i = 0; !battle.over && i < 8000; i++) session.tick();
  assert.equal(battle.over, 'escapou');
  const escaped = battle.groups.filter(g => g.side === 'romanos' && g.left === 'escapou');
  assert.equal(escaped.reduce((n, g) => n + g.men, 0), 66);
  for (const group of escaped) {
    assert.ok((group.x - east.x) * east.nx + (group.y - east.y) * east.ny >= 0);
  }
});

test('march refuses interior, unauthorised and laterally invalid terminal points', () => {
  const { group, order } = fixture({ x: 198, y: 141 });
  for (const [exitId, end] of [[east.id, { x: 198.5, y: 141 }], [east.id, at(west, 3)],
    [east.id, at(east, 3, 3)], [undefined, at(east, 3)], ['band-1', at(east, 3)]]) {
    assert.deepEqual(order({ type: 'mover', leave: true, exitId, path: [end] }), { ok: false, why: 'saida' });
  }
  assert.equal(group.order.type, 'manter');
});

test('crossing a different gate at an intermediate waypoint does not finish the march', () => {
  const { battle, group, order } = fixture(at(west, -0.01));
  assert.ok(order({ type: 'mover', leave: true, exitId: east.id, path: [at(west, 8), at(east, 3)] }).ok);
  const events = step(battle);
  assert.ok((group.x - west.x) * west.nx + (group.y - west.y) * west.ny > 0);
  assert.equal(group.left, null);
  assert.equal(group.order.path.length, 2);
  assert.ok(!events.some(e => e.type === 'saiu'));
});

test('arrival cannot extract before a correctly directed crossing inside the gate', () => {
  const probes = [
    [at(east, -1), at(east, -0.5), false],
    [at(east, 0.1), at(east, -0.1), false],
    [at(east, -0.1, 2.5), at(east, 0.1, 2.5), false],
    [at(east, -0.1), at(east, 0.1), true],
  ];
  for (const [start, finish, escapes] of probes) {
    // Deliberately decouple facing and the nav arrival flag from actual gate motion.
    const nav = { ...field.nav, move: (_, group) => { Object.assign(group, finish, { facing: Math.PI / 2 }); return true; } };
    const { battle, group, order } = fixture(start, { nav });
    assert.ok(order({ type: 'mover', leave: true, exitId: east.id, path: [at(east, 3)] }).ok);
    const events = step(battle);
    assert.equal(group.left, escapes ? 'escapou' : null);
    assert.equal(events.some(e => e.type === 'saiu'), escapes);
    if (!escapes) assert.equal(group.order.type, 'mover');
  }
});

test('retreat and rout approaching a gate also wait for the physical crossing', () => {
  for (const routed of [false, true]) {
    for (const crosses of [false, true]) {
      const finish = at(east, crosses ? 0.1 : -0.1);
      const nav = { ...field.nav, move: (_, group) => { Object.assign(group, finish); return true; } };
      const { battle, group, order } = fixture(at(east, -0.2), { nav, blocker: { x: 220, y: 55 } });
      if (routed) group.state = 'debandada';
      else assert.ok(order({ type: 'retirar' }).ok);
      const events = step(battle);
      const exit = events.find(e => e.type === 'saiu');
      if (crosses) assert.equal(exit?.how, routed ? 'fugiu' : 'retirou');
      else assert.ok(!exit);
    }
  }
});

test('moving in-field retreat continues after the first tick and finishes in range on hold', () => {
  const target = { x: 201.65, y: 141 };
  const { battle, group, order } = fixture({ x: 198, y: 141 });
  assert.ok(order({ type: 'retirar', ...target }).ok);
  const first = step(battle);
  assert.ok(group.x > 198);
  assert.ok(dist(group, target) > TUNING.arrive);
  assert.equal(group.order.type, 'retirar');
  assert.equal(group.left, null);
  assert.ok(!first.some(e => e.type === 'recuou'));
  const events = [];
  for (let i = 0; i < 200 && group.order.type === 'retirar'; i++) events.push(...step(battle));
  assert.equal(group.order.type, 'manter');
  assert.equal(group.left, null);
  assert.ok(dist(group, target) <= TUNING.arrive);
  assert.equal(events.filter(e => e.type === 'recuou').length, 1);
});

test('one blocked tick does not finish retreat, but a persistent local stall does', () => {
  const target = { x: 201.9, y: 141 };
  const { battle, group, order } = fixture({ x: 198, y: 141 }, { blocker: { x: 200.5, y: 141 } });
  assert.ok(order({ type: 'retirar', ...target }).ok);
  for (let i = 0; i < NAV.stuckTicks - 1; i++) {
    assert.ok(!step(battle).some(e => e.type === 'recuou'));
    assert.equal(group.x, 198);
    assert.equal(group.order.type, 'retirar');
    assert.equal(group.left, null);
  }
  assert.equal(step(battle).filter(e => e.type === 'recuou').length, 1);
  assert.equal(group.order.type, 'manter');
  assert.equal(group.left, null);
  assert.ok(dist(group, target) <= TUNING.arrive * 2);
});
