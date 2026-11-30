import { CONVOY_RULESET, freezeData } from '../convoy-scenario.js';
import { dist } from '../combat.js';
import { HORN } from '../data.js';
import { createVauSession } from '../proto/session-vau.js';
import { sees } from '../vision.js';
import { metres } from './geometry.js';
import { createLivePreparation } from './live.js';
import { resolvePlan } from './plan.js';

export const PREPARED_REPLAY_VERSION = 1;
const PREPARATION_ENGINE = 'g4-stage2-vau-1';
const validInputId = value => typeof value === 'string' && /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$/.test(value);

export function createPreparedVauSession(planner, draft) {
  const resolved = resolvePlan(planner, draft);
  if (!resolved.ok) throw new Error(resolved.code);
  const { seed, placement, openings, tuning } = resolved.launch;
  const plan = resolved.plan;
  const preparation = createLivePreparation(plan, planner.anchors, tuning);
  const session = createVauSession({ seed, placement, field: planner.map.field, convoy: true, preparation });
  const { battle } = session;
  const pending = new Map(openings.filter(row => row.opening.kind !== 'hold').map(row => [row.id, row.opening]));
  const commands = [];
  const receipts = new Map();
  const isOwn = group => group.side === 'lusitanos';
  let release = false, horn = false, groupFrame, publicConvoy, nextInputId = 0;
  preparation.observe(battle);

  function observedGroups() {
    if (groupFrame) return groupFrame;
    const own = battle.groups.filter(isOwn);
    groupFrame = battle.groups.filter(group => isOwn(group)
      || (group.left === null || group.left === 'morto') && own.some(observer => sees(battle, observer, group)));
    return groupFrame;
  }

  function convoyFrame() {
    const frame = session.convoyFrame();
    if (publicConvoy?.tick !== frame.tick) {
      publicConvoy = freezeData({ ...frame, encounterId: planner.dispatch.id });
    }
    return publicConvoy;
  }

  function applyOrder(input, commandId) {
    if (!input || typeof input !== 'object' || battle.over) return { ok: false, code: 'unavailableOrder' };
    const command = structuredClone(input);
    if (command.type === 'atacar' && command.target !== undefined
      && !observedGroups().some(group => !isOwn(group) && group.left === null && group.id === command.target)) {
      return { ok: false, why: 'alvo' };
    }
    const response = command.type === 'preparation' ? preparation.give(battle, command) : session.order(command);
    if (!response.ok) return response;
    if (command.type === 'sinal') release = true;
    else if (command.type === 'retirar-bando') pending.clear();
    else if (command.group && command.type !== 'preparation') pending.delete(command.group);
    commands.push({ tick: battle.tick, sequence: commands.length, commandId, command });
    return response;
  }

  function order(input, commandId) {
    if (commandId !== undefined && !validInputId(commandId)) return { ok: false, code: 'invalidInputId' };
    if (commandId !== undefined && receipts.has(commandId)) return receipts.get(commandId);
    if (commandId === undefined) {
      do { commandId = 'input-' + nextInputId++; } while (receipts.has(commandId));
    }
    const response = freezeData(applyOrder(input, commandId));
    receipts.set(commandId, response);
    return response;
  }

  function tick() {
    if (battle.over) return [];
    for (const [group, opening] of pending) {
      const quiet = opening.kind === 'quietApproach';
      if (!quiet && !release) continue;
      session.order({ type: 'mover', group, path: [metres(opening.to)], pace: quiet ? 'furtivo' : 'corrida' });
      pending.delete(group);
    }
    release = false;
    preparation.beforeTick(battle);
    const events = session.tick();
    preparation.observe(battle);
    groupFrame = null;
    const observed = observedGroups();
    const ids = new Set(observed.map(group => group.id));
    const visibleEvents = [];
    for (const event of events) {
      if (event.type === 'corneta') {
        const audible = observed.some(group => isOwn(group) && group.left === null && dist(group, event) <= HORN.range);
        horn ||= audible;
        if (audible) visibleEvents.push({ type: 'corneta' });
        continue;
      }
      if (['cargo', 'interactionCompleted', 'interactionCancelled', 'convoyFinished'].includes(event.type)) continue;
      if (['group', 'target', 'ally', 'by'].every(key => typeof event[key] !== 'string' || ids.has(event[key]))) visibleEvents.push(event);
    }
    return visibleEvents;
  }

  return {
    ...session, order, tick, observedGroups, columnAlerted: () => horn,
    visibleIds: () => observedGroups().filter(group => !isOwn(group) && group.left === null).map(group => group.id),
    convoyFrame, carts: () => convoyFrame().carts, preparationFrame: () => preparation.frame(battle),
    replayRecord: () => battle.over ? freezeData(structuredClone({
      version: PREPARED_REPLAY_VERSION, engine: PREPARATION_ENGINE, convoyRuleset: CONVOY_RULESET,
      plan, seed, tuning, commands, finishTick: battle.tick,
    })) : null,
  };
}

export function replayPreparedVau(planner, record) {
  if (record?.version !== PREPARED_REPLAY_VERSION || record.engine !== PREPARATION_ENGINE
    || record.convoyRuleset !== CONVOY_RULESET || record.seed !== planner.dispatch.seed
    || JSON.stringify(record.tuning) !== JSON.stringify(planner.mission.preparation)
    || !Number.isSafeInteger(record.finishTick) || record.finishTick < 1 || !Array.isArray(record.commands)) {
    throw new Error('incompatibleReplay');
  }
  const input = structuredClone(record.commands);
  const commandIds = new Set();
  for (const [sequence, entry] of input.entries()) {
    if (entry?.sequence !== sequence || !validInputId(entry.commandId) || commandIds.has(entry.commandId)
      || !Number.isSafeInteger(entry.tick) || entry.tick < 0
      || entry.tick >= record.finishTick || (sequence && entry.tick < input[sequence - 1].tick)
      || !entry.command || typeof entry.command !== 'object') throw new Error('invalidReplay');
    commandIds.add(entry.commandId);
  }
  const game = createPreparedVauSession(planner, record.plan);
  const finishTick = record.finishTick;
  let next = 0;
  return {
    ...game, replaying: true,
    order: () => ({ ok: false, code: 'readOnlyReplay' }),
    tick() {
      if (game.battle.over) return [];
      while (input[next]?.tick === game.battle.tick) {
        const { command, commandId } = input[next++];
        if (!game.order(command, commandId).ok) throw new Error('invalidReplay');
      }
      const events = game.tick();
      const finished = !!game.battle.over;
      if (finished !== (game.battle.tick === finishTick) || (finished && next !== input.length)) {
        throw new Error('invalidReplay');
      }
      return events;
    },
  };
}
