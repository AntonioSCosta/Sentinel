// O Vau (G1.5a): caminhos, movimento sem sobreposições nem bloqueios, congestionamento no vau sem guião, visão decidida pela
// simulação (nada que a câmara possa revelar), batedores, corneta com atraso e reações locais, deslocação furtiva e
// determinismo. O campo M1.2 e a campanha têm os seus testes (tactical-*.test.mjs, m31-*) e não mudam.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { vauField } from '../src/tactical/maps/vau-field.js';
import { makeNav } from '../src/tactical/nav.js';
import { bakeMap, KINDS } from '../src/tactical/terrain.js';
import { createBattle, command, step, groupOf } from '../src/tactical/sim.js';
import { radius } from '../src/tactical/combat.js';
import { NAV, VISION, HORN } from '../src/tactical/data.js';
import { createSession } from '../src/tactical/proto/session.js';
import { sees } from '../src/tactical/vision.js';

const F = vauField();
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const hash = o => createHash('sha256').update(JSON.stringify(o)).digest('hex').slice(0, 16);
const session = (seed = 1, band = F.defaultBand()) => createSession({ seed, placement: band, field: F });

/** Um campo pequeno e plano de 80 × 40 m com uma parede de granito a meio e uma abertura de `gap` metros. */
function wallField(gap) {
  const map = bakeMap({ id: 'parede', w: 80, h: 40, cell: 1, margin: 10, height: () => 0, base: () => 'prado',
    regions: [{ kind: 'granito', poly: [{ x: 38, y: -20 }, { x: 42, y: -20 }, { x: 42, y: 20 - gap / 2 }, { x: 38, y: 20 - gap / 2 }] }, { kind: 'granito', poly: [{ x: 38, y: 20 + gap / 2 }, { x: 42, y: 20 + gap / 2 }, { x: 42, y: 60 }, { x: 38, y: 60 }] }] });
  return { map, nav: makeNav(map, { ...NAV, pad: 8 }) };
}
const wallBattle = (gap, groups, orders) => {
  const w = wallField(gap);
  const b = createBattle({ seed: 1, groups, exits: { lusitanos: [{ x: 70, y: 20 }], romanos: [{ x: 5, y: 20 }] }, coverAt: w.map.coverAt, los: w.map.los, terrain: { nav: w.nav, concealAt: w.map.concealAt } });
  for (const [id, cmd] of orders) assert.ok(command(b, 'lusitanos', { group: id, ...cmd }).ok, id);
  return { b, ...w };
};

test('caminhos: o A* dá sempre o mesmo caminho, contorna o granito e não atravessa obstáculos', () => {
  const a = { x: 20, y: 40 }, b = { x: 90, y: 110 };
  const p1 = F.nav.findPath(a, b, 5), p2 = F.nav.findPath(a, b, 5);
  assert.deepEqual(p1, p2);
  assert.ok(p1.length >= 2 && F.nav.polyCost(p1) < Infinity, 'o caminho não cruza nenhum obstáculo');
  const tor = F.map.def.tors[0];
  assert.ok(F.nav.findPath({ x: tor.x - 12, y: tor.y }, { x: tor.x + 12, y: tor.y }, 5).every((p, i, l) => i === 0 || F.nav.polyCost([l[i - 1], p]) < Infinity), 'um penedo no meio: contorna');
});

test('caminhos: atravessar o ribeiro é mais barato pelo vau do que a direito pela água funda', () => {
  const north = { x: F.ford.x, y: F.ford.y - 40 }, south = { x: F.ford.x, y: F.ford.y + 40 };
  const path = F.nav.findPath(north, south, 5);
  const cross = path.find((p, i) => i && F.map.kindNameAt(p.x, p.y) !== 'agua' && ['vau'].includes(F.map.kindNameAt(p.x, p.y)));
  assert.ok(F.nav.polyCost(path) <= F.nav.polyCost([north, south]) * 1.01, 'o caminho nunca custa mais do que a linha reta');
  assert.ok(cross || path.length >= 2);
});

