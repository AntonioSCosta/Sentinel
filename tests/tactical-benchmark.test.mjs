import test from 'node:test';
import assert from 'node:assert/strict';
import { createAdapter } from '../tools/tactical-benchmark/adapter.mjs';
import { strategies, strategyNames } from '../tools/tactical-benchmark/strategies.mjs';

test('adapter loads simulator and scenarios', async () => {
  const a = await createAdapter(process.cwd());
  assert.ok(a.createBattle);
  assert.ok(a.scenarios.ambush);
  assert.ok(a.summary);
});

test('strategies list includes required strategies', () => {
  const required = ['no-attack', 'full-ambush', 'concentrated-attack', 'early-retreat', 'delayed-retreat', 'selective-engagement'];
  for (const r of required) assert.ok(strategies[r], r);
});

test('running a benchmark produces deterministic results', async () => {
  const a = await createAdapter(process.cwd());
  const b1 = a.scenarios.ambush(1);
  strategies['no-attack'](b1, { step: a.step, command: a.command, groupOf: a.groupOf, run: a.run });
  const s1 = a.summary(b1);
  const b2 = a.scenarios.ambush(1);
  strategies['no-attack'](b2, { step: a.step, command: a.command, groupOf: a.groupOf, run: a.run });
  const s2 = a.summary(b2);
  assert.deepEqual(s1, s2);
});

test('adapter comparison supports two roots', async () => {
  const a = await createAdapter(process.cwd());
  const b = await createAdapter(process.cwd());
  assert.equal(a.root, b.root);
});