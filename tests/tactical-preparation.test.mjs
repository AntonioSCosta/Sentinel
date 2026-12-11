import assert from 'node:assert/strict';
import { test } from 'node:test';
import { radius } from '../src/tactical/combat.js';
import { cartDistance, cartPoint, crossedDeliveryGate } from '../src/tactical/convoy-traffic.js';
import { vauVariant } from '../src/tactical/maps/vau-field.js';
import { makeNav } from '../src/tactical/nav.js';
import { anchorFits, canReach, fitsOnField, metres } from '../src/tactical/preparation/geometry.js';
import { createDefaultPlan, createPlanner, editPlan, plannerSnapshot, readPlan,
  resolvePlan, validatePreparationOrder } from '../src/tactical/preparation/plan.js';
import { createVauPlanner, VAU_PREPARATION_TUNING } from '../src/tactical/preparation/vau.js';
import { createVauSession } from '../src/tactical/proto/session-vau.js';
import { KINDS, lineDist } from '../src/tactical/terrain.js';

const dispatch = (seed = 2) => ({ version: 1, id: 'field-trial', seed, missionId: 'vau-convoy' });
const planner = createVauPlanner(dispatch());
const baseline = createDefaultPlan(planner, { id: 'default-plan', name: 'O Vau opening' });
const edit = (plan, change, context = planner) => editPlan(context, plan, {
  version: 1, planId: plan.id, expectedRevision: plan.revision, edit: change,
});
const place = (tool, anchorId, groupId) => ({ kind: 'placeItem', tool, anchorId, groupId });
const refusal = code => ({ ok: false, code });

test('the default draft launches as the existing seven groups in simulation order and spends zero points', () => {
  assert.ok(baseline.ok);
  const { field } = planner.map;
  assert.deepEqual(baseline.launch.placement, field.defaultBand());
  assert.ok(baseline.launch.openings.every(group => group.opening.kind === 'hold'));
  assert.equal(baseline.launch.placement.reduce((total, group) => total + group.men, 0), 35);
  assert.deepEqual(plannerSnapshot(planner, baseline.plan).frame.budget, { total: 5, used: 0, remaining: 5, maxItems: 3 });
  assert.ok(Object.isFrozen(baseline.plan.groups[0].at));

  function run(placement) {
    const session = createVauSession({ seed: baseline.launch.seed, placement, convoy: true });
    assert.equal(session.battle.groups.filter(row => row.side === 'romanos').reduce((n, row) => n + row.men, 0), 66);
    for (let i = 0; i < 700; i++) session.tick();
    assert.ok(session.order({ type: 'retirar-bando' }).ok);
    for (let i = 0; i < 1200 && !session.convoyResult(); i++) session.tick();
    assert.ok(session.convoyResult());
    return { result: session.convoyResult(), orders: session.battle.log };
  }
  assert.deepEqual(run(baseline.launch.placement), run(field.defaultBand()));
});

test('saved plans round-trip and the public frame does not depend on the private seed', () => {
  const laid = edit(baseline.plan, place('screen', 'screen-grove', 'javalis'));
  const opening = { kind: 'quietApproach', to: { xDm: 851, yDm: 1122 } };
  const changed = edit(laid.plan, { kind: 'setOpening', groupId: 'javalis', opening });
  assert.ok(changed.ok);
  const reloaded = createVauPlanner(JSON.parse(JSON.stringify(dispatch())));
  assert.deepEqual(readPlan(reloaded, JSON.stringify(changed.plan)), changed);
  const reordered = structuredClone(changed.plan);
  reordered.groups.reverse();
  assert.deepEqual(resolvePlan(reloaded, reordered), changed);
  const frame = plannerSnapshot(reloaded, changed.plan).frame;
  assert.deepEqual(JSON.parse(JSON.stringify(frame)), frame);
  for (const seed of [1, 3]) {
    assert.deepEqual(plannerSnapshot(createVauPlanner(dispatch(seed)), changed.plan).frame, frame);
  }
  for (const key of ['seed', 'variant', 'launch', 'carts', 'cargo', 'romanos']) assert.equal(Object.hasOwn(frame, key), false);
  assert.deepEqual(readPlan(reloaded, '{'), refusal('invalidJson'));
  assert.deepEqual(readPlan(reloaded, JSON.stringify({ ...changed.plan, version: 9 })), refusal('unsupportedVersion'));
  assert.deepEqual(resolvePlan(reloaded, { ...changed.plan, seed: 2 }), refusal('invalidPlan'));
  assert.deepEqual(resolvePlan(reloaded, { ...changed.plan, dispatchId: 'different-briefing' }), refusal('unknownDispatch'));
  assert.deepEqual(resolvePlan(reloaded, { ...changed.plan, map: { ...changed.plan.map, version: 'old' } }), refusal('incompatibleMission'));
});

