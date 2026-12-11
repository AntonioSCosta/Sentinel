// Sentinel combat prototype — pure melee rules engine (prototype/combat-system-v1).
// Phase 1 of the standalone prototype: a self-contained duel engine that reuses the pure modules of the game
// (src/combat.js, src/swing.js, src/ai.js, src/damage.js, src/missiles.js) and adds only what a prototype needs:
// health, death, hit application, javelin throws, movement of the AI and the numbered test scenarios.
// No Three.js, no rendering: logic only.

import {
	DIRS, WINDUP, STRIKE_TIME, RECOVERY, FLINCH, DMG, FULL_CHARGE, PARRY_WINDOW, PARRY_COOLDOWN, SHIELD_ARC,
	PASSIVE_ARC, PASSIVE_COST, SWORD_ARC, ATTACK_COST, MIN_ATTACK_STAMINA, SHIELD_COST, SWORD_BLOCK_COST,
	JAVELIN_SHIELD_PENALTY, MAX_STUCK, STAMINA_REGEN, SHIELD_WEAR, OVERHOLD,
	createFighter, missileBlocked, guardFor, chargePower, beginAttack, releaseAttack, feint, stopBlade, stagger,
	beginBlock, endBlock, tickFighter, resolveHit, reaim, randomDir,
} from '../../src/combat.js';
import { bladeDir, bladeSegment, sweepHit, capsuleOf, toWorld, glance } from '../../src/swing.js';
import { decide } from '../../src/ai.js';
import { ZONE_MULT, zoneFromHeight } from '../../src/damage.js';
import { JAVELINS, allyThrows, veliteState, throwPower } from '../../src/missiles.js';

export { DIRS, WINDUP, STRIKE_TIME, RECOVERY, FLINCH, DMG, FULL_CHARGE, PARRY_WINDOW, PARRY_COOLDOWN, SHIELD_ARC, PASSIVE_ARC, PASSIVE_COST, SWORD_ARC, ATTACK_COST, MIN_ATTACK_STAMINA, SHIELD_COST, SWORD_BLOCK_COST, JAVELIN_SHIELD_PENALTY, MAX_STUCK, STAMINA_REGEN, SHIELD_WEAR, OVERHOLD };
export { createFighter, missileBlocked, guardFor, chargePower, beginAttack, releaseAttack, feint, stopBlade, stagger, beginBlock, endBlock, tickFighter, resolveHit, reaim, randomDir };
export { bladeDir, bladeSegment, sweepHit, capsuleOf, toWorld, glance };
export { decide };
export { ZONE_MULT, zoneFromHeight };
export { JAVELINS, allyThrows, veliteState, throwPower };

/** Provisional prototype balance: hp per kind, damage per kind, speeds. Tunable per battle. */
export const BALANCE_DEFAULTS = {
	hp: { roman: 100, lusitano: 90, velite: 65, centurion: 460, player: 100 },
	dmg: { melee: { roman: 13, lusitano: 12 }, javelin: { lusitano: 14 } },
	speed: { roman: 3.9, lusitano: 3.7, velite: 3.7, centurion: 4.4, player: 3.4 },
};

/** Javelin throw window (m): a carrier throws from here to here. */
export const THROW_RANGE = { min: 6, max: 26 };

/** Minimum distance between two living fighters before positional separation kicks in (provisional). */
export const MIN_SEPARATION = 0.8;

export function createProtoFighter(o = {}) {
	const kindRaw = o.kind ?? 'lusitano';
	const kind = kindRaw === 'roman' || kindRaw === 'legionary' ? 'roman' : kindRaw;
	const hp = o.hp ?? BALANCE_DEFAULTS.hp[kind] ?? 100;
	return {
		kind,
		hp,
		maxhp: o.maxhp ?? hp,
		javalins: o.javalins ?? (kind === 'lusitano' ? JAVELINS.lusitano : kind === 'velite' ? JAVELINS.velite : 0),
		fighter: createFighter({ stamina: o.stamina ?? 100, shieldHP: o.shieldHP ?? 100, ...(o.fighter ?? {}) }),
		pos: { x: o.pos?.x ?? 0, y: o.pos?.y ?? 0, z: o.pos?.z ?? 0 },
		yaw: o.yaw ?? 0,
		dead: false,
		downed: false,
		dmgMul: o.dmgMul ?? 1,
	};
}

