import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { test } from 'node:test';
import { dist } from '../src/tactical/combat.js';
import { metres } from '../src/tactical/preparation/geometry.js';
import { createLivePreparation } from '../src/tactical/preparation/live.js';
import { createDefaultPlan, editPlan, plannerSnapshot } from '../src/tactical/preparation/plan.js';
import { createPreparedVauSession, replayPreparedVau } from '../src/tactical/preparation/session.js';
import { createVauPlanner, VAU_SLICE_TUNING } from '../src/tactical/preparation/vau.js';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { groupOf } from '../src/tactical/sim.js';

const context = (seed = 2, tuning = VAU_SLICE_TUNING) => createVauPlanner({ version: 1, id: 'dispatch', missionId: 'vau-convoy', seed }, tuning);
const makeDraft = (planner, ...edits) => {
  let result = createDefaultPlan(planner, { id: 'plan', name: 'O Vau' });
  for (const edit of edits) {
    result = editPlan(planner, result.plan, { version: 1, planId: result.plan.id, expectedRevision: result.plan.revision, edit });
    assert.ok(result.ok, result.code);
  }
  return result.plan;
};
const place = (tool, anchorId, groupId) => ({ kind: 'placeItem', tool, anchorId, groupId });
const roadSite = place('obstruction', 'obstruction-west', 'ursos');
const lane = place('withdrawalMark', 'withdrawal-grove', 'linces');
const laneStart = { kind: 'moveGroup', groupId: 'linces', at: { xDm: 480, yDm: 1550 } };
const activate = (item, group = 'ursos') => ({ version: 1, type: 'preparation', kind: 'activate', group,
  target: { kind: 'preparation', id: item.id } });
const advance = (game, until, limit = 5000) => {
  for (let i = 0; i < limit && !until() && !game.battle.over; i++) game.tick();
  assert.ok(until(), 'condition did not complete by tick ' + game.battle.tick);
};

test('the empty slice offers only two tools and preserves real G1.5b results on every column layout', () => {
  for (const seed of [1, 2, 3]) {
    const planner = context(seed), plan = makeDraft(planner);
    const game = createPreparedVauSession(planner, plan);
    const legacy = createVauSession({ seed, placement: planner.map.field.defaultBand(), convoy: true });
    assert.deepEqual(plannerSnapshot(planner, plan).frame.tools.map(tool => tool.kind), ['obstruction', 'withdrawalMark']);
    const fingerprints = [];
    for (const session of [game, legacy]) {
      const state = createHash('sha256');
      while (session.battle.tick < 3200 && !session.battle.over) {
        session.tick();
        state.update(JSON.stringify([session.battle.groups, session.battle.env.convoy.snapshot()]));
      }
      assert.equal(session.battle.tick, 3200);
      fingerprints.push(state.digest('hex'));
      assert.equal(session.convoyResult(), null);
      assert.ok(session.order({ type: 'retirar-bando' }).ok);
      advance(session, () => !!session.convoyResult());
    }
    assert.deepEqual(game.convoyResult(), legacy.convoyResult());
    assert.equal(fingerprints[0], fingerprints[1]);
    assert.deepEqual(game.battle.log, legacy.battle.log);
    assert.equal(game.convoyResult().cargo.filter(row => row.state.kind === 'delivered').length, 6);
  }
});

test('opening orders run in the simulator, and a manual override beats the pending advance', () => {
  const planner = context(), to = { xDm: 755, yDm: 1215 };
  const game = createPreparedVauSession(planner, makeDraft(planner,
    { kind: 'setOpening', groupId: 'ursos', opening: { kind: 'quietApproach', to } },
    { kind: 'setOpening', groupId: 'javalis', opening: { kind: 'advanceOnSignal', to } },
    { kind: 'setOpening', groupId: 'corvos', opening: { kind: 'advanceOnSignal', to } },
  ));
  game.tick();
  assert.equal(groupOf(game.battle, 'ursos').order.pace, 'furtivo');
  assert.equal(groupOf(game.battle, 'javalis').order.type, 'manter');
  assert.ok(game.order({ type: 'sinal' }).ok);
  assert.ok(game.order({ type: 'manter', group: 'javalis' }).ok);
  game.tick();
  assert.equal(groupOf(game.battle, 'corvos').order.type, 'mover');
  assert.equal(groupOf(game.battle, 'javalis').order.type, 'manter');
});

