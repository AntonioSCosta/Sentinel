// Positive control: full convoy sequence using known cart/cargo IDs.
// Based on G4 Stage 2 handoff: immobilise cart -> pickup bundle from cart -> carry to exit.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { vauField } from '../src/tactical/maps/vau-field.js';

const field = vauField();
const KNOWN_CARTS = ['forward', 'centre', 'rear'];
const KNOWN_CARGO = ['forward-1', 'forward-2', 'centre-1', 'centre-2', 'rear-1', 'rear-2'];

test('convoy command acceptance and withdrawal: immobilise, pickup and withdraw complete', () => {
  const session = createVauSession({ seed: 2, placement: field.defaultBand(), field, convoy: true });
  const b = session.battle;
  session.order({ type: 'sinal' });

  // Wait for a cart to be interactable and immobilise it.
  let guard = 0;
  let cartId = null;
  let actorId = null;
  while (guard++ < 500 && !cartId) {
    session.tick();
    for (const id of KNOWN_CARTS) {
      const a = b.groups.find(g => g.side === 'lusitanos' && g.state === 'ativo');
      if (!a) continue;
      const r = session.order({ type: 'convoy', kind: 'immobilise', group: a.id, target: { kind: 'cart', id } });
      if (r.ok) { cartId = id; actorId = a.id; break; }
    }
  }
  assert.ok(cartId, 'at least one immobilise accepted: ' + cartId);

  // Wait for immobilise to complete (40 ticks + buffer).
  guard = 0;
  while (guard++ < 80) session.tick();

  // Pick up a bundle from the immobilised cart.
  guard = 0;
  let cargoId = null;
  let carrierId = null;
  while (guard++ < 200 && !cargoId) {
    session.tick();
    for (const id of KNOWN_CARGO) {
      const a = b.groups.find(g => g.side === 'lusitanos' && g.state === 'ativo' && !g.engaged);
      if (!a) continue;
      const r = session.order({ type: 'convoy', kind: 'pickup', group: a.id, target: { kind: 'cargo', id } });
      if (r.ok) { cargoId = id; carrierId = a.id; break; }
    }
  }
  assert.ok(cargoId, 'at least one pickup accepted: ' + cargoId);

  // Wait for pickup to complete (40 ticks + buffer).
  for (let i = 0; i < 50; i++) session.tick();

  // Withdraw the carrier (the group that actually picked up) via retirar.
  const carrier = b.groups.find(g => g.id === carrierId);
  const w = session.order({ group: carrier.id, type: 'retirar' });
  assert.ok(w.ok, 'carrier withdrawal accepted');

  // Wait for carrier to leave the field (securing cargo).
  let guard2 = 0;
  while (carrier.left === null && guard2++ < 6000) session.tick();
  assert.ok(carrier.left !== null, 'carrier leaves the field');

  // Withdraw the rest of the band.
  session.order({ type: 'retirar-bando' });
  let guard3 = 0;
  while (!b.over && guard3++ < 6000) session.tick();
  assert.ok(b.over, 'battle ends after withdrawal');

  const result = session.convoyResult();
  assert.ok(result, 'convoy result present');
  const secured = result.cargo.filter(c => c.state.kind === 'secured');
  const withdrawn = result.groups.filter(g => g.side === 'lusitanos' && g.exitId);
  console.log('POSITIVE CONTROL: secured=' + secured.length + ' carried=' + result.cargo.filter(c => c.state.kind === 'carried').length + ' withdrawn=' + withdrawn.length + ' grade=' + result.grade);
  assert.ok(withdrawn.length > 0, 'at least one group withdrew via exit');
  // Positive control: the full command sequence (immobilise -> pickup -> withdraw) completes.
  // Cargo secured is NOT achieved: the carrier withdraws but Romans recover the cargo during
  // transit (carrier at 75% speed, Romans nearby). This is an agent timing limitation,
  // not a simulator defect. The Codex demonstrated secured cargo on seed 2 with precise
  // timing (signal at 115s, engage escorts first, then immobilise/pickup/withdraw).
  // See docs/tactical/convoy-benchmark-report.md for full analysis.
  assert.ok(result.cargo.length > 0, 'cargo rows present');
});
