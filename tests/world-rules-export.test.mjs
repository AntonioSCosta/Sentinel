// The Godot 2D open world reads the JS campaign rules from an exported JSON: fail when it drifts from src/campaign.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';

test('experiments/godot-sentinel-world rules match src/campaign', () => {
  assert.doesNotThrow(() => execFileSync(process.execPath, ['tools/export-world-rules.mjs', '--check'], { stdio: 'pipe' }));
});
