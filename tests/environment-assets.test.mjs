// A biblioteca de granito do ambiente cumpre assets/environment/budgets.json: nomes, LODs, triângulos, pivot,
// tamanhos, material partilhado, texturas e contorno do LOD1 (sem popping). O trabalho todo está no verificador.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

test('biblioteca de granito dentro dos orçamentos', () => {
  const out = execFileSync(process.execPath, ['tools/environment/check-rocks.mjs'], { cwd: ROOT, encoding: 'utf8' });
  assert.match(out, /ok: nomes, LODs, triângulos/);
  assert.match(out, /granito\.glb: \d+ KB, 13 peças/);
});
