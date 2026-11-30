// Adapter for the tactical simulator.
//
// The benchmark never imports production modules directly: everything goes
// through this adapter, so a different checkout (or a future G1.5 simulator)
// can be measured by pointing `root` at it. The adapter also records the exact
// simulator version (git commit + file hashes) so results can be reproduced.
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const readFile = file => {
  try { return readFileSync(file); } catch { return null; }
};

const sha256 = file => {
  const data = readFile(file);
  return data ? createHash('sha256').update(data).digest('hex') : null;
};

function git(root, args) {
  try {
    return execFileSync('git', ['-C', root, ...args], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim() || null;
  } catch {
    return null;
  }
}

/**
 * Load the simulator and its scenarios from a checkout.
 *
 * @param {string} [root] checkout path (defaults to the current directory)
 * @returns {Promise<object>} adapter with the simulator modules, version data
 *   and the small surface the benchmark needs.
 */
export async function createAdapter(root = process.cwd()) {
  const abs = path.resolve(root);
  const load = rel => import(pathToFileURL(path.join(abs, rel)).href);

  const sim = await load('src/tactical/sim.js');
  const data = await load('src/tactical/data.js');
  const combat = await load('src/tactical/combat.js');
  const scenarios = await load('src/tactical/scenarios.js');
  const protoSession = await load('src/tactical/proto/session.js');
  const protoField = await load('src/tactical/proto/field.js');

  const version = {
    root: abs,
    head: git(abs, ['rev-parse', 'HEAD']),
    branch: git(abs, ['rev-parse', '--abbrev-ref', 'HEAD']),
    headDate: git(abs, ['log', '-1', '--format=%cI']),
    simCommit: git(abs, ['log', '-1', '--format=%H', '--', 'src/tactical/sim.js']),
    simCommitDate: git(abs, ['log', '-1', '--format=%cI', '--', 'src/tactical/sim.js']),
    simSha256: sha256(path.join(abs, 'src/tactical/sim.js')),
    dataSha256: sha256(path.join(abs, 'src/tactical/data.js')),
    combatSha256: sha256(path.join(abs, 'src/tactical/combat.js')),
    scenariosSha256: sha256(path.join(abs, 'src/tactical/scenarios.js')),
    protoSessionSha256: sha256(path.join(abs, 'src/tactical/proto/session.js')),
  };

  return {
    root: abs,
    version,
    sim,
    data,
    combat,
    scenarios,
    proto: { session: protoSession, field: protoField },
    // Re-exported for callers that only want the adapter.
    OUTCOMES: sim.OUTCOMES,
    DT: data.DT,
    TUNING: data.TUNING,
    ROLES: data.ROLES,
  };
}