test('edits are atomic, enforce roles and spending, and refund the removed item', () => {
  const plan = baseline.plan;
  const obstruction = edit(plan, place('obstruction', 'obstruction-west', 'ursos'));
  assert.ok(obstruction.ok);
  assert.deepEqual(edit(plan, place('obstruction', 'obstruction-west', 'fundeiros')), refusal('wrongRole'));
  assert.deepEqual(edit(plan, place('screen', 'screen-grove', 'linces')), refusal('requiresStartingPosition'));
  assert.deepEqual(edit(obstruction.plan, place('falseTrail', 'false-trail-west', 'ursos')), refusal('groupAlreadyAssigned'));
  assert.deepEqual(edit(obstruction.plan, place('obstruction', 'obstruction-east', 'lobos')), refusal('duplicateKind'));
  const full = edit(obstruction.plan, place('withdrawalMark', 'withdrawal-grove', 'linces'));
  assert.ok(full.ok);
  assert.equal(full.points, 5);
  assert.deepEqual(edit(full.plan, place('slingPosition', 'sling-ridge', 'fundeiros')), refusal('budgetExceeded'));
  assert.equal(full.plan.items.length, 2);
  assert.equal(plan.items.length, 0);
  const removed = edit(full.plan, { kind: 'removeItem', itemId: obstruction.plan.items[0].id });
  assert.equal(removed.points, 2);
  assert.equal(removed.plan.items[0].id, full.plan.items[1].id);
  assert.deepEqual(editPlan(planner, removed.plan, {
    version: 1, planId: plan.id, expectedRevision: 0,
    edit: { kind: 'removeItem', itemId: removed.plan.items[0].id },
  }), refusal('stalePlan'));
  const imported = structuredClone(removed.plan);
  imported.items[0].id = 'prep-' + (imported.revision + 1);
  const withNewItem = edit(imported, place('screen', 'screen-grove', 'javalis'));
  assert.ok(withNewItem.ok);
  assert.equal(new Set(withNewItem.plan.items.map(item => item.id)).size, 2);

  const limits = createVauPlanner(dispatch(), { ...VAU_PREPARATION_TUNING, budget: 9, maxItems: 1 });
  assert.deepEqual(edit(obstruction.plan, place('withdrawalMark', 'withdrawal-grove', 'linces'), limits), refusal('itemLimit'));
  const cheaper = structuredClone(VAU_PREPARATION_TUNING);
  cheaper.tools.obstruction.cost = 2;
  cheaper.tools.obstruction.effect.slowTicks = 55;
  const tuned = createVauPlanner(dispatch(), cheaper);
  const result = edit(plan, place('obstruction', 'obstruction-west', 'ursos'), tuned);
  assert.equal(result.points, 2);
  assert.equal(result.launch.tuning.tools.obstruction.effect.slowTicks, 55);
  assert.equal(VAU_PREPARATION_TUNING.tools.obstruction.effect.slowTicks, 60);
  cheaper.tools.obstruction.effect.speedFactor = 1.1;
  assert.throws(() => createVauPlanner(dispatch(), cheaper), /Invalid preparation tool: obstruction/);
});

