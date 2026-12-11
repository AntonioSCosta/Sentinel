// Prototype combat tests — prototype/combat/combat-proto.test.mjs (prototype/combat-system-v1).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
	createProtoFighter, createProtoBattle, protoTickFighter, protoHit, protoDecide, protoTickBattle, protoAiInput, BALANCE_DEFAULTS, fromAngleOf,
} from './combat-proto.mjs';
import { JAVELINS } from '../../src/missiles.js';
import * as C from '../../src/combat.js';
import { sweepHit, capsuleOf } from '../../src/swing.js';

function fighterAt(kind, { hp = 100, stamina = 100, shieldHP = 100, pos = { x: 0, y: 0, z: 0 }, yaw = 0 } = {}) {
	return createProtoFighter({ kind, hp, stamina, shieldHP, pos, yaw });
}

// ─── attack windup, release and recovery timings ───────────────────────────

test('attack: windup → release → strike → recovery timings', () => {
	const f = fighterAt('lusitano');
	const evs = protoTickFighter(f, 0.016, { input: { attack: true, dir: 'up', release: true } });
	assert.ok(evs.some((e) => e.type === 'attackStart'));
	assert.equal(f.fighter.phase, 'windup');
	const evs2 = protoTickFighter(f, 0.5, { input: { attack: true, dir: 'up', release: true } });
	assert.ok(evs2.some((e) => e.type === 'attackRelease'));
	assert.ok(f.fighter.released);
	assert.ok(f.fighter.t >= C.WINDUP.up);
	const evs3 = protoTickFighter(f, 0.01, { input: null });
	assert.ok(evs3.some((e) => e.type === 'strike'));
	assert.equal(f.fighter.phase, 'strike');
	const evs4 = protoTickFighter(f, C.STRIKE_TIME.up + 0.05, { input: null });
	assert.ok(evs4.some((e) => e.type === 'swing'));
	assert.equal(f.fighter.phase, 'recovery');
	const evs5 = protoTickFighter(f, C.RECOVERY.up + 0.05, { input: null });
	assert.ok(evs5.some((e) => e.type === 'recovered'));
	assert.equal(f.fighter.phase, 'idle');
});

test('attack: cost in stamina and full charge multiplier', () => {
	const f = fighterAt('lusitano');
	protoTickFighter(f, 0.016, { input: { attack: true, dir: 'up', release: true } });
	assert.ok(f.fighter.stamina < 100);
	const p = C.chargePower(1.2);
	assert.ok(p >= 1.5 && p <= 1.6);
});

test('attack: feint cancels a windup', () => {
	const f = fighterAt('lusitano');
	protoTickFighter(f, 0.016, { input: { attack: true, dir: 'up', release: true } });
	const evs = protoTickFighter(f, 0.2, { input: { attack: true, dir: 'up', release: false } });
	assert.ok(!evs.some((e) => e.type === 'strike'));
	const feintRes = C.feint(f.fighter);
	assert.equal(feintRes, true);
	assert.equal(f.fighter.phase, 'idle');
});

// ─── weapon reach through the blade arc ────────────────────────────────────

test('sweep: sword arc hits a target in reach and misses far ones', () => {
	const att = { pos: { x: 0, y: 0, z: 0 }, yaw: 0 };
	const def = fighterAt('lusitano', { pos: { x: 0, y: 0, z: 1.2 }, yaw: Math.PI });
	const hit = sweepHit(att.pos, att.yaw, 'thrust', 0, 1, capsuleOf(def.pos, 0.3, 1.75), 8);
	assert.equal(hit.hit, true);
	const far = fighterAt('lusitano', { pos: { x: 0, y: 0, z: 2.5 }, yaw: Math.PI });
	const hitFar = sweepHit(att.pos, att.yaw, 'thrust', 0, 1, capsuleOf(far.pos, 0.3, 1.75), 8);
	assert.equal(hitFar.hit, false);
});

// ─── blocking, parry, guard break ──────────────────────────────────────────

test('shield holds a sword blow within its arc', () => {
	const def = fighterAt('lusitano');
	protoTickFighter(def, 0.016, { input: { block: true, blockKind: 'shield' } });
	const res = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 12, kind: 'melee', fromAngle: 0 });
	assert.equal(res.result, 'blocked');
});

test('sword block: a recent enough block parries the blow', () => {
	const def = fighterAt('lusitano');
	protoTickFighter(def, 0.016, { input: { block: true, blockKind: 'sword' } });
	const res = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 12, kind: 'melee', fromAngle: 0 });
	assert.equal(res.result, 'parried');
});

test('guard break when stamina cannot pay', () => {
	const def = fighterAt('lusitano', { stamina: 1 });
	protoTickFighter(def, 0.016, { input: { block: true, blockKind: 'shield' } });
	const res = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 12, kind: 'melee', fromAngle: 0 });
	assert.equal(res.result, 'guardBroken');
});

test('javelin: shield blocks and sticks; sword does not parry a javelin', () => {
	const def = fighterAt('lusitano');
	protoTickFighter(def, 0.016, { input: { block: true, blockKind: 'shield' } });
	const jav = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 14, kind: 'javelin', fromAngle: 30 });
	assert.equal(jav.result, 'blocked');
	assert.equal(jav.defender.fighter.stuckJavelins, 1);
	const def2 = fighterAt('lusitano');
	protoTickFighter(def2, 0.016, { input: { block: true, blockKind: 'sword' } });
	const swordJav = protoHit({ kind: 'lusitano', hp: 90 }, def2, { dir: 'up', power: 1, baseDamage: 14, kind: 'javelin', fromAngle: 0 });
	assert.equal(swordJav.result, 'hit');
});

