import { dist, radius } from '../combat.js';
import { freezeData } from '../convoy-scenario.js';
import { NAV } from '../data.js';
import { anchorFits, anchorsOverlap, canReach, fitsOnField, groundPoint, metres } from './geometry.js';

export const PLAN_VERSION = 1;
export const PREPARATION_ORDER_VERSION = 1;
export const PLANNER_SNAPSHOT_VERSION = 1;

const tools = {
  obstruction: { role: 'guerreiro', manual: true, effects: { armTicks: 'ticks', slowTicks: 'ticks', speedFactor: 'reduction',
    scoutRange: 'distance', scoutReach: 'distance', clearTicks: 'ticks', scoutLimitTicks: 'ticks' } },
  screen: { concealed: true, startsAtAnchor: true, effects: { sightFactor: 'reduction' } },
  falseTrail: { manual: true, effects: { cueTicks: 'ticks' } },
  slingPosition: { role: 'fundeiro', startsAtAnchor: true, effects: { volleyFactor: 'boost' } },
  withdrawalMark: { effects: { boostTicks: 'ticks', speedFactor: 'boost' } },
};
const ok = () => ({ ok: true });
const refuse = code => ({ ok: false, code });
const byId = (a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
const id = value => typeof value === 'string' && /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$/.test(value);
const nat = value => Number.isSafeInteger(value) && value >= 0;
const hasKeys = (value, keys) => value !== null && typeof value === 'object' && !Array.isArray(value)
  && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
const point = value => hasKeys(value, ['xDm', 'yDm']) && Number.isSafeInteger(value.xDm) && Number.isSafeInteger(value.yDm);
const name = value => typeof value === 'string' && value.trim().length > 0 && value.length <= 80;
const opening = value => (value?.kind === 'hold' && hasKeys(value, ['kind']))
  || (['quietApproach', 'advanceOnSignal'].includes(value?.kind)
    && hasKeys(value, ['kind', 'to']) && point(value.to));
const copyFrozen = value => freezeData(structuredClone(value));

function validEffect(value, type) {
  if (!Number.isFinite(value) || value <= 0) return false;
  if (type === 'ticks') return nat(value);
  if (type === 'distance') return true;
  return type === 'reduction' ? value <= 1 : value >= 1;
}

function anchorShape(anchor) {
  const { kind, at, radiusDm, road, exitId, laneEnd } = anchor;
  const keys = ['id', 'kind', 'at', 'radiusDm'];
  if (!Object.hasOwn(tools, kind) || !point(at) || !nat(radiusDm) || !radiusDm) return false;
  if (kind === 'obstruction') return hasKeys(anchor, [...keys, 'road'])
    && hasKeys(road, ['fromDm', 'toDm']) && nat(road.fromDm) && nat(road.toDm);
  if (kind === 'withdrawalMark') return hasKeys(anchor, [...keys, 'exitId', 'laneEnd']) && id(exitId) && point(laneEnd);
  return hasKeys(anchor, keys);
}

// Mission and map records come from authored content. The dispatch is a host
// record, kept apart from the editable plan and the public snapshot.
export function createPlanner({ map, mission, dispatch }) {
  if (!hasKeys(dispatch, ['version', 'id', 'missionId', 'seed']) || dispatch.version !== 1
    || !id(dispatch.id) || dispatch.missionId !== mission.id || !nat(dispatch.seed) || !dispatch.seed) {
    throw new Error('Invalid preparation dispatch');
  }
  const tuning = mission.preparation;
  if (!nat(tuning.budget) || !nat(tuning.maxItems) || !id(mission.rulesetVersion)) {
    throw new Error('Invalid preparation tuning');
  }
  for (const [kind, option] of Object.entries(tuning.tools)) {
    const effects = Object.hasOwn(tools, kind) && tools[kind].effects;
    if (!effects || !hasKeys(option, ['cost', 'effect']) || !nat(option.cost) || !option.cost
      || !hasKeys(option.effect, Object.keys(effects))
      || !Object.entries(effects).every(([key, type]) => validEffect(option.effect[key], type))) {
      throw new Error('Invalid preparation tool: ' + kind);
    }
  }
  const roster = map.field.defaultBand();
  const groupExtent = Math.max(...roster.map(group => radius(group.men)));
  const anchors = map.anchors.filter(anchor => Object.hasOwn(tuning.tools, anchor.kind));
  const anchorIds = new Set();
  for (const anchor of anchors) {
    if (!id(anchor.id) || anchorIds.has(anchor.id) || !anchorShape(anchor) || !anchorFits(map, anchor, groupExtent)) {
      throw new Error('Invalid preparation anchor: ' + anchor.id);
    }
    anchorIds.add(anchor.id);
  }
  return Object.freeze({
    map, mission: copyFrozen(mission), dispatch: copyFrozen(dispatch),
    roster: copyFrozen(roster), anchors: copyFrozen(anchors),
  });
}

export function createDefaultPlan(planner, { id: planId, name: planName }) {
  const { map, mission, dispatch, roster } = planner;
  return resolvePlan(planner, {
    version: PLAN_VERSION, id: planId, revision: 0, name: planName,
    map: { id: map.id, version: map.version }, missionId: mission.id,
    rulesetVersion: mission.rulesetVersion, dispatchId: dispatch.id,
    groups: roster.map(group => ({ id: group.id, at: groundPoint(group), opening: { kind: 'hold' } })),
    items: [],
  });
}

function validatePlacement(field, groups, roster) {
  const positions = [];
  for (const group of groups) {
    if (!hasKeys(group, ['id', 'at', 'opening']) || !point(group.at) || !opening(group.opening)) return refuse('invalidGroup');
    const member = roster.find(row => row.id === group.id);
    if (!member) return refuse('unknownGroup');
    if (positions.some(row => row.id === member.id)) return refuse('duplicateGroup');
    const at = metres(group.at), extent = radius(member.men);
    if (!field.canPlace(at.x, at.y) || !fitsOnField(field, at, extent)) return refuse('invalidDeployment');
    if (positions.some(row => dist(at, row.at) < extent + row.extent + NAV.gap)) return refuse('groupOverlap');
    if (group.opening.kind !== 'hold') {
      const to = metres(group.opening.to);
      if (!fitsOnField(field, to, extent) || !canReach(field, at, to, member.men)) return refuse('blockedOpening');
    }
    positions.push({ ...member, at, extent });
  }
  return { ok: true, positions };
}

function selectedItems(planner, items, positions) {
  const { anchors, mission: { preparation }, map: { field } } = planner;
  if (items.length > preparation.maxItems) return refuse('itemLimit');
  const assigned = new Set(), used = new Set(), ids = new Set(), picked = [];
  let points = 0;
  for (const item of items) {
    if (!hasKeys(item, ['id', 'kind', 'anchorId', 'groupId']) || !id(item.id)) return refuse('invalidItem');
    const anchor = anchors.find(row => row.id === item.anchorId && row.kind === item.kind);
    if (!anchor) return refuse('unavailableAnchor');
    if (ids.has(item.id)) return refuse('duplicateItem');
    if (used.has(item.kind)) return refuse('duplicateKind');
    if (picked.some(other => anchorsOverlap(anchor, other))) return refuse('anchorOverlap');
    const group = positions.find(row => row.id === item.groupId);
    if (!group) return refuse('unknownGroup');
    if (assigned.has(group.id)) return refuse('groupAlreadyAssigned');
    const rule = tools[item.kind], at = metres(anchor.at);
    if (rule.role && group.role !== rule.role) return refuse('wrongRole');
    if (rule.startsAtAnchor && (dist(group.at, at) + group.extent > anchor.radiusDm / 10
      || (rule.concealed && !field.startsHidden(group.at.x, group.at.y)))) return refuse('requiresStartingPosition');
    if (!canReach(field, group.at, at, group.men)) return refuse('blockedAnchor');
    points += preparation.tools[item.kind].cost;
    if (points > preparation.budget) return refuse('budgetExceeded');
    assigned.add(group.id);
    used.add(item.kind);
    ids.add(item.id);
    picked.push(anchor);
  }
  return { ok: true, points };
}

// Resolve a launch configuration for the encounter host. Clients consume
// the separate public projection from plannerSnapshot.
export function resolvePlan(planner, plan) {
  if (plan?.version !== PLAN_VERSION) return refuse('unsupportedVersion');
  if (!hasKeys(plan, ['version', 'id', 'revision', 'name', 'map', 'missionId', 'rulesetVersion', 'dispatchId', 'groups', 'items'])
    || !id(plan.id) || !nat(plan.revision) || !name(plan.name) || !hasKeys(plan.map, ['id', 'version'])
    || !Array.isArray(plan.groups) || !Array.isArray(plan.items)) return refuse('invalidPlan');
  const { map, mission, dispatch, roster } = planner;
  if (plan.map.id !== map.id || plan.map.version !== map.version || plan.missionId !== mission.id
    || plan.rulesetVersion !== mission.rulesetVersion) return refuse('incompatibleMission');
  if (plan.dispatchId !== dispatch.id) return refuse('unknownDispatch');
  if (plan.groups.length !== roster.length) return refuse('invalidRoster');
  const placement = validatePlacement(map.field, plan.groups, roster);
  if (!placement.ok) return placement;
  const choices = selectedItems(planner, plan.items, placement.positions);
  if (!choices.ok) return choices;

  const groups = [...plan.groups].sort(byId).map(group => ({
    id: group.id, at: { xDm: group.at.xDm, yDm: group.at.yDm },
    opening: group.opening.kind === 'hold' ? { kind: 'hold' } : {
      kind: group.opening.kind, to: { xDm: group.opening.to.xDm, yDm: group.opening.to.yDm },
    },
  }));
  const items = [...plan.items].sort(byId).map(({ id, kind, anchorId, groupId }) => ({ id, kind, anchorId, groupId }));
  const canonical = copyFrozen({
    version: PLAN_VERSION, id: plan.id, revision: plan.revision, name: plan.name,
    map: { id: map.id, version: map.version }, missionId: mission.id,
    rulesetVersion: mission.rulesetVersion, dispatchId: dispatch.id, groups, items,
  });
  // The simulator consumes the original roster order, including tie-breaks.
  const startingGroups = roster.map(({ id, role, men }) => ({ id, role, men, ...placement.positions.find(row => row.id === id).at }));
  return freezeData({
    ok: true, plan: canonical, points: choices.points,
    launch: { seed: dispatch.seed, placement: startingGroups, openings: groups.map(({ id, opening }) => ({ id, opening })),
      items, tuning: mission.preparation },
  });
}

export function readPlan(planner, json) {
  if (typeof json !== 'string') return refuse('invalidJson');
  let plan;
  try { plan = JSON.parse(json); } catch { return refuse('invalidJson'); }
  return resolvePlan(planner, plan);
}

export function editPlan(planner, plan, command) {
  if (command?.version !== PLAN_VERSION) return refuse('unsupportedVersion');
  if (!hasKeys(command, ['version', 'planId', 'expectedRevision', 'edit'])) return refuse('invalidEdit');
  if (command.planId !== plan?.id || command.expectedRevision !== plan?.revision) return refuse('stalePlan');
  const current = resolvePlan(planner, plan);
  if (!current.ok) return current;
  if (plan.revision === Number.MAX_SAFE_INTEGER) return refuse('revisionLimit');
  const next = structuredClone(current.plan), edit = command.edit;
  if (edit?.kind === 'moveGroup' && hasKeys(edit, ['kind', 'groupId', 'at'])) {
    const group = next.groups.find(row => row.id === edit.groupId);
    if (!group) return refuse('unknownGroup');
    group.at = edit.at;
  } else if (edit?.kind === 'setOpening' && hasKeys(edit, ['kind', 'groupId', 'opening'])) {
    const group = next.groups.find(row => row.id === edit.groupId);
    if (!group) return refuse('unknownGroup');
    group.opening = edit.opening;
  } else if (edit?.kind === 'placeItem' && hasKeys(edit, ['kind', 'tool', 'anchorId', 'groupId'])) {
    let itemId = 'prep-' + (next.revision + 1);
    while (next.items.some(item => item.id === itemId)) itemId += '-';
    next.items.push({ id: itemId, kind: edit.tool, anchorId: edit.anchorId, groupId: edit.groupId });
  } else if (edit?.kind === 'removeItem' && hasKeys(edit, ['kind', 'itemId'])) {
    if (!next.items.some(item => item.id === edit.itemId)) return refuse('unavailableItem');
    next.items = next.items.filter(item => item.id !== edit.itemId);
  } else {
    return refuse('invalidEdit');
  }
  next.revision++;
  return resolvePlan(planner, next);
}

export function plannerSnapshot(planner, plan) {
  const resolved = resolvePlan(planner, plan);
  if (!resolved.ok) return resolved;
  const { map, mission, roster, anchors } = planner;
  return { ok: true, frame: copyFrozen({
    version: PLANNER_SNAPSHOT_VERSION,
    plan: resolved.plan,
    map: { id: map.id, version: map.version, ...map.field.FIELD, exits: map.field.exitGates.lusitanos },
    briefing: mission.briefing,
    budget: { total: mission.preparation.budget, used: resolved.points, remaining: mission.preparation.budget - resolved.points,
      maxItems: mission.preparation.maxItems },
    tools: [...new Set(anchors.map(anchor => anchor.kind))].map(kind => {
      const { role, manual, startsAtAnchor } = tools[kind];
      const { cost, effect } = mission.preparation.tools[kind];
      return { kind, cost, role: role ?? null, manual: !!manual, startsAtAnchor: !!startsAtAnchor, effect };
    }),
    anchors,
    groups: roster.map(({ id, role, men }) => {
      const at = metres(resolved.plan.groups.find(group => group.id === id).at);
      return { id, role, men, startsHidden: map.field.startsHidden(at.x, at.y) };
    }),
  }) };
}

// Wire contract only. Live range, contact and timing checks belong to Stage 2.
export function validatePreparationOrder(plan, order) {
  if (order?.version !== PREPARATION_ORDER_VERSION) return refuse('unsupportedVersion');
  if (!hasKeys(order, ['version', 'type', 'group', 'kind', 'target']) || order.type !== 'preparation'
    || order.kind !== 'activate' || !id(order.group) || !hasKeys(order.target, ['kind', 'id'])
    || order.target.kind !== 'preparation' || !id(order.target.id)) return refuse('invalidOrder');
  const item = plan.items.find(row => row.id === order.target.id && row.groupId === order.group);
  return item && tools[item.kind]?.manual ? ok() : refuse('unavailableItem');
}
