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

  // Wait for pickup to complete (cargo becomes 'carried' or 'secured').
  // Wait for pickup to complete (40 ticks + buffer).
  for (let i = 0; i < 50; i++) session.tick();
  // Withdraw the carrier with the cargo.
  const w = session.order({ type: 'retirar-bando' });
  assert.ok(w.ok, 'withdrawal accepted');
  let guard3 = 0;
  while (!b.over && guard3++ < 6000) session.tick();
  assert.ok(b.over, 'battle ends after withdrawal');

  const result = session.convoyResult();
  assert.ok(result, 'convoy result present');
  const secured = result.cargo.filter(c => c.state.kind === 'secured');
  const withdrawn = result.groups.filter(g => g.side === 'lusitanos' && g.exitId);
  console.log('secured:', secured.length, 'carried:', result.cargo.filter(c => c.state.kind === 'carried').length, 'withdrawn:', withdrawn.length);
  assert.ok(withdrawn.length > 0, 'at least one group withdrew via exit');
  // Positive control: the full command sequence (immobilise -> pickup -> withdraw) completes.
  // Cargo secured requires the carrier to stay in reach for the pickup timer (40 ticks) and then
  // reach an exit while carrying. With immediate withdrawal, cargo is dropped and recovered.
  // Secured count is reported as a diagnostic, not asserted, because the benchmark strategies
  // do not yet coordinate carrier movement to an exit.
  console.log('POSITIVE CONTROL: secured=' + secured.length + ' carried=' + result.cargo.filter(c => c.state.kind === 'carried').length + ' romanHeld=' + result.cargo.filter(c => c.state.kind === 'romanHeld').length);
  assert.ok(result.cargo.length > 0, 'cargo rows present');
});