// ─── health, damage, death ──────────────────────────────────────────────────

test('hit applies damage and death at zero hp', () => {
	const def = fighterAt('lusitano', { hp: 10 });
	const res = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 5, kind: 'melee', fromAngle: 90 });
	assert.equal(res.result, 'hit');
	assert.ok(def.hp < 10);
	assert.equal(def.dead, false);
	def.hp = 1;
	const res2 = protoHit({ kind: 'lusitano', hp: 90 }, def, { dir: 'up', power: 1, baseDamage: 5, kind: 'melee', fromAngle: 90 });
	assert.equal(def.dead, true);
});

// ─── AI ────────────────────────────────────────────────────────────────────

test('AI: approaches at distance, attacks inside reach', () => {
	const ai = fighterAt('lusitano');
	const near = fighterAt('lusitano');
	const action = protoDecide(ai, { target: near, dist: 5, difficulty: 1, rng: () => 0 });
	assert.equal(action, 'approach');
	const action2 = protoDecide(ai, { target: near, dist: 1, difficulty: 1, rng: () => 0 });
	assert.ok(String(action2).startsWith('attack:'));
});

test('AI: blocks when the opponent winds up inside reach', () => {
	const ai = fighterAt('lusitano');
	const player = fighterAt('lusitano');
	protoTickFighter(player, 0.016, { input: { attack: true, dir: 'up', release: true } });
	const blocked = protoDecide(ai, { target: player, dist: 2, difficulty: 1, rng: () => 0 });
	assert.equal(blocked, 'block');
});

// ─── prototype balance defaults ─────────────────────────────────────────────

test('balance defaults are provisional and configurable', () => {
	assert.equal(BALANCE_DEFAULTS.hp.lusitano, 90);
	const f = fighterAt('lusitano', { hp: 77 });
	assert.equal(f.hp, 77);
	assert.equal(f.maxhp, 77);
});

// ─── prototype battle scenarios ─────────────────────────────────────────────

/** Advance a prototype battle with AI-only control until `seconds` of simulation pass. */
function runBattle(b, { seconds = 30, dt = 1 / 60, inputFor = null } = {}) {
	let guard = 0;
	while (b.time < seconds && guard < 60000) { guard += 1; protoTickBattle(b, dt, inputFor); }
	return b.events;
}

test('scenario: roman vs lusitano with spear — javelin exchange, shield stick, reload of the fight', () => {
	const b = createProtoBattle({
		rng: () => 0.5,
		fighters: [
			createProtoFighter({ kind: 'roman', hp: 100, stamina: 100, shieldHP: 60, pos: { x: 0, y: 0, z: 0 }, yaw: 0 }),
			createProtoFighter({ kind: 'lusitano', hp: 90, javalins: JAVELINS.lusitano, pos: { x: 0, y: 0, z: 8 }, yaw: Math.PI, stamina: 100, shieldHP: 100 }),
		],
	});
	const events = runBattle(b, { seconds: 45 });
	assert.ok(events.some((e) => e.type === 'throw'), 'the lusitano must throw javelins');
	const throws = events.filter((e) => e.type === 'throw');
	assert.ok(throws.length > 0);
	const sticks = events.filter((e) => e.type === 'hit' && e.result === 'blocked' && e.stuck);
	assert.ok(sticks.length > 0, 'the roman shield must absorb and stick at least one javelin');
	const lusitano = b.fighters[1];
	assert.ok(lusitano.javalins < JAVELINS.lusitano, 'each throw must consume a javelin');
	assert.ok(b.fighters.every((f) => f.hp > 0 || f.dead));
});

test('scenario: roman vs lusitano with sword — close range melee duel resolves hits and deaths', () => {
	const b = createProtoBattle({
		rng: () => 0.5,
		fighters: [
			createProtoFighter({ kind: 'roman', hp: 100, stamina: 100, shieldHP: 60, pos: { x: 0, y: 0, z: 0 }, yaw: 0 }),
			createProtoFighter({ kind: 'lusitano', hp: 90, javelins: 0, pos: { x: 0, y: 0, z: 1.0 }, yaw: Math.PI, stamina: 100, shieldHP: 100 }),
		],
	});
	const events = runBattle(b, {
		seconds: 45,
		inputFor: (f, ctx) => (f === b.fighters[0] ? { attack: true, dir: 'thrust', release: true } : protoAiInput(f, { ...ctx, difficulty: 0 })),
	});
	const hits = events.filter((e) => e.type === 'hit');
	assert.ok(hits.length > 0, 'the duel must produce resolved blows');
	const landed = hits.filter((e) => e.result === 'hit');
	assert.ok(landed.length > 0, 'a blow must eventually land once guards are worn down');
	assert.ok(b.fighters.some((f) => f.dead), 'the duel must end in at least one death');
});

test('scenario: five roman legionaries vs five lusitanian swordsmen — the melee brawl', () => {
	const fighters = [];
	for (let i = 0; i < 5; i++) fighters.push(createProtoFighter({ kind: 'roman', hp: 100, stamina: 100, shieldHP: 60, pos: { x: -6 + i * 2.4, y: 0, z: -6 }, yaw: 0 }));
	for (let i = 0; i < 5; i++) fighters.push(createProtoFighter({ kind: 'lusitano', hp: 90, javelins: 0, pos: { x: -6 + i * 2.4, y: 0, z: 6 }, yaw: Math.PI, stamina: 100, shieldHP: 100 }));
	const b = createProtoBattle({ rng: () => 0.5, fighters });
	const events = runBattle(b, { seconds: 60 });
	assert.ok(events.some((e) => e.type === 'death'), 'a five-versus-five brawl must produce combat deaths');
});