test('a marked withdrawal increases stride only for the assigned group and keeps the physical authorised exit', () => {
  const planner = context();
  const game = createPreparedVauSession(planner, makeDraft(planner, laneStart, lane));
  const control = createPreparedVauSession(planner, makeDraft(planner, laneStart));
  const invalid = { type: 'retirar', group: 'linces', exitId: 'roman-east' };
  assert.equal(game.order(invalid).ok, false);
  const order = { ...invalid, exitId: 'band-1' };
  const before = { ...groupOf(game.battle, 'linces') };
  for (const session of [game, control]) { assert.ok(session.order(order).ok); session.tick(); }
  const stride = session => dist(before, groupOf(session.battle, 'linces'));
  assert.ok(Math.abs(stride(game) / stride(control) - 1.15) < 1e-8);
  assert.equal(game.preparationFrame().items[0].state, 'active');
  advance(game, () => groupOf(game.battle, 'linces').left === 'retirou');
  const g = groupOf(game.battle, 'linces');
  assert.equal(g.left, 'retirou');
  assert.ok(g.y >= 190);
  assert.ok(Math.abs(g.x - 48) <= 2);
  assert.equal(game.preparationFrame().items[0].state, 'spent');
  assert.ok(game.order({ type: 'retirar-bando' }).ok);
  advance(game, () => !!game.convoyResult());
  assert.equal(game.convoyResult().groups.find(row => row.id === 'linces').exitId, 'band-1');
  assert.equal(game.convoyResult().cargo.filter(row => row.state.kind === 'secured').length, 0);
});

test('an armed obstruction slows one actual movement and ends after its fixed tick window', () => {
  const planner = context(), plan = makeDraft(planner, roadSite);
  const runtime = createLivePreparation(plan, planner.anchors, planner.mission.preparation);
  const at = metres(planner.anchors.find(anchor => anchor.id === roadSite.anchorId).at);
  const operator = { ...at, id: 'ursos', side: 'lusitanos', left: null, state: 'ativo', men: 5 };
  const battle = { over: null, tick: 20, groups: [operator], env: { los: () => true } };
  assert.ok(runtime.give(battle, activate(plan.items[0])).ok);
  runtime.beforeTick(battle);
  const first = { id: 'first', station: 101.9 };
  const next = runtime.cartMove(first, 102.1);
  assert.ok(Math.abs(next.station - 102.06) < 1e-10);
  assert.ok(runtime.cartMove({ id: 'second', station: 101.8 }, 102.1), 'uncommitted probes may not spend the effect');
  next.moved();
  assert.equal(runtime.cartMove({ id: 'second', station: 101.8 }, 102.1), undefined);
  battle.tick = 80;
  runtime.beforeTick(battle);
  assert.equal(runtime.cartMove({ ...first, station: 104 }, 105), undefined);
});

test('one authored road site slows the convoy and the other admits a real scout inspection', () => {
  const planner = context();
  const draft = makeDraft(planner, roadSite);
  const game = createPreparedVauSession(planner, draft);
  const approach = planner.map.field.roadAt(94);
  advance(game, () => game.convoyFrame().carts.some(cart => cart.id === 'forward' && cart.x >= approach.x), 900);
  assert.ok(game.order(activate(draft.items[0])).ok);
  advance(game, () => game.preparationFrame().items[0].reason === 'cartSlowed', 120);
  const during = game.convoyFrame().carts.find(cart => cart.id === 'forward').distanceTravelled;
  advance(game, () => game.preparationFrame().items[0].state === 'spent', 60);
  assert.ok(game.convoyFrame().carts.find(cart => cart.id === 'forward').distanceTravelled > during);
  assert.ok(game.order({ type: 'retirar-bando' }).ok);
  advance(game, () => !!game.convoyResult());
  const replay = replayPreparedVau(planner, game.replayRecord());
  advance(replay, () => !!replay.convoyResult());
  assert.deepEqual(replay.convoyResult(), game.convoyResult());
  assert.deepEqual(replay.preparationFrame(), game.preparationFrame());

  const east = createPreparedVauSession(planner, makeDraft(planner, place('obstruction', 'obstruction-east', 'lobos')));
  advance(east, () => east.preparationFrame().items[0].reason === 'scoutCleared', 1300);
  assert.ok(east.battle.log.some(entry => entry.side === 'romanos' && entry.intent === 'inspection'));
  assert.ok(east.preparationFrame().events.every(event => !Object.hasOwn(event, 'actorId')));
});

test('a Roman scout needs sight and uninterrupted local work, and hidden clearance has no remote cue', () => {
  const planner = context(), plan = makeDraft(planner, roadSite);
  const at = metres(planner.anchors.find(anchor => anchor.id === roadSite.anchorId).at);
  const operator = { x: 220, y: 155, id: 'ursos', side: 'lusitanos', left: null, state: 'ativo', men: 5 };
  const scout = { x: at.x + 2, y: at.y, id: 'scout', side: 'romanos', left: null, state: 'ativo', men: 3 };
  const env = { los: () => false };
  const a = createLivePreparation(plan, planner.anchors, planner.mission.preparation);
  const b = createLivePreparation(plan, planner.anchors, planner.mission.preparation);
  const concealed = { tick: 0, groups: [operator, scout], env };
  const absent = { tick: 0, groups: [operator], env };
  for (const tick of [0, 5, 10, 15, 20]) {
    concealed.tick = absent.tick = tick - 1;
    a.beforeTick(concealed); b.beforeTick(absent);
    concealed.tick = absent.tick = tick;
    const order = a.scoutOrder(concealed, scout, 5);
    if (tick < 20) assert.equal(order.type, 'manter');
    a.observe(concealed); b.observe(absent);
    assert.deepEqual(a.frame(concealed), b.frame(absent));
  }
  assert.deepEqual(a.give(concealed, activate(plan.items[0])), b.give(absent, activate(plan.items[0])));
  concealed.tick = absent.tick = 24;
  a.beforeTick(concealed); b.beforeTick(absent);
  Object.assign(operator, at);
  concealed.tick = absent.tick = 25;
  a.observe(concealed); b.observe(absent);
  assert.equal(a.frame(concealed).items[0].reason, 'markerCleared');
  assert.equal(b.frame(absent).items[0].state, 'ready');
  assert.equal(a.frame(concealed).events.some(event => Object.hasOwn(event, 'group')), false);
});

