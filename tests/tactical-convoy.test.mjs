import assert from 'node:assert/strict';
import { test } from 'node:test';
import { convoyPresentationFrame } from '../src/tactical/convoy-presentation.js';
import { createVauConvoySetup } from '../src/tactical/convoy-scenario.js';
import { createConvoy } from '../src/tactical/convoy.js';

const cart = id => ({ kind: 'cart', id });
const cargo = id => ({ kind: 'cargo', id });
const action = (actorId, kind, target) => ({ actorId, kind, target });

function fixture(options = {}) {
  const setup = createVauConvoySetup({ seed: 2, encounterId: 'fixture', timings: {
    immobilise: 2, pickup: 2, destroy: 1, secureCart: 2, recover: 2,
  }, ...options });
  const convoy = createConvoy(setup);
  const groups = setup.roster.map(group => ({ ...group, state: 'ativo', left: null, engaged: false, hidden: false }));
  const band = groups.filter(group => group.side === 'lusitanos');
  const romans = groups.filter(group => group.side === 'romanos');
  let tick = 0;
  const step = (commands = [], facts = {}) => convoy.applyTick({
    tick: ++tick, groups, commands, stationaryCartIds: ['forward'], canInteract: () => true, ...facts,
  });
  const state = id => convoy.snapshot().cargo.find(bundle => bundle.id === id).state;
  const leave = (group, exitId = 'band-1') => {
    group.left = 'retirou';
    return { groupId: group.id, exitId };
  };
  return { setup, convoy, groups, band, romans, step, state, leave };
}

test('three seeded layouts keep the existing rosters, fit data and stable bundle identities', () => {
  for (const [seed, expected] of [[1, [16.05, -18.60, -52.75]], [2, [4.40, -29.95, -66.10]], [3, [3.90, -23.95, -52.10]]]) {
    const { setup } = fixture({ seed });
    const total = side => setup.roster.filter(group => group.side === side).reduce((n, group) => n + group.men, 0);
    assert.deepEqual([total('romanos'), total('lusitanos')], [66, 35]);
    assert.deepEqual(setup.carts.map(c => c.id), ['forward', 'centre', 'rear']);
    assert.deepEqual(setup.carts.map(c => Number(c.station.toFixed(2))), expected);
    for (const c of setup.carts) assert.deepEqual(c.footprint, { rear: 1.45, front: 3.65, width: 2 });
    assert.equal(new Set(setup.manifest.map(b => b.id)).size, 6);
    assert.ok(Object.isFrozen(setup.manifest[0]) && Object.isFrozen(setup.tuning.thresholds.major));
  }
  assert.throws(() => fixture({ timings: { pickup: 0 } }), /duration/);
  assert.throws(() => fixture({ grades: { success: { bundles: 5 } } }), /ordered/);
  assert.throws(() => createConvoy({ rulesetVersion: 'other' }), /ruleset/);
});

test('typed commands reject wrong targets, moving carts, hidden actors and invalid roles', () => {
  const { convoy, band, romans, step } = fixture();
  band[1].hidden = true;
  step([
    action(band[0].id, 'pickup', cart('forward')),
    action(band[0].id, 'pickup', cargo('rear-1')),
    action(band[1].id, 'pickup', cargo('forward-1')),
    action(romans[0].id, 'pickup', cargo('forward-1')),
    action(band.at(-1).id, 'immobilise', cart('centre')),
  ]);
  assert.deepEqual(convoy.snapshot().actions, []);
});

test('cart-level lock keeps starts ordered and duplicate pickup keeps its timer', () => {
  const { convoy, band, step, state } = fixture();
  const first = action(band[0].id, 'pickup', cargo('forward-1'));
  const second = action(band[1].id, 'destroy', cargo('forward-2'));
  step([first, second]);
  assert.equal(convoy.snapshot().actions.length, 1);
  step([first, second], { stationaryCartIds: [] });
  assert.deepEqual(state('forward-1'), { kind: 'carried', groupId: band[0].id });
  assert.equal(state('forward-2').kind, 'onCart');
  assert.equal(convoy.speedMultiplier(band[0].id), 0.75);
  assert.equal(convoy.speedMultiplier(band[1].id), 1);
  step([action(band[0].id, 'pickup', cargo('forward-2'))]);
  assert.equal(convoy.snapshot().actions.length, 0);
});

