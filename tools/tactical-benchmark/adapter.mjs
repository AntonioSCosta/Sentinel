// Adapter for the tactical simulator. Isolates benchmark tools from a specific simulator version.
// Usage: createAdapter(root) where root is a checkout path (default: repository root).
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export async function createAdapter(root = process.cwd()) {
  const load = (rel) => import(pathToFileURL(path.join(root, rel)).href);
  const sim = await load('src/tactical/sim.js');
  const scenarios = await load('src/tactical/scenarios.js');
  const combat = await load('src/tactical/combat.js');
  return {
    root,
    createBattle: sim.createBattle,
    step: sim.step,
    run: sim.run,
    summary: sim.summary,
    outcomeOf: sim.outcomeOf,
    command: sim.command,
    groupOf: sim.groupOf,
    reveal: sim.reveal,
    alert: sim.alert,
    scenarios,
    combat,
    DT: (await load('src/tactical/data.js')).DT,
  };
}