test('presentation and command refusals withhold unseen IDs and convoy metadata', () => {
  const planner = context(), game = createPreparedVauSession(planner, makeDraft(planner));
  const observed = game.observedGroups();
  const unseen = game.battle.groups.find(group => group.side === 'romanos' && !observed.includes(group));
  assert.ok(unseen);
  assert.equal(game.convoyFrame().encounterId, 'dispatch');
  assert.deepEqual(game.convoyFrame().carts, []);
  const order = { type: 'atacar', group: 'ursos', target: unseen.id };
  assert.deepEqual(game.order(order), game.order({ ...order, target: 'not-present' }));
  assert.equal(game.replayRecord(), null);
});

test('recorded orders replay to the same fixed-tick result and observable preparation history', () => {
  const planner = context();
  const plan = makeDraft(planner, laneStart, lane, roadSite);
  const game = createPreparedVauSession(planner, plan);
  const exit = { type: 'retirar', group: 'linces', exitId: 'band-1' };
  const refused = game.order({ ...exit, exitId: 'roman-east' }, 'refused');
  assert.equal(refused.ok, false);
  assert.equal(game.order(exit, 'refused'), refused);
  const accepted = game.order(exit, 'withdraw-selected');
  assert.ok(accepted.ok);
  assert.equal(game.order({ type: 'sinal' }, 'withdraw-selected'), accepted);
  advance(game, () => game.battle.tick === 200);
  assert.ok(game.order({ type: 'retirar-bando' }).ok);
  advance(game, () => !!game.convoyResult());
  const saved = JSON.parse(JSON.stringify(game.replayRecord()));
  assert.equal(saved.commands.length, 2);
  const replay = replayPreparedVau(planner, saved);
  assert.equal(replay.order({ type: 'sinal' }).code, 'readOnlyReplay');
  advance(replay, () => !!replay.convoyResult());
  assert.deepEqual(replay.convoyResult(), game.convoyResult());
  assert.deepEqual(replay.preparationFrame(), game.preparationFrame());
  assert.deepEqual(replay.battle.log, game.battle.log);
  assert.throws(() => replayPreparedVau(planner, { ...saved, commands: [...saved.commands].reverse() }), /invalidReplay/);
});

test('the existing centre-cart pickup still secures exactly one mounted bundle through a real exit', () => {
  const planner = context();
  const game = createPreparedVauSession(planner, makeDraft(planner));
  advance(game, () => game.battle.tick === 1150);
  const cart = game.convoyFrame().carts.find(cart => cart.id === 'centre');
  assert.ok(cart);
  const enemies = game.observedGroups().filter(row => row.side === 'romanos' && row.left === null)
    .sort((a, b) => dist(a, cart) - dist(b, cart));
  assert.ok(game.order({ type: 'sinal' }).ok);
  for (const [i, id] of ['lobos', 'javalis', 'corvos', 'linces'].entries()) {
    assert.ok(game.order({ type: 'atacar', group: id, target: enemies[i % 2].id }).ok);
  }
  const order = (kind, target) => game.order({ type: 'convoy', group: 'ursos', kind, target });
  assert.ok(order('immobilise', { kind: 'cart', id: cart.id }).ok);
  advance(game, () => game.convoyFrame().carts.some(row => row.id === 'centre' && row.immobilised), 750);
  assert.ok(order('pickup', { kind: 'cargo', id: 'centre-1' }).ok);
  advance(game, () => game.convoyFrame().carriedCargo.some(row => row.id === 'centre-1'), 300);
  assert.equal(game.battle.env.convoy.speedMultiplier('ursos'), 0.75);
  assert.ok(game.order({ type: 'retirar-bando' }).ok);
  advance(game, () => !!game.convoyResult());
  assert.equal(game.convoyResult().cargo.filter(row => row.state.kind === 'secured').length, 1);
  assert.ok(game.convoyResult().groups.find(row => row.id === 'ursos').exitId);
  assert.ok(game.convoyResult().groups.some(row => row.side === 'romanos' && row.survivors > 0));
});
