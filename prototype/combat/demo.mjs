// Sentinel combat prototype — playable demo driver (prototype/combat-system-v1).
// The demo owns the *input* only: it feeds human choices into the pure engine from src/ and prototype/.
// Presentation (HP bars, event log) lives here; the combat rules stay pure.

import { createProtoBattle, protoTickBattle, createProtoFighter, protoAiInput, BALANCE_DEFAULTS } from './combat-proto.mjs';
import { JAVELINS } from '../../src/missiles.js';

export function createDemoBattle({ balance } = {}) {
	const b = createProtoBattle({
		rng: Math.random,
		balance: { ...BALANCE_DEFAULTS, ...(balance ?? {}) },
		fighters: [
			createProtoFighter({ kind: 'roman', hp: 100, stamina: 100, shieldHP: 60, pos: { x: 0, y: 0, z: 0 }, yaw: 0 }),
			createProtoFighter({ kind: 'lusitano', hp: 90, javalins: JAVELINS.lusitano, pos: { x: 0, y: 0, z: 8 }, yaw: Math.PI, stamina: 100, shieldHP: 100 }),
		],
	});
	b.demoInput = null; // human override; when null the player auto-fights
	return b;
}

/** Human input for the player fighter (the roman), taken from the demo UI state. */
export function demoInputFor(f, b) {
	const canAct = f.fighter.phase === 'idle' || f.fighter.phase === 'windup';
	if (b.demoInput) {
		if (b.demoInput.attack && canAct) return { attack: true, dir: b.demoInput.dir ?? f.fighter.dir ?? 'thrust', release: b.demoInput.release ?? true, power: b.demoInput.power };
		if (b.demoInput.block && canAct) return { block: true, blockKind: b.demoInput.blockKind ?? 'shield' };
		return null;
	}
	// no override: the player auto-fights (thrust) while idle, holds while winding up
	if (f.fighter.phase === 'idle') return { attack: true, dir: 'thrust', release: true };
	if (f.fighter.phase === 'windup') return { attack: true, dir: f.fighter.dir, release: true };
	return null;
}

function dist3(a, b2) { return Math.hypot(a.pos.x - b2.pos.x, a.pos.z - b2.pos.z); }

/** Advance the demo battle one step; returns the events produced. */
export function demoTick(b, dt) {
	return protoTickBattle(b, dt, (f) => {
		if (b.fighters[0] === f) return demoInputFor(f, b);
		const enemies = b.fighters.filter((o) => o !== f && !o.dead);
		const target = enemies.length ? enemies.reduce((best, o) => (dist3(f, o) < dist3(f, best) ? o : best)) : null;
		const dist = target ? dist3(f, target) : 0;
		return protoAiInput(f, { b, target, dist, difficulty: 1, rng: b.rng, engaged: true, balance: b.balance });
	});
}

/** Simulation step rate of the demo, in steps per second. */
export const DEMO_TICK_RATE = 60;