/** Angle (degrees) between a defender's facing and the direction of an incoming blow. */
export function fromAngleOf(def, dirX, dirZ) {
	const fx = Math.sin(def.yaw), fz = Math.cos(def.yaw);
	const len = Math.hypot(dirX, dirZ) || 1;
	const dot = Math.abs((dirX / len) * fx + (dirZ / len) * fz);
	return (Math.acos(Math.min(1, dot)) * 180) / Math.PI;
}

/**
 * Resolve one strike (melee blade arc or javelin) against a defender.
 * Returns the outcome: { result, damage, defenderHp, dead } — result ∈ hit | blocked | parried | guardBroken | ...
 */
export function protoHit(att, def, { dir, power, baseDamage, kind = 'melee', fromAngle }) {
	const res = resolveHit(def.fighter, { dir, power, fromAngle, baseDamage, kind });
	const outcome = { attacker: att, defender: def, result: res.result, damage: res.damage ?? 0, staminaCost: res.staminaCost ?? 0, attackerStagger: res.attackerStagger ?? 0 };
	if (kind === 'melee' && res.result === 'hit') def.hp -= res.damage * (def.dmgMul ?? 1);
	if (kind === 'javelin' && res.result === 'hit') def.hp -= res.damage * (def.dmgMul ?? 1);
	if (def.hp <= 0) def.dead = true;
	return { attacker: att, defender: def, result: res.result, damage: res.damage ?? 0, staminaCost: res.staminaCost ?? 0, attackerStagger: res.attackerStagger ?? 0, stuck: res.stuck, defenderHp: def.hp, dead: def.dead };
}

/**
 * One simulation frame for one fighter: phase machine from src/combat.js driven by optional input.
 * ctx: { input: {attack, block, blockKind, dir, release, throw, power, move} | null, rng, balance }
 * Returns events: {type:'strike',dir,power} | {type:'swing',dir,power,p0,p1} | {type:'attackStart',dir} | {type:'attackRelease',dir,power}
 *            | {type:'throw',dir,power} | {type:'block',kind} | {type:'recovered'}.
 */
export function protoTickFighter(f, dt, ctx = {}) {
	const fighter = f.fighter;
	const events = [];
	const evs = tickFighter(fighter, dt);
	for (const e of evs) events.push({ ...e, fighter: f });
	const input = ctx.input || null;
	if (input) {
		if (input.attack) {
			if (input.throw) {
				if (fighter.phase === 'idle' && input.dir) events.push({ type: 'throw', dir: input.dir, power: input.power ?? 1 });
			} else if (fighter.phase === 'idle') {
				const dir = input.dir ?? randomDir(fighter.dir, ctx.rng);
				if (beginAttack(fighter, dir)) events.push({ type: 'attackStart', dir });
			} else if (fighter.phase === 'windup') {
				if (!fighter.released && fighter.t >= WINDUP[fighter.dir] * (fighter.tele || 1)) {
					const rel = releaseAttack(fighter);
					if (rel) events.push({ type: 'attackRelease', dir: rel.dir, power: rel.power });
				} else if (input.release === false && !fighter.released) {
					if (reaim(fighter, input.dir)) events.push({ type: 'reaim', dir: input.dir });
				}
			}
		}
		if (input.block) {
			const kind = input.blockKind ?? guardFor(fighter);
			if (beginBlock(fighter, kind)) events.push({ type: 'block', kind });
		} else if (fighter.blocking) endBlock(fighter);
	}
	if (f.dead) events.push({ type: 'dead' });
	return events;
}

/**
 * AI decision for a fighter towards a target, reusing the pure duel AI of src/ai.js.
 * Returns an action: 'approach' | 'circle' | 'attack:<dir>' | 'block' | 'feint' | 'backoff' | null.
 */