test('contest, combat and replacement reset the interaction timer', () => {
  const { convoy, band, step, state } = fixture({ timings: { pickup: 3 } });
  const first = action(band[0].id, 'pickup', cargo('forward-1'));
  step([first]);
  step([], { canInteract: () => false });
  step([first]);
  assert.equal(convoy.snapshot().actions[0].ticks, 1);
  band[0].engaged = true;
  step();
  assert.equal(convoy.snapshot().actions.length, 0);
  band[0].engaged = false;
  step([first]);
  step([action(band[0].id, 'cancel')]);
  step([first]);
  step();
  assert.equal(state('forward-1').kind, 'onCart');
  step();
  assert.equal(state('forward-1').kind, 'carried');
});

test('immobilisation survives abandonment and Roman control recovery', () => {
  const { convoy, band, romans, step, state } = fixture();
  step([action(band[0].id, 'immobilise', cart('centre'))]);
  step();
  step([], { abandonedCartIds: ['centre'] });
  const centre = () => convoy.snapshot().carts[1];
  assert.equal(centre().control, 'abandoned');
  step([action(romans[0].id, 'secureCart', cart('centre'))]);
  step();
  assert.equal(centre().control, 'roman');
  assert.equal(centre().immobilised, true);
  step([action(band[0].id, 'destroy', cargo('centre-1'))]);
  assert.equal(state('centre-1').kind, 'destroyed');
});

test('explicit drop and rout release the speed penalty and allow Roman recovery', () => {
  const { convoy, band, romans, step, state } = fixture();
  step([action(band[0].id, 'pickup', cargo('forward-1'))]);
  step();
  step([action(band[0].id, 'drop'), action(romans[0].id, 'recover', cargo('forward-1'))]);
  assert.equal(convoy.speedMultiplier(band[0].id), 1);
  step([action(band[1].id, 'pickup', cargo('forward-2'))]);
  assert.equal(state('forward-1').kind, 'romanRecovered');
  step();
  const last = { x: band[1].x, y: band[1].y };
  band[1].state = 'debandada';
  band[1].x += 2;
  step();
  assert.deepEqual(state('forward-2'), { kind: 'dropped', position: last });
  assert.equal(convoy.speedMultiplier(band[1].id), 1);
});

test('a carrier needs real exit evidence and an active group to secure cargo', () => {
  const { groups, convoy, band, state, step, leave } = fixture();
  step([action(band[0].id, 'pickup', cargo('forward-1'))]);
  step();
  band[0].state = 'debandada';
  const evidence = leave(band[0]);
  assert.throws(() => convoy.applyTick({ tick: 3, groups, orderlyExits: [evidence] }), /withdrawal evidence/);
  convoy.applyTick({ tick: 3, groups });
  assert.equal(state('forward-1').kind, 'dropped');
});

test('the raid freezes exactly one result, credits secured and destroyed bundles, and preserves escort survivors', () => {
  function raid() {
    const { convoy, band, romans, step, leave } = fixture();
    step([action(band[0].id, 'pickup', cargo('forward-1'))]);
    step();
    step([action(band[1].id, 'destroy', cargo('forward-2'))]);
    romans[0].men--;
    band[1].men--;
    const events = step([], { orderlyExits: band.map(group => leave(group)) });
    assert.equal(events.filter(e => e.type === 'convoyFinished').length, 1);
    const result = convoy.result();
    assert.equal(result.grade, 'success');
    assert.equal(result.cargo.filter(c => c.state.kind === 'secured').length, 1);
    assert.equal(result.cargo.filter(c => c.state.kind === 'destroyed').length, 1);
    assert.equal(result.groups.filter(g => g.side === 'romanos').reduce((n, g) => n + g.survivors, 0), 65);
    assert.ok(result.groups.every(g => g.initial === g.dead + g.survivors));
    assert.throws(() => { result.cargo[0].state.kind = 'unclaimed'; }, TypeError);
    assert.deepEqual(step(), []);
    assert.equal(convoy.result(), result);
    return result;
  }
  assert.deepEqual(raid(), raid());
});