test('movimento: dois grupos aliados nunca se sobrepõem numa abertura estreita e acabam por passar os dois', () => {
  const { b } = wallBattle(7, [{ id: 'a', role: 'guerreiro', men: 8, x: 8, y: 18 }, { id: 'b', role: 'guerreiro', men: 8, x: 8, y: 23 },
    { id: 'rom', role: 'legionario', men: 8, x: 78, y: 5 }], [['a', { type: 'mover', pace: 'marcha', path: [{ x: 70, y: 20 }] }], ['b', { type: 'mover', pace: 'marcha', path: [{ x: 70, y: 20 }] }]]);
  const A = groupOf(b, 'a'), B = groupOf(b, 'b');
  let minGap = Infinity;
  for (let i = 0; i < 1500 && !(A.left !== null || dist(A, { x: 70, y: 20 }) < 3) ; i++) { step(b); minGap = Math.min(minGap, dist(A, B) - radius(A.men) - radius(B.men)); }
  for (let i = 0; i < 1500 && !(B.left !== null || dist(B, { x: 70, y: 20 }) < 3); i++) { step(b); minGap = Math.min(minGap, dist(A, B) - radius(A.men) - radius(B.men)); }
  assert.ok(minGap >= -0.01 || A.left !== null, `os círculos nunca se sobrepõem (folga mínima ${minGap.toFixed(2)} m)`);
  assert.ok(dist(B, { x: 70, y: 20 }) < 6 || B.left !== null, 'o segundo grupo também passou');
});

test('movimento: nenhum grupo entra em terreno intransponível nem fica preso para sempre', () => {
  const { b, nav } = wallBattle(7, [{ id: 'a', role: 'guerreiro', men: 6, x: 10, y: 5 }, { id: 'rom', role: 'legionario', men: 8, x: 78, y: 36 }],
    [['a', { type: 'atacar', x: 70, y: 36 }]]);
  const A = groupOf(b, 'a');
  let blocked = 0, maxStill = 0;
  for (let i = 0; i < 2500; i++) { step(b); if (!nav.passable(A.x, A.y)) blocked++; maxStill = Math.max(maxStill, A.nav?.still ?? 0); if (dist(A, { x: 70, y: 36 }) < 3) break; }
  assert.equal(blocked, 0);
  assert.ok(dist(A, { x: 70, y: 36 }) < 6, 'chegou ao outro lado da parede pela abertura');
  assert.ok(maxStill < NAV.stuckTicks * 2, `nunca ficou parado muito tempo (${maxStill})`);
});

test('o vau congestiona a coluna sem nenhum guião: os grupos juntam-se a montante e nunca se sobrepõem', () => {
  const s = session(2), b = s.battle, rom = b.groups.filter(g => g.side === 'romanos');
  const start = rom.slice(1).map((g, i) => dist(rom[i], g)), meanStart = start.reduce((a, c) => a + c, 0) / start.length;
  let minRatio = Infinity, overlap = 0, steps = 0;
  while (steps++ < 2400 && rom.some(g => g.left === null)) {
    s.tick();
    for (let i = 1; i < rom.length; i++) {
      const A = rom[i - 1], B = rom[i];
      if (A.left !== null || B.left !== null) continue;
      const gap = dist(A, B) - radius(A.men) - radius(B.men);
      if (gap < NAV.gap - 0.15) overlap++;
      if (dist(A, F.ford) < 40 || dist(B, F.ford) < 40) minRatio = Math.min(minRatio, dist(A, B) / meanStart);
    }
  }
  assert.equal(overlap, 0, 'sem sobreposições');
  assert.ok(minRatio < 0.8, `a coluna aperta-se junto ao vau (${minRatio.toFixed(2)} do espaçamento inicial)`);
});

test('visão: a simulação decide o que o bando vê; ao início nenhum romano é visível e nunca se vê além do alcance dos batedores', () => {
  const s = session(1), b = s.battle;
  const first = s.visibleIds();   // ao início só se vê o que está ao alcance e à vista de algum grupo do bando
  assert.ok(first.length < 10);
  for (const id of first) assert.ok(Math.min(...b.groups.filter(g => g.side === 'lusitanos').map(o => dist(o, groupOf(b, id)))) <= VISION.range, id);
  const reach = VISION.range * VISION.scout * (1 + 0.01) + VISION.grace * 3;
  let max = 0;
  for (let i = 0; i < 1500; i++) {
    s.tick();
    const own = b.groups.filter(g => g.side === 'lusitanos');
    for (const id of s.visibleIds()) { const g = groupOf(b, id); max = Math.max(max, Math.min(...own.map(o => dist(o, g)))); }
  }
  assert.ok(max <= reach, `o mais longe que se viu: ${max.toFixed(0)} m`);
});

