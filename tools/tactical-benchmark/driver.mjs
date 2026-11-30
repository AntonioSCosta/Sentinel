// Drivers: a tiny uniform surface over the two accessible tactical scenarios.
//
// A driver wraps a battle and is the only thing a strategy may touch:
//   step()            advance one simulation tick, returning its events
//   command(cmd)      issue a Lusitanian order through the simulator's own rules
//   ownGroups()       Lusitanian groups still able to receive orders
//   visibleEnemies()  Roman groups on the field and not hidden
//   finish()          step until the battle ends (or the safety guard trips)
//
// Strategies never mutate the battle directly, so the same command
// restrictions as a human player apply.
import { visibleEnemiesOf, ownGroupsOf } from './battle-view.mjs';

/** A group with an active order that makes no progress for this long is "stuck". */
export const STUCK_SECONDS = 20;

/**
 * Progress is measured in metres travelled since the last checkpoint, not in
 * metres per tick. At 10 Hz a marching group moves ~0.12 m per tick, so a
 * per-tick threshold would wrongly flag every column as stuck.
 */
export const STUCK_METERS = 1;

/** Safety guard: maxTime is 600 s at 10 Hz, so 7 000 ticks is generous. */
export const MAX_TICKS = 7000;

/** Hidden pincer used by the M1.2 prototype bots. All four groups start in woods. */
export const PINCER = [
  ['lobos', 82, 35],
  ['javalis', 70, 73],
  ['corvos', 100, 79],
  ['fundeiros', 110, 42],
];

/** Exposed line: the band is visible from the road, so Roman detection fires early. */
export const EXPOSED_Y = 42;

function makeRecorder(battle, capabilities) {
  const events = [];
  const commands = [];
  const metrics = {
    firstEngagement: null,
    firstBlood: null,
    firstDetection: null,
    firstCharge: null,
    firstVolley: null,
    signalAt: null,
    reactions: 0,
  };
  const lastProgress = new Map(); // group id -> { t, x, y } of the last checkpoint
  const stuck = new Map();

  const detectionTypes = new Set(['avistado', 'descoberto', 'exposto']);
  const reactionTypes = new Set(['apoio', 'persegue', 'segura', 'cerra', 'investiga', 'foge', 'corneta', 'alerta']);

  const checkpoint = (group, t) => {
    lastProgress.set(group.id, { t, x: group.x, y: group.y });
  };

  const noteActivity = (id, t) => {
    if (!id) return;
    const group = battle.groups.find(candidate => candidate.id === id);
    if (group) checkpoint(group, t);
  };

  function observe(event, t) {
    if (event.type === 'baixas' && metrics.firstBlood === null) metrics.firstBlood = t;
    if (event.type === 'carga' && metrics.firstCharge === null) metrics.firstCharge = t;
    if (event.type === 'salva' && metrics.firstVolley === null) metrics.firstVolley = t;
    if (capabilities.detection && detectionTypes.has(event.type) && metrics.firstDetection === null) metrics.firstDetection = t;
    if (reactionTypes.has(event.type)) metrics.reactions++;
    if (event.group) noteActivity(event.group, t);
    if (event.target) noteActivity(event.target, t);
  }

  function sample(t) {
    for (const g of battle.groups) {
      if (g.left !== null) continue;
      const previous = lastProgress.get(g.id);
      if (!previous) {
        checkpoint(g, t);
      } else if (Math.hypot(g.x - previous.x, g.y - previous.y) >= STUCK_METERS) {
        checkpoint(g, t);
      }
      // A group locked in melee is busy, not stuck: keep its clock fresh so a
      // brief loss of contact does not look like a long period of inaction.
      if (g.engaged) {
        checkpoint(g, t);
        if (metrics.firstEngagement === null) metrics.firstEngagement = t;
      }
    }
    for (const g of battle.groups) {
      if (g.left !== null || g.engaged || g.state !== 'ativo') continue;
      const activeOrder = g.order && ['atacar', 'mover', 'retirar'].includes(g.order.type);
      if (!activeOrder) continue;
      const since = t - (lastProgress.get(g.id)?.t ?? t);
      if (since >= STUCK_SECONDS && !stuck.has(g.id)) {
        stuck.set(g.id, { group: g.id, side: g.side, seconds: since, order: g.order.type, at: t });
      }
    }
  }

  return {
    events,
    commands,
    metrics,
    stuck,
    record(eventList) {
      const t = battle.t;
      for (const event of eventList) {
        events.push({ t, ...event });
        observe(event, t);
      }
      sample(t);
    },
    command(cmd, result) {
      commands.push({ t: battle.t, ...cmd, ok: !!result.ok, why: result.why ?? null });
      if (!result.ok) return;
      if (cmd.type === 'sinal' && metrics.signalAt === null) metrics.signalAt = battle.t;
      // A new order restarts the no-progress clock: a group that waited hidden
      // for 40 s is not "stuck" the moment it finally receives an order.
      if (cmd.group) {
        const group = battle.groups.find(candidate => candidate.id === cmd.group);
        if (group) checkpoint(group, battle.t);
      }
    },
  };
}

