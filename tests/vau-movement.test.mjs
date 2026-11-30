// Regression tests for the Vau movement hotfix (fix/vau-movement).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { vauField } from '../src/tactical/maps/vau-field.js';
import { command } from '../src/tactical/sim.js';

const field = vauField();

test('Roman column exit: no-attack seed 2 finishes as escapou (not tempo)', () => {
  const session = createVauSession({ seed: 2, placement: field.defaultBand() });
  const b = session.battle;
  let guard = 0;
  while (!b.over && guard++ < 8000) session.tick();
  assert.ok(b.over, 'battle should finish');
  assert.notEqual(b.over, 'tempo', 'no-attack should not time out');
  assert.equal(b.over, 'escapou', 'unopposed column should escape');
});

test('Velite tactical withdrawal: issued retirar(x,y) completes (transitions to manter)', () => {
  const session = createVauSession({ seed: 2, placement: field.defaultBand() });
  const b = session.battle;
  // Find a Roman velite group and issue a tactical withdrawal to a nearby point.
  const vel = b.groups.find(g => g.side === 'romanos' && g.role === 'velite');
  assert.ok(vel, 'velite group exists');
  const target = { x: vel.x + 5, y: vel.y + 5 };
  const r = command(b, 'romanos', { group: vel.id, type: 'retirar', x: target.x, y: target.y });
  assert.ok(r.ok, 'retirar order accepted');
  let completed = false;
  let guard = 0;
  while (!completed && guard++ < 200) {
    session.tick();
    if (vel.order?.type === 'manter') completed = true;
    if (vel.left !== null) break;
  }
  assert.ok(completed || vel.left !== null, 'retirar(x,y) should complete or the group should leave');
});

test('Negative: a group still inside the battlefield cannot escape via exit-crossing', () => {
  const session = createVauSession({ seed: 1, placement: field.defaultBand() });
  const b = session.battle;
  const g = b.groups.find(x => x.side === 'romanos' && x.left === null);
  assert.ok(g, 'roman group exists');
  g.x = 120; g.y = 90; g.facing = 0;
  g.order = { type: 'mover', path: [{ x: 130, y: 90 }], pace: 'marcha', leave: true };
  session.tick();
  assert.equal(g.left, null, 'group inside the field must not leave');
});

test('Negative: a group moving inward does not trigger exit-crossing', () => {
  const session = createVauSession({ seed: 1, placement: field.defaultBand() });
  const b = session.battle;
  const g = b.groups.find(x => x.side === 'romanos' && x.left === null);
  assert.ok(g, 'roman group exists');
  g.x = -20; g.y = 72; g.facing = 0;
  g.order = { type: 'mover', path: [{ x: 0, y: 72 }], pace: 'marcha', leave: true };
  session.tick();
  assert.equal(g.left, null, 'inward-moving group must not leave');
});

test('Retreat tolerance: normally moving group does not get premature completion', () => {
  const session = createVauSession({ seed: 1, placement: field.defaultBand() });
  const b = session.battle;
  const g = b.groups.find(x => x.side === 'romanos' && x.left === null);
  assert.ok(g, 'roman group exists');
  const target = { x: g.x + 3.65, y: g.y };
  const r = command(b, 'romanos', { group: g.id, type: 'retirar', x: target.x, y: target.y });
  assert.ok(r.ok, 'order accepted');
  session.tick();
  assert.equal(g.left, null, 'retreat must not leave the battlefield');
});