test('malformed placement, injected stats, overlapping groups and duplicate IDs fail launch validation', () => {
  const draft = () => structuredClone(baseline.plan);
  const checkGroup = (alter, code) => {
    const plan = draft();
    alter(plan.groups);
    assert.deepEqual(resolvePlan(planner, plan), refusal(code));
  };
  checkGroup(groups => { groups[0].at.xDm = -1; }, 'invalidDeployment');
  checkGroup(groups => { groups[0].at.xDm = 18.2; }, 'invalidGroup');
  checkGroup(groups => { groups[0].hidden = true; }, 'invalidGroup');
  checkGroup(groups => { groups[0].id = 'roman-scout'; }, 'unknownGroup');
  checkGroup(groups => { groups[1].id = groups[0].id; }, 'duplicateGroup');
  checkGroup(groups => { groups[1].at = groups[0].at; }, 'groupOverlap');
  checkGroup(groups => { groups[0].opening = { kind: 'advanceOnSignal', to: { xDm: 2400, yDm: 1800 } }; }, 'blockedOpening');
  const a = edit(baseline.plan, place('screen', 'screen-grove', 'javalis'));
  const b = edit(a.plan, place('slingPosition', 'sling-ridge', 'fundeiros'));
  const conflict = structuredClone(b.plan);
  conflict.items[1].id = conflict.items[0].id;
  assert.deepEqual(resolvePlan(planner, conflict), refusal('duplicateItem'));
});

test('activation validates a typed reference to an assigned manual preparation', () => {
  const chosen = edit(baseline.plan, place('falseTrail', 'false-trail-west', 'linces'));
  const order = { version: 1, type: 'preparation', kind: 'activate', group: 'linces',
    target: { kind: 'preparation', id: chosen.plan.items[0].id } };
  assert.deepEqual(validatePreparationOrder(chosen.plan, order), { ok: true });
  assert.deepEqual(validatePreparationOrder(chosen.plan, { ...order, version: 2 }), refusal('unsupportedVersion'));
  assert.deepEqual(validatePreparationOrder(chosen.plan, { ...order, target: { ...order.target, kind: 'cart' } }), refusal('invalidOrder'));
  assert.deepEqual(validatePreparationOrder(chosen.plan, { ...order, group: 'romanos' }), refusal('unavailableItem'));
  const passive = edit(baseline.plan, place('screen', 'screen-grove', 'javalis'));
  assert.deepEqual(validatePreparationOrder(passive.plan, { ...order, group: 'javalis' }), refusal('unavailableItem'));
});

test('anchors clear the moving draft teams, preserve shoulder access and lead to existing gates', () => {
  const { map, anchors } = planner, { field } = map;
  assert.equal(new Set(anchors.map(anchor => anchor.kind)).size, 5);
  assert.equal(anchors.length, 10);
  const obstruction = anchors.filter(anchor => anchor.kind === 'obstruction');
  for (const anchor of obstruction) {
    const { fromDm, toDm } = anchor.road;
    const cart = { ...field.roadAt((fromDm + toDm) / 20), footprint: map.route.footprint };
    const operator = metres(anchor.at);
    const standOff = cart.footprint.width / 2 + radius(5) + 0.35;
    const shoulder = [-standOff, standOff].map(side => cartPoint(cart, 0, side))
      .sort((a, b) => Math.hypot(a.x - operator.x, a.y - operator.y) - Math.hypot(b.x - operator.x, b.y - operator.y))[0];
    assert.ok(fitsOnField(field, shoulder, radius(5)));
    assert.ok(canReach(field, operator, shoulder, 5));
    assert.ok(field.los(shoulder, cart));
  }
  for (const anchor of anchors.filter(anchor => anchor.laneEnd)) {
    assert.ok(anchorFits(map, anchor, radius(5)));
    assert.equal(anchorFits(map, { ...anchor, exitId: 'roman-east' }, radius(5)), false);
    assert.equal(anchorFits(map, { ...anchor, at: anchor.laneEnd, laneEnd: anchor.at }, radius(5)), false);
  }
  const nearFord = { ...obstruction[0], at: { xDm: 1100, yDm: 1125 }, road: { fromDm: 1320, toDm: 1410 } };
  assert.equal(anchorFits(map, nearFord, radius(5)), false);
  const cartCorridor = { ...obstruction[0], at: { xDm: 871, yDm: 967 } };
  assert.equal(anchorFits(map, cartCorridor, radius(5)), false);

  const pointOf = anchors.map(anchor => ({
    anchor, at: metres(anchor.at), lane: anchor.laneEnd && [metres(anchor.at), metres(anchor.laneEnd)],
  }));
  const seeds = [1, 2, 3];
  assert.equal(new Set(seeds.map(vauVariant)).size, 3);
  for (const seed of seeds) {
    const session = createVauSession({ seed, placement: baseline.launch.placement, convoy: true });
    const snapshot = () => session.battle.env.convoy.snapshot();
    const gate = field.exitGates.romanos.find(exit => exit.id === 'roman-east');
    let previous = snapshot(), deliveries = 0;
    for (let i = 0; i < 4200 && deliveries < 6; i++) {
      const events = session.tick(), current = snapshot();
      for (const cart of current.carts) {
        if (cart.delivered) continue;
        for (const { anchor, at, lane } of pointOf) {
          const extent = anchor.radiusDm / 10;
          const cartRadius = Math.hypot(Math.max(cart.footprint.front, cart.footprint.rear), cart.footprint.width / 2);
          const clearance = lane ? lineDist(cart.x, cart.y, lane).d - cartRadius : cartDistance(cart, at);
          assert.ok(clearance >= extent, anchor.id + ' overlaps cart ' + cart.id);
        }
      }
      for (const entry of events.filter(event => event.type === 'cargo' && event.kind === 'delivered')) {
        assert.equal(entry.exitId, gate.id);
        assert.ok(crossedDeliveryGate(previous.carts.find(cart => cart.id === entry.cartId),
          current.carts.find(cart => cart.id === entry.cartId), gate));
        deliveries++;
      }
      previous = current;
    }
    assert.equal(deliveries, 6, 'seed ' + seed);
  }
});

