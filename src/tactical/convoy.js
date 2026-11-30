import { canWorkCargo } from './cargo.js';
import { CONVOY_RULESET, freezeData } from './convoy-scenario.js';

const aliveOnField = group => group.left === null && group.state === 'ativo';
const disposition = group => {
  if (!group.men) return 'dead';
  if (group.left === 'fugiu' || group.state === 'debandada') return 'fled';
  if (group.left === 'retirou') return 'withdrawn';
  if (group.left === 'escapou') return 'escaped';
  return 'onField';
};

function gradeOf(thresholds, denied, withdrawn) {
  for (const grade of ['major', 'success', 'limited', 'withdrawal']) {
    const minimum = thresholds[grade];
    if (withdrawn >= minimum.withdrawn && denied >= (minimum.bundles ?? 0)) return grade;
  }
  return 'failure';
}

/**
 * Optional O Vau rules. The tactical simulation owns the clock, movement and combat.
 * Call applyTick after combat with ordered commands and authoritative interaction/exit facts.
 * canInteract(actor, target, kind) must enforce reach, visibility and local contest rules.
 * An orderly exit is evidence from the future crossing adapter, not a player command.
 */
export function createConvoy(setup, { moveTraffic } = {}) {
  if (setup?.rulesetVersion !== CONVOY_RULESET) throw new Error('Unsupported convoy ruleset');
  const { timing, thresholds, carryingSpeed } = setup.tuning;
  const carts = new Map(setup.carts.map(cart => [cart.id, { ...cart, control: 'roman', immobilised: false }]));
  const cargo = new Map(setup.manifest.map(bundle => [bundle.id, { ...bundle, state: { kind: 'onCart', cartId: bundle.cartId } }]));
  const actors = new Map(setup.roster.map(group => [group.id, group]));
  const exits = new Set(setup.exits.withdrawal.map(exit => exit.id));
  const withdrawn = new Map();
  const actions = new Map();
  const lastPosition = new Map(setup.roster.map(({ id, x, y }) => [id, { x, y }]));
  let tick = 0, result = null;

  const carriedBy = id => [...cargo.values()].find(bundle => bundle.state.kind === 'carried' && bundle.state.groupId === id);
  const setState = (bundle, state, events) => {
    bundle.state = state;
    events.push({ type: 'cargo', bundleId: bundle.id, ...state });
  };
  const resolveTarget = ref => {
    if (ref?.kind === 'cart') {
      const cart = carts.get(ref.id);
      return cart && { cart, lock: `cart:${cart.id}` };
    }
    if (ref?.kind === 'cargo') {
      const bundle = cargo.get(ref.id);
      if (!bundle) return null;
      const cart = bundle.state.kind === 'onCart' ? carts.get(bundle.state.cartId) : null;
      return { bundle, cart, lock: cart ? `cart:${cart.id}` : `cargo:${bundle.id}` };
    }
    return null;
  };

  function legal(command, group, canInteract, stationary) {
    const { kind, target } = command;
    if (!group || !canWorkCargo(group)) return null;
    const resolved = resolveTarget(target);
    if (!resolved) return null;
    const { cart, bundle } = resolved;
    if (cart?.delivered) return null;
    const stopped = cart && (cart.immobilised || cart.control === 'abandoned' || stationary.has(cart.id));
    const lusitanian = group.side === 'lusitanos';
    const availableBundle = bundle && (bundle.state.kind === 'dropped' || stopped);
    const allowed = {
      immobilise: lusitanian && group.role === 'guerreiro' && cart && !bundle && !cart.immobilised,
      pickup: lusitanian && availableBundle && !carriedBy(group.id),
      destroy: lusitanian && availableBundle,
      secureCart: !lusitanian && cart && !bundle && cart.control === 'abandoned',
      recover: !lusitanian && bundle?.state.kind === 'dropped',
    };
    return Object.hasOwn(timing, kind) && allowed[kind] && canInteract(group, target, kind) ? resolved : null;
  }

  function complete(action, target, events) {
    const { cart, bundle } = target;
    switch (action.kind) {
      case 'immobilise': cart.immobilised = true; break;
      case 'secureCart': cart.control = 'roman'; break;
      case 'pickup': setState(bundle, { kind: 'carried', groupId: action.actorId }, events); break;
      case 'destroy': setState(bundle, { kind: 'destroyed' }, events); break;
      case 'recover': setState(bundle, { kind: 'romanRecovered' }, events); break;
    }
    events.push({ type: 'interactionCompleted', actorId: action.actorId, kind: action.kind, target: action.target });
  }

  function finalise(groups, events) {
    for (const bundle of cargo.values()) {
      const state = bundle.state;
      if (state.kind === 'onCart') {
        const held = carts.get(state.cartId).control === 'roman';
        setState(bundle, { kind: held ? 'romanHeld' : 'unclaimed', cartId: state.cartId }, events);
      } else if (state.kind === 'dropped' || state.kind === 'carried') {
        setState(bundle, { kind: 'unclaimed' }, events);
      }
    }
    const groupRows = [...actors.keys()].map(id => {
      const group = groups.get(id), { men: initial, side } = actors.get(id);
      const status = disposition(group);
      return { id, side, initial, dead: initial - group.men, survivors: group.men, status,
        ...(withdrawn.has(id) ? { exitId: withdrawn.get(id) } : {}) };
    });
    const cargoRows = [...cargo.values()];
    const denied = cargoRows.filter(bundle => ['secured', 'destroyed'].includes(bundle.state.kind)).length;
    const menWithdrawn = groupRows.reduce((n, group) => n + (group.side === 'lusitanos' && group.exitId ? group.survivors : 0), 0);
    result = freezeData(structuredClone({
      contractVersion: 1, rulesetVersion: setup.rulesetVersion, encounterId: setup.encounterId, seed: setup.seed,
      finishTick: tick, finishReason: 'noActiveLusitanians', grade: gradeOf(thresholds, denied, menWithdrawn),
      tuning: setup.tuning, groups: groupRows, cargo: cargoRows,
    }));
    actions.clear();
    events.push({ type: 'convoyFinished', result });
  }

  function applyTick({ tick: nextTick, groups, commands = [], canInteract = () => false,
    stationaryCartIds = [], abandonedCartIds = [], orderlyExits = [] }) {
    if (result) return [];
    if (nextTick !== tick + 1) throw new Error('Convoy ticks must be consecutive');
    const byId = new Map(groups.map(group => [group.id, group]));
    if (byId.size !== actors.size || byId.size !== groups.length || [...actors.values()].some(expected => {
      const group = byId.get(expected.id);
      return !group || group.side !== expected.side || group.role !== expected.role || !Number.isSafeInteger(group.men)
        || group.men < 0 || group.men > expected.men || !Number.isFinite(group.x) || !Number.isFinite(group.y);
    })) throw new Error('Convoy group snapshot does not match deployment');
    const exitsNow = new Map();
    for (const { groupId, exitId } of orderlyExits) {
      const group = byId.get(groupId);
      if (!group || group.side !== 'lusitanos' || group.left !== 'retirou' || group.state !== 'ativo'
        || group.engaged || !group.men || !exits.has(exitId) || exitsNow.has(groupId) || withdrawn.has(groupId)) {
        throw new Error('Invalid convoy withdrawal evidence');
      }
      exitsNow.set(groupId, exitId);
    }
    for (const id of [...stationaryCartIds, ...abandonedCartIds]) {
      if (!carts.has(id)) throw new Error('Unknown convoy cart');
    }
    tick = nextTick;
    const events = [];
    const stationary = new Set(stationaryCartIds);
    const abandoned = new Set(abandonedCartIds);
    const romanActive = groups.some(group => group.side === 'romanos' && aliveOnField(group));
    for (const cart of carts.values()) {
      if (cart.delivered) continue;
      if (cart.moving === false) stationary.add(cart.id);
      if ((!romanActive || abandoned.has(cart.id)) && cart.control === 'roman') {
        cart.control = 'abandoned';
        events.push({ type: 'cartAbandoned', cartId: cart.id });
      }
    }
    for (const id of actors.keys()) {
      const group = byId.get(id), bundle = carriedBy(id), exitId = exitsNow.get(id);
      if (exitId) {
        withdrawn.set(id, exitId);
        if (bundle) setState(bundle, { kind: 'secured', groupId: id, exitId }, events);
      } else if (bundle && !aliveOnField(group)) {
        const position = group.left === 'morto' ? { x: group.x, y: group.y } : lastPosition.get(id);
        setState(bundle, { kind: 'dropped', position }, events);
      }
      if (aliveOnField(group)) lastPosition.set(id, { x: group.x, y: group.y });
    }

    const cancel = actorId => {
      if (actions.delete(actorId)) events.push({ type: 'interactionCancelled', actorId });
    };
    // Preserve a valid cargo interaction's road hold from the previous tick.
    for (const action of actions.values()) {
      const target = resolveTarget(action.target);
      if (target?.cart && ['pickup', 'destroy'].includes(action.kind)) stationary.add(target.cart.id);
    }
    for (const [id, action] of actions) {
      if (!legal(action, byId.get(id), canInteract, stationary)) cancel(id);
    }
    for (const command of commands) {
      const { actorId, kind, target } = command;
      if (kind === 'cancel') {
        cancel(actorId);
      } else if (kind === 'drop') {
        const bundle = carriedBy(actorId), group = byId.get(actorId);
        if (bundle && aliveOnField(group)) {
          cancel(actorId);
          setState(bundle, { kind: 'dropped', position: lastPosition.get(actorId) }, events);
        }
      } else {
        const resolved = legal(command, byId.get(actorId), canInteract, stationary);
        if (!resolved || [...actions.values()].some(action => action.actorId !== actorId && action.lock === resolved.lock)) continue;
        const previous = actions.get(actorId);
        if (previous?.kind === kind && previous.target.kind === target.kind && previous.target.id === target.id) continue;
        cancel(actorId);
        actions.set(actorId, { actorId, kind, target: { kind: target.kind, id: target.id }, lock: resolved.lock, ticks: 0 });
      }
    }
    for (const [id, action] of actions) {
      const target = legal(action, byId.get(id), canInteract, stationary);
      if (!target) cancel(id);
      else if (++action.ticks === timing[action.kind]) {
        complete(action, target, events);
        actions.delete(id);
      }
    }
    if (moveTraffic) {
      const held = new Set();
      for (const action of actions.values()) {
        const { cart } = resolveTarget(action.target);
        if (cart && ['immobilise', 'pickup', 'destroy'].includes(action.kind)) held.add(cart.id);
      }
      for (const cart of moveTraffic([...carts.values()], groups, held)) {
        const previous = carts.get(cart.id);
        carts.set(cart.id, cart);
        if (!previous.delivered && cart.delivered) {
          for (const bundle of cargo.values()) {
            if (bundle.state.kind === 'onCart' && bundle.state.cartId === cart.id) {
              setState(bundle, { kind: 'delivered', cartId: cart.id, exitId: setup.exits.delivery.id }, events);
            }
          }
        }
      }
    }
    if (!groups.some(group => group.side === 'lusitanos' && aliveOnField(group))) finalise(byId, events);
    return freezeData(structuredClone(events));
  }

  return Object.freeze({
    applyTick,
    result: () => result,
    speedMultiplier: groupId => carriedBy(groupId) ? carryingSpeed : 1,
    snapshot: () => freezeData(structuredClone({
      tick, carts: [...carts.values()], cargo: [...cargo.values()], actions: [...actions.values()],
    })),
  });
}