export function protoDecide(f, { target, dist, difficulty = 1, rng = Math.random, engaged = true, balance }) {
	if (f.dead) return null;
	return decide({ kind: f.kind, fighter: f.fighter }, { dist, playerFighter: target.fighter, difficulty, attackersNow: 0, rng, engaged });
}

/** Movement direction for the AI actions that call for movement. */
function approachDir(f, target) { const d = Math.hypot(target.pos.x - f.pos.x, target.pos.z - f.pos.z) || 1; return { x: (target.pos.x - f.pos.x) / d, z: (target.pos.z - f.pos.z) / d }; }
function circleDir(f, target) { const d = Math.hypot(target.pos.x - f.pos.x, target.pos.z - f.pos.z) || 1; const side = (f.yaw * 2) % 2 < 1 ? 1 : -1; return { x: (-(target.pos.z - f.pos.z) / d) * side, z: ((target.pos.x - f.pos.x) / d) * side }; }
function backoffDir(f, target) { const d = Math.hypot(target.pos.x - f.pos.x, target.pos.z - f.pos.z) || 1; return { x: (f.pos.x - target.pos.x) / d, z: (f.pos.z - target.pos.z) / d }; }

/**
 * AI (or human) input for one fighter of a prototype battle.
 * Returns an input object for protoTickFighter or null when the fighter should stand still.
 */
export function protoAiInput(f, { target, dist, difficulty = 1, rng = Math.random, engaged = true, balance } = {}) {
	if (f.dead || !target) return null;
	const phase = f.fighter.phase;
	if (phase === 'windup') return { attack: true, dir: f.fighter.dir, release: true };   // hold the blow until it lands
	if (phase === 'strike' || phase === 'recovery' || phase === 'staggered') return null; // let the phase machine finish
	const facing = { x: Math.sin(f.yaw), z: Math.cos(f.yaw) };
	const toTarget = { x: target.pos.x - f.pos.x, z: target.pos.z - f.pos.z };
	const throwIt = (f.javalins ?? 0) > 0 && dist >= THROW_RANGE.min && dist <= THROW_RANGE.max && f.fighter.phase === 'idle';
	if (throwIt) {
		const d = Math.hypot(toTarget.x, toTarget.z) || 1;
		const dir = (toTarget.x / d) * facing.x + (toTarget.z / d) * facing.z > 0.7 ? 'thrust' : (Math.abs(toTarget.x / d) > Math.abs(toTarget.z / d) ? 'right' : 'left');
		return { attack: true, dir, release: true, throw: true, power: throwPower(1).dmg };
	}
	const action = protoDecide(f, { target, dist, playerFighter: target.fighter, difficulty, attackersNow: 0, rng, engaged });
	if (!action) return null;
	if (action.startsWith('attack:')) {
		const dir = action.slice('attack:'.length);
		const throwIt2 = (f.javalins ?? 0) > 0 && dist >= THROW_RANGE.min && dist <= THROW_RANGE.max;
		return { attack: true, dir, release: true, throw: throwIt2, power: throwPower(1).dmg };
	}
	if (action === 'block') return { block: true, blockKind: 'shield' };
	if (action === 'feint') return { attack: true, dir: 'up', release: false };
	if (action === 'approach') return { move: approachDir(f, target) };
	if (action === 'circle') return { move: circleDir(f, target) };
	if (action === 'backoff') return { move: backoffDir(f, target) };
	return null;
}

function dist3(a, b) { return Math.hypot(a.pos.x - b.pos.x, a.pos.z - b.pos.z); }

/** Create a prototype battle: a list of fighters plus provisional balance and rng. */
export function createProtoBattle({ fighters, balance, rng = Math.random }) {
	return { fighters, balance: { ...BALANCE_DEFAULTS, ...(balance ?? {}) }, rng, time: 0, events: [] };
}

/**
 * Full prototype battle step: AI (or human) input per fighter, movement into reach, strike/throw resolution, deaths,
 * positional separation. `b` comes from createProtoBattle; events are pushed to b.events and returned.
 */