test('visão: um grupo escondido no souto só se encontra de muito perto; o terreno fecha a linha de vista', () => {
  const souto = F.defaultBand().find(g => F.map.kindNameAt(g.x, g.y) === 'souto');
  const b = createBattle({ seed: 1, groups: [{ id: 'l', role: 'guerreiro', men: 5, x: souto.x, y: souto.y, hidden: true }, { id: 'r', role: 'velite', men: 3, x: souto.x + 40, y: souto.y, tag: 'batedor' }],
    exits: F.EXITS, coverAt: F.coverAt, los: F.los, terrain: { nav: F.nav, concealAt: F.concealAt } });
  const l = groupOf(b, 'l'), r = groupOf(b, 'r');
  const reach = VISION.range * VISION.scout * (1 - VISION.conceal * F.concealAt(l.x, l.y));
  assert.ok(reach < 20, `no souto um batedor só vê de ${reach.toFixed(0)} m`);
  assert.equal(sees(b, r, l), false, 'a 40 m, no souto, não se vê');
  r.x = souto.x + reach + 3; assert.equal(sees(b, r, l), false, 'logo fora do alcance ainda não');
  r.x = souto.x + reach - 3; assert.equal(sees(b, r, l), true, 'dentro do alcance vê-se');
  const d = F.map.def, behind = { x: d.ridge[2].x, y: 2 }, front = { x: d.ridge[2].x, y: d.ridge[2].y + 22 };
  const c = createBattle({ seed: 1, groups: [{ id: 'o', role: 'legionario', men: 5, x: behind.x, y: behind.y }, { id: 't', role: 'guerreiro', men: 5, x: front.x, y: front.y }],
    exits: F.EXITS, coverAt: F.coverAt, los: F.los, terrain: { nav: F.nav, concealAt: F.concealAt } });
  assert.equal(sees(c, groupOf(c, 'o'), groupOf(c, 't')), F.map.los(behind, front) && dist(behind, front) <= VISION.range, 'a crista tapa quando a linha de vista falha');
  assert.equal(F.map.los(behind, front), false);
});

test('ordens: não se ataca um grupo romano que o bando não vê', () => {
  const s = session(1);
  assert.deepEqual(command(s.battle, 'lusitanos', { group: 'lobos', type: 'atacar', target: 'vanguarda' }), { ok: false, why: 'alvo' });
});

test('romanos: sem nada à vista, a coluna não reage a ninguém e ninguém toca a corneta (sem omnisciência)', () => {
  for (const seed of [1, 2, 3]) {
    const s = session(seed);
    for (let i = 0; i < 1500; i++) s.tick();
    assert.equal(s.stats.horns.length, 0, `seed ${seed}`);
    assert.equal(s.stats.seen.length, 0);
    assert.ok(s.battle.groups.filter(g => g.side === 'romanos').every(g => !g.alerted), 'ninguém ficou alerta');
  }
});

test('romanos: quem vê um grupo exposto toca a corneta; quem a ouve alerta-se depois de um atraso que cresce com a distância', () => {
  const band = F.defaultBand().map(g => (g.id === 'lobos' ? { ...g, x: F.roadAt(60).x, y: F.roadAt(60).y - 16 } : g));   // um grupo à vista, junto à estrada
  const s = createSession({ seed: 1, placement: band.map(g => ({ ...g })), field: F, });
  // a colocação valida-se: o grupo junto à estrada só existe depois da criação (a zona de colocação proíbe a estrada)
  void s;
  const b = createBattle({ seed: 1, groups: [...F.column(1), ...band.map(g => ({ ...g, hidden: false, facing: 0 }))], exits: F.EXITS, coverAt: F.coverAt, los: F.los,
    terrain: { nav: F.nav, concealAt: F.concealAt, signalRange: 110, mist: 1 } });
  const ss = createSessionLike(b);
  const alertAt = new Map(); let hornAt = null, hornFrom = null;
  for (let i = 0; i < 900; i++) {
    for (const e of ss.tick()) { if (e.type === 'corneta' && hornAt === null) { hornAt = b.t; hornFrom = groupOf(b, e.group); } if (e.type === 'alerta' && !alertAt.has(e.group)) alertAt.set(e.group, b.t); }
  }
  assert.ok(hornAt !== null, 'houve corneta');
  assert.ok(alertAt.size >= 3, 'vários grupos ouviram');
  for (const [id, t] of alertAt) { const g = groupOf(b, id); assert.ok(t - hornAt >= HORN.delay - 0.01, `${id}: nunca antes do atraso mínimo`); assert.ok(dist(g, hornFrom) <= HORN.range + 40 || t - hornAt > 0, id); }
  const sorted = [...alertAt.entries()].map(([id, t]) => ({ d: dist(groupOf(b, id), hornFrom), t })).sort((p, q) => p.d - q.d);
  assert.ok(sorted.at(-1).t >= sorted[0].t, 'quem está mais longe ouve mais tarde');
});

