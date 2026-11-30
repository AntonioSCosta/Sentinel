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