export function protoTickBattle(b, dt, inputFor) {
	const events = [];
	for (const f of b.fighters) {
		if (f.dead) continue;
		const enemies = b.fighters.filter(o => o !== f && !o.dead);
		const target = enemies.length ? enemies.reduce((best, o) => (dist3(f, o) < dist3(f, best) ? o : best)) : null;
		const dist = target ? dist3(f, target) : Infinity;
		const info = { b, target, dist };
		const input = inputFor ? inputFor(f, info) : protoAiInput(f, { ...info, difficulty: 1, engaged: true, rng: b.rng, balance: b.balance });
		if (input && input.move) {
			const sp = (b.balance?.speed?.[f.kind] ?? 3.7) * dt;
			f.pos.x += input.move.x * sp;
			f.pos.z += input.move.z * sp;
		}
		const evs = protoTickFighter(f, dt, { rng: b.rng, balance: b.balance, input });
		for (const e of evs) {
			events.push(e);
			if (e.type === 'throw') {
				let tgt = null, best = Infinity;
				for (const o of b.fighters) { if (o === f || o.dead) continue; const d = dist3(f, o); if (d < best) { best = d; tgt = o; } }
				if (tgt) {
					// the defender reads the missile: raises the guard when standing and able to
					if (tgt.fighter.phase === 'idle' && (tgt.fighter.shieldHP ?? 0) > 0) beginBlock(tgt.fighter, 'shield');
					const fromAngle = fromAngleOf(tgt, f.pos.x - tgt.pos.x, f.pos.z - tgt.pos.z);
					const res = protoHit(f, tgt, { dir: e.dir, power: e.power, baseDamage: b.balance?.dmg?.javelin?.[f.kind] ?? 14, kind: 'javelin', fromAngle });
					events.push({ type: 'hit', ...res, stuck: res.result === 'blocked' && res.stuck });
					if (res.dead) events.push({ type: 'death', victim: tgt, attacker: f });
				}
				f.javalins = Math.max(0, (f.javalins ?? 0) - 1);
			}
			if (e.type === 'strike') {
				let tgt = null, best = Infinity;
				for (const o of b.fighters) { if (o === f || o.dead) continue; const d = dist3(f, o); if (d < best) { best = d; tgt = o; } }
				if (tgt) {
					const cap = capsuleOf({ x: tgt.pos.x, y: tgt.pos.y, z: tgt.pos.z }, 0.3, 1.75);
					const hit = sweepHit(f.pos, f.yaw, e.dir, 0, 1, cap, 8);
					if (hit.hit) {
						const fromAngle = fromAngleOf(tgt, f.pos.x - tgt.pos.x, f.pos.z - tgt.pos.z);
						const baseDamage = (b.balance?.dmg?.melee?.[tgt.kind] ?? 13) * (tgt.dmgMul ?? 1);
						const res = protoHit(f, tgt, { dir: e.dir, power: e.power, baseDamage, kind: 'melee', fromAngle });
						events.push({ type: 'hit', ...res });
						if (res.dead) events.push({ type: 'death', victim: tgt, attacker: f });
					}
				}
			}
		}
	}
	// positional separation: living fighters never overlap
	for (let i = 0; i < b.fighters.length; i++) {
		for (let j = i + 1; j < b.fighters.length; j++) {
			const a = b.fighters[i], c = b.fighters[j];
			if (a.dead || c.dead) continue;
			const d = Math.hypot(a.pos.x - c.pos.x, a.pos.z - c.pos.z);
			if (d > 0 && d < MIN_SEPARATION) {
				const push = (MIN_SEPARATION - d) / 2;
				const dx = (a.pos.x - c.pos.x) / d, dz = (a.pos.z - c.pos.z) / d;
				a.pos.x += dx * push; a.pos.z += dz * push;
				c.pos.x -= dx * push; c.pos.z -= dz * push;
			}
		}
	}
	b.time += dt;
	b.events.push(...events);
	return events;
}