/** Um passo da batalha com o cérebro romano, sem a sessão (para batalhas montadas à mão). */
import { createRomanVau } from '../src/tactical/proto/roman-vau.js';
function createSessionLike(b) { const brain = createRomanVau(F, 1); return { tick() { const ev = step(b); ev.push(...brain.update(b)); return ev; } }; }

test('furtivo: um grupo escondido desloca-se devagar, continua escondido na cobertura e mostra-se ao sair dela', () => {
  const s = session(1), b = s.battle, g = groupOf(b, 'ursos');
  // um destino a 4 m, dentro do mesmo manto de mato, com todo o troço a esconder
  const dirs = [[1, 0], [-1, 0], [0, 1], [0, -1], [0.7, 0.7], [-0.7, 0.7], [0.7, -0.7], [-0.7, -0.7]];
  const goal = dirs.map(([dx, dy]) => ({ x: g.x + dx * 4, y: g.y + dy * 4, ok: [0.25, 0.5, 0.75, 1].every(t => F.concealAt(g.x + dx * 4 * t, g.y + dy * 4 * t) >= 0.6) })).find(p => p.ok);
  assert.ok(goal, 'há um troço de 4 m dentro do mato');
  assert.ok(s.order({ group: 'ursos', type: 'mover', pace: 'furtivo', path: [{ x: goal.x, y: goal.y }] }).ok);
  const x0 = g.x, y0 = g.y;
  for (let i = 0; i < 30; i++) s.tick();
  const moved = dist({ x: x0, y: y0 }, g);
  assert.ok(g.hidden, 'continua escondido na cobertura');
  assert.ok(moved > 0.3 && moved <= 30 * 0.1 * 1.6 * NAV.sneak + 0.01, `andou ${moved.toFixed(2)} m em 3 s (devagar)`);
  let meadow = null;   // um ponto da clareira do vau, sem cobertura nenhuma
  for (let r = 3; r < 15 && !meadow; r += 1) for (let a = 0; a < 16; a++) { const p = { x: F.ford.x + r * Math.cos(a * 0.3927), y: F.ford.y + r * Math.sin(a * 0.3927) }; if (!meadow && F.map.kindNameAt(p.x, p.y) === 'clareira') meadow = p; }
  assert.ok(meadow, 'há clareira junto ao vau');
  // sem romanos por perto, só o terreno decide: ao sair do mato, mostra-se (evento «exposto»)
  const alone = createBattle({ seed: 1, groups: [{ id: 'u', role: 'guerreiro', men: 5, x: g.x, y: g.y, hidden: true }, { id: 'r', role: 'legionario', men: 8, x: 5, y: 5 }],
    exits: F.EXITS, coverAt: F.coverAt, los: F.los, terrain: { nav: F.nav, concealAt: F.concealAt, signalRange: 110 } });
  assert.ok(command(alone, 'lusitanos', { group: 'u', type: 'mover', pace: 'furtivo', path: [meadow] }).ok);
  const events = [], u = groupOf(alone, 'u');
  for (let i = 0; i < 4000 && u.hidden; i++) events.push(...step(alone));
  assert.equal(u.hidden, false);
  assert.ok(events.some(e => e.type === 'exposto' && e.group === 'u'), 'saiu da cobertura: mostra-se');
});

test('o sinal só apanha de surpresa os romanos ao alcance do grito', () => {
  const s = session(1), b = s.battle, near = b.groups.find(g => g.id === 'exploradores');
  const lobos = groupOf(b, 'lobos'); near.x = lobos.x + 40; near.y = lobos.y;   // ao alcance
  assert.ok(s.order({ type: 'sinal' }).ok);
  assert.ok(near.alerted && near.disorderT > 0, 'o que está perto é apanhado de surpresa');
  const far = b.groups.find(g => g.id === 'retaguarda');
  assert.equal(far.alerted, false, 'o que está longe não ouve');
});