test('frozen tuning controls thresholds and durations and there is no time-based finish', () => {
  const { convoy, band, step, leave } = fixture({
    timings: { destroy: 2 }, grades: { major: { bundles: 1, withdrawn: 1 }, success: { bundles: 1, withdrawn: 1 } },
  });
  for (let t = 0; t < 3100; t++) step();
  assert.equal(convoy.result(), null);
  const order = action(band[0].id, 'destroy', cargo('forward-1'));
  step([order]);
  assert.equal(convoy.snapshot().cargo[0].state.kind, 'onCart');
  step();
  step([], { orderlyExits: band.map(group => leave(group)) });
  assert.equal(convoy.result().grade, 'major');
});

test('no denial produces withdrawal and a rout with abandoned cargo produces failure', () => {
  const safe = fixture();
  safe.step([], { orderlyExits: safe.band.map(group => safe.leave(group)) });
  assert.equal(safe.convoy.result().grade, 'withdrawal');
  const failed = fixture();
  for (const group of failed.groups) group.state = 'debandada';
  failed.step();
  assert.equal(failed.convoy.result().grade, 'failure');
  assert.ok(failed.convoy.result().cargo.every(c => c.state.kind === 'unclaimed'));
});

test('presentation is immutable JSON with pinned art and only explicitly visible carts', () => {
  const { setup, convoy } = fixture();
  const snapshot = convoy.snapshot();
  const hidden = convoyPresentationFrame(setup, snapshot);
  assert.deepEqual(hidden.carts, []);
  assert.deepEqual(hidden.looseCargo, []);
  assert.deepEqual(hidden.carriedCargo, []);

  const frame = convoyPresentationFrame(setup, snapshot, { cartIds: ['centre', 'unknown'] });
  assert.deepEqual(JSON.parse(JSON.stringify(frame)), frame);
  assert.equal(frame.version, 1);
  assert.deepEqual(frame.assets, {
    commit: 'b44d7dbe391c1a96d33472330f58b9ad27e6dbd1',
    manifestPath: 'assets/roman-logistics/manifest.json',
  });
  const cart = setup.carts[1];
  assert.deepEqual(cart.footprint, { rear: 1.45, front: 3.65, width: 2 });
  assert.deepEqual(frame.carts, [{
    id: cart.id, x: cart.x, y: cart.y, facing: cart.facing, control: 'roman', immobilised: false,
    moving: false, distanceTravelled: 0,
    bundles: [
      { id: 'centre-1', type: 'provisions', quantity: 1 },
      { id: 'centre-2', type: 'equipment', quantity: 1 },
    ],
  }]);
  assert.throws(() => { frame.carts[0].bundles[0].quantity = 99; }, TypeError);
  assert.deepEqual(convoy.snapshot(), snapshot);
});

test('presentation reflects the ledger and filters carried, dropped and terminal bundles', () => {
  const { setup, convoy, band, step } = fixture();
  const visibility = { cartIds: ['forward'], groupIds: [band[0].id], looseCargoIds: ['forward-1', 'forward-2'] };
  const first = action(band[0].id, 'pickup', cargo('forward-1'));
  step([first]);
  step();
  const carried = convoyPresentationFrame(setup, convoy.snapshot(), visibility);
  assert.deepEqual(carried.carts[0].bundles.map(b => b.id), ['forward-2']);
  assert.deepEqual(carried.carriedCargo, [
    { id: 'forward-1', type: 'provisions', quantity: 1, groupId: band[0].id },
  ]);
  assert.deepEqual(convoyPresentationFrame(setup, convoy.snapshot(), { cartIds: ['forward'] }).carriedCargo, []);
  assert.deepEqual(carried.looseCargo, []);

  step([action(band[0].id, 'drop'), action(band[1].id, 'destroy', cargo('forward-2'))],
    { abandonedCartIds: ['forward'] });
  const dropped = convoyPresentationFrame(setup, convoy.snapshot(), visibility);
  assert.equal(dropped.carts[0].control, 'abandoned');
  assert.deepEqual(dropped.carts[0].bundles, []);
  assert.deepEqual(dropped.carriedCargo, []);
  assert.deepEqual(dropped.looseCargo, [
    { id: 'forward-1', type: 'provisions', quantity: 1, x: band[0].x, y: band[0].y },
  ]);
  assert.deepEqual(convoyPresentationFrame(setup, convoy.snapshot(), { cartIds: ['forward'] }).looseCargo, []);
});