test('a synthetic second map reuses the same planner and rejects blocked or conflicting footprints', () => {
  const w = 42, h = 34;
  const terrain = { w, h, slopeAt: () => 0, kindNameAt: (x, y) => x >= 19 && x <= 23 ? 'granito'
    : (x < 6 && y < 8 ? 'agua' : 'prado') };
  terrain.kindAt = (x, y) => KINDS[terrain.kindNameAt(x, y)];
  const nav = makeNav(terrain);
  const field = {
    FIELD: { w, h }, map: terrain, nav,
    canPlace: (x, y) => nav.passable(x, y), startsHidden: () => true,
    exitGates: { lusitanos: [] },
    defaultBand: () => [{ id: 'south', role: 'guerreiro', men: 5, x: 32, y: 12 },
      { id: 'north', role: 'guerreiro', men: 5, x: 12, y: 12 }],
  };
  const map = { id: 'fixture', version: 'fixture-1', field, anchors: [
    { id: 'cover', kind: 'screen', at: { xDm: 120, yDm: 120 }, radiusDm: 30 },
    { id: 'cue-near-cover', kind: 'falseTrail', at: { xDm: 130, yDm: 140 }, radiusDm: 30 },
  ] };
  const context = createPlanner({ map, mission: { id: 'fixture-raid', rulesetVersion: 'fixture-rules-1',
    briefing: [], preparation: VAU_PREPARATION_TUNING }, dispatch: { ...dispatch(), missionId: 'fixture-raid' } });
  const { plan } = createDefaultPlan(context, { id: 'fixture-plan', name: 'Detached map' });
  assert.deepEqual(plannerSnapshot(context, plan).frame.tools.map(tool => tool.kind), ['screen', 'falseTrail']);
  assert.deepEqual(edit(plan, place('falseTrail', 'cue-near-cover', 'south'), context), refusal('blockedAnchor'));
  assert.deepEqual(edit(plan, { kind: 'setOpening', groupId: 'south',
    opening: { kind: 'advanceOnSignal', to: { xDm: 120, yDm: 120 } } }, context), refusal('blockedOpening'));
  const draft = edit(plan, place('screen', 'cover', 'north'), context);
  assert.ok(draft.ok);
  assert.deepEqual(edit(draft.plan, place('falseTrail', 'cue-near-cover', 'south'), context), refusal('anchorOverlap'));
  assert.equal(fitsOnField(field, { x: 6.2, y: 7.5 }, radius(5)), false);
  assert.throws(() => createPlanner({ ...context, map: { ...map, anchors: [...map.anchors, map.anchors[0]] } }),
    /Invalid preparation anchor/);
});