function makeDriver({ battle, recorder, stepFn, commandFn, reportFn = null }) {
  const driver = {
    battle,
    events: recorder.events,
    commands: recorder.commands,
    metrics: recorder.metrics,
    stuck: recorder.stuck,
    incomplete: false,
    step() {
      if (battle.over) return [];
      const events = stepFn();
      recorder.record(events);
      return events;
    },
    command(cmd) {
      const result = commandFn(cmd);
      recorder.command(cmd, result);
      return result;
    },
    ownGroups: () => ownGroupsOf(battle),
    visibleEnemies: () => visibleEnemiesOf(battle),
    finish() {
      let guard = 0;
      while (!battle.over && guard++ < MAX_TICKS) driver.step();
      if (!battle.over) driver.incomplete = true;
      return battle.over;
    },
  };
  if (reportFn) driver.report = reportFn;
  return driver;
}

/** Legacy patrol: `scenarios.ambush`, pure simulation, no Roman AI. */
export function createLegacyDriver(adapter, seed) {
  const battle = adapter.scenarios.ambush(seed);
  const recorder = makeRecorder(battle, { detection: false });
  return makeDriver({
    battle,
    recorder,
    stepFn: () => adapter.sim.step(battle),
    commandFn: cmd => adapter.sim.command(battle, 'lusitanos', cmd),
  });
}

/** M1.2 prototype: `proto/session.js`, including the provisional Roman stub. */
export function createPrototypeDriver(adapter, seed, { placement = 'pincer' } = {}) {
  const { session } = adapter.proto;
  const plan = session.defaultPlacement();
  if (placement === 'pincer') {
    for (const [id, x, y] of PINCER) session.placeGroup(plan, id, x, y);
  } else if (placement === 'exposed') {
    for (const group of plan) session.placeGroup(plan, group.id, group.x, EXPOSED_Y);
  }
  const match = session.createSession({ seed, placement: plan });
  const battle = match.battle;
  const recorder = makeRecorder(battle, { detection: true });
  return makeDriver({
    battle,
    recorder,
    stepFn: () => match.tick(),
    commandFn: cmd => match.order(cmd),
    reportFn: () => match.report().data,
  });
}

/** G1.5a O Vau. */
export function createVauDriver(adapter, seed) {
  const { sessionVau, vauField } = adapter.proto;
  if (!sessionVau || !vauField) throw new Error('O Vau modules are not available in this checkout.');
  const field = vauField.vauField();
  const placement = field.defaultBand();
  const match = sessionVau.createVauSession({ seed, placement, field });
  const battle = match.battle;
  const recorder = makeRecorder(battle, { detection: true });
  const driver = makeDriver({
    battle,
    recorder,
    stepFn: () => match.tick(),
    commandFn: cmd => match.order(cmd),
    reportFn: () => match.report().data,
  });
  driver.convoyResult = () => null;
  return driver;
}

/** G1.5b O Vau convoy. */
export function createConvoyDriver(adapter, seed) {
  const { sessionVau, vauField } = adapter.proto;
  if (!sessionVau || !vauField) throw new Error('Convoy modules are not available in this checkout.');
  const field = vauField.vauField();
  const placement = field.defaultBand();
  const match = sessionVau.createVauSession({ seed, placement, field, convoy: true });
  const battle = match.battle;
  const recorder = makeRecorder(battle, { detection: true });
  const driver = makeDriver({
    battle,
    recorder,
    stepFn: () => match.tick(),
    commandFn: cmd => match.order(cmd),
    reportFn: () => match.report().data,
  });
  driver.convoyResult = () => (typeof match.convoyResult === 'function' ? match.convoyResult() : match.report().data.convoy);
  driver.carts = () => (typeof match.carts === 'function' ? match.carts() : []);
  driver.convoyFrame = () => (typeof match.convoyFrame === 'function' ? match.convoyFrame() : null);
  return driver;
}
