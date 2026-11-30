// Positive control: full convoy sequence using known cart/cargo IDs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { vauField } from '../src/tactical/maps/vau-field.js';

const field = vauField();

test('positive control: immobilise cart, pick up bundle, withdraw via exit', () => {
  const session = createVauSession({ seed: 1, placement: field.defaultBand(), field, convoy: true });
  const b = session.battle;
  session.order({ type: 'sinal' });
  // Wait for carts to approach and become interactable
  let guard = 0;
  let cartId = null;
  while (guard++ < 500 && !cartId) {
    session.tick();
    // Try immobilising each known cart
    for (const id of ['forward', 'centre', 'rear']) {
      const r = session.order({ type: 'convoy', kind: 'immobilise', group: b.groups.find(g => g.side === 'lusitanos' && g.state === 'ativo')?.id, target: { kind: 'cart', id } });
      if (r.ok) { cartId = id; break; }
    }
  }
  assert.ok(cartId, 'at least one immobilise accepted');

  // Wait for cargo to become available
  guard = 0;
  let cargoId = null;
  while (guard++ < 200 && !cargoId) {
    session.tick();
    for (const id of ['forward-1', 'forward-2', 'centre-1', 'centre-2', 'rear-1', 'rear-2']) {
      const actor = b.groups.find(g => g.side === 'lusitanos' && g.state === 'ativo' && !g.engaged);
      if (!actor) continue;
      const r = session.order({ type: 'convoy', kind: 'pickup', group: actor.id, target: { kind: 'cargo', id } });
      if (r.ok) { cargoId = id; break; }
    }
  }
  assert.ok(cargoId, 'at least one pickup accepted');

  // Withdraw
  const w = session.order({ type: 'retirar-bando' });
  assert.ok(w.ok, 'withdrawal accepted');

  let guard2 = 0;
  while (!b.over && guard2++ < 6000) session.tick();
  assert.ok(b.over, 'battle ends after withdrawal');

  const result = session.convoyResult();
  assert.ok(result, 'convoy result present');
  const withdrawn = result.groups.filter(g => g.side === 'lusitanos' && g.exitId);
  assert.ok(withdrawn.length > 0, 'at least one group withdrew via exit');
  console.log('secured/carried:', result.cargo.filter(c => ['secured','carried'].includes(c.state.kind)).length);
  console.log('grade:', result.grade);
});