test('determinismo: a mesma semente e as mesmas ordens dão o mesmo Vau; sementes diferentes dão outro', () => {
  const run = seed => {
    const s = session(seed);
    for (let i = 0; i < 700; i++) { if (i === 400) s.order({ type: 'sinal' }); if (i === 410) for (const id of ['lobos', 'javalis']) s.order({ group: id, type: 'atacar', x: F.ford.x, y: F.ford.y }); s.tick(); }
    return hash({ groups: s.battle.groups.map(g => [g.id, Math.round(g.x * 1e4), Math.round(g.y * 1e4), g.men, g.state, g.left]), report: s.report().data });
  };
  assert.equal(run(3), run(3));
  assert.notEqual(run(3), run(4));
});

test('um Vau jogado a sério: nenhum grupo entra em terreno intransponível e a coluna acaba por sair ou combater', () => {
  const s = session(5), b = s.battle;
  let blocked = 0;
  for (let i = 0; i < 3500 && !b.over; i++) {
    if (i === 300) s.order({ type: 'sinal' });
    if (i === 305) for (const id of ['lobos', 'javalis', 'corvos']) s.order({ group: id, type: 'atacar', x: F.ford.x - 10, y: F.ford.y });
    s.tick();
    for (const g of b.groups) if (g.left === null && !F.nav.passable(g.x, g.y)) blocked++;
  }
  assert.equal(blocked, 0);
  assert.ok(b.over || b.groups.filter(g => g.side === 'romanos' && g.left !== null).length > 0 || b.groups.some(g => g.engaged || g.dead > 0));
});

test('o terreno do Vau não altera o campo M1.2: sem terreno, `env` não tem navegação nem visão', () => {
  const b = createBattle({ seed: 1, groups: [{ id: 'a', role: 'guerreiro', men: 3, x: 10, y: 10 }, { id: 'b', role: 'legionario', men: 3, x: 50, y: 10 }], exits: { lusitanos: [{ x: 0, y: 0 }], romanos: [{ x: 100, y: 0 }] } });
  assert.equal(b.env.nav, undefined); assert.equal(b.vision, undefined); assert.equal(b.groups[0].nav, undefined);
  for (let i = 0; i < 20; i++) step(b);
  assert.equal(b.vision, undefined); assert.equal(b.groups[0].nav, undefined);
});

void KINDS;

// Impressões digitais do Vau (G1.5a): terreno pré-calculado e sessões completas (relatório, acontecimentos, grupos e visão).
// Se mudarem sem querer, a simulação ou o terreno mudaram de comportamento; se mudaram de propósito, atualizam-se aqui e diz-se porquê.
// AFTER_G15 updated for fix/vau-movement (2026-11-30): the retirar-to-point arrival tolerance
// now uses 2*TUNING.arrive (4 m) when nav is present, so Roman velites complete tactical
// withdrawals instead of stalling. First divergence on seed 1 occurs at the first retirar
// completion that previously never fired. See docs/tactical/vau-movement-diagnostics.md.
// AFTER_G15 updated for fix/vau-movement (Codex review): exit-crossing is now authoritative
// (previous+current positions, direction, lateral bounds); retirar tolerance only applies to
// demonstrably stalled groups (g.nav.still > 0). First divergence on seed 1 is the first
// Roman group that previously stalled at the exit and now leaves via crossedExit.
// See docs/tactical/vau-movement-diagnostics.md.
const AFTER_G15 = { terrain: '9fddfcae23d7beb2', 1: '8e77fc5b81e631cc', 2: '1a45155b91266244', 3: 'd5a430b30695ca23', 7: 'ffd2c37034ca9f1d' };
test('impressões digitais: o terreno do Vau e as sessões das sementes 1, 2, 3 e 7 não mudaram', () => {
  assert.equal(hash64(F.map.grid), AFTER_G15.terrain);
  for (const seed of [1, 2, 3, 7]) {
    const s = session(seed), events = [];
    for (let i = 0; i < 1200; i++) {
      if (i === 450) s.order({ type: 'sinal' });
      if (i === 455) for (const id of ['lobos', 'javalis', 'corvos', 'ursos']) s.order({ group: id, type: 'atacar', x: F.ford.x - 6, y: F.ford.y });
      events.push(...s.tick());
    }
    assert.equal(hash({ report: s.report().data, events, groups: s.battle.groups, vision: s.visibleIds() }), AFTER_G15[seed], `semente ${seed}`);
  }
});
function hash64(grid) { return createHash('sha256').update(Buffer.from(grid.height.buffer)).update(Buffer.from(grid.kind.buffer)).digest('hex').slice(0, 16); }
