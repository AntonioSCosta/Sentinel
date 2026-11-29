// Guerrilha V1, G1: carros de um comboio no simulador tático (cargo.js + sim.js). Puro e determinista.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { DT, CARGO } from '../src/tactical/data.js';
import { createBattle, command, step, run, summary, groupOf } from '../src/tactical/sim.js';
import { createCargo, cartOf, raidOf } from '../src/tactical/cargo.js';
import { ambush } from '../src/tactical/scenarios.js';
import { createSession, defaultPlacement, placeGroup } from '../src/tactical/proto/session.js';

// Estrada a direito em y = 0, de oeste para este; o bando sai pelo norte, a coluna pelas pontas da estrada.
const EXITS = { lusitanos: [{ x: 60, y: -100 }], romanos: [{ x: 0, y: 0 }, { x: 200, y: 0 }] };
const ROUTE = [{ x: 100, y: 0 }, { x: 200, y: 0 }];
const march = x => ({ type: 'mover', path: [{ x, y: 0 }, { x: 200, y: 0 }], pace: 'marcha', leave: true });

/** Um carro com escolta em marcha, e um grupo do bando ao lado da estrada (à vista, sem esconder). */
function convoy({ seed = 1, escort = true, band = { x: 60, y: -20 }, hidden = false, cart = { x: 12, y: 0 }, route = ROUTE } = {}) {
  const groups = [{ id: 'g', role: 'guerreiro', men: 5, x: band.x, y: band.y, facing: Math.PI / 2, hidden }];
  if (escort) groups.push({ id: 'escolta', role: 'legionario', men: 4, x: 20, y: 0, facing: 0, order: march(100) });
  else groups.push({ id: 'longe', role: 'legionario', men: 4, x: 190, y: 40, facing: 0 });
  return createBattle({ seed, exits: EXITS, groups, cargo: [{ id: 'c1', ...cart, route }] });
}
const until = (b, pred, max = 4000) => { for (let i = 0; i < max && !b.over && !pred(); i++) step(b); };
const eventsUntil = (b, pred, max = 4000) => { const out = []; for (let i = 0; i < max && !b.over && !pred(); i++) out.push(...step(b)); return out; };

test('um carro segue a estrada com escolta por perto e pára sem ela', () => {
  const b = convoy();
  const c = cartOf(b, 'c1'), x0 = c.x;
  run(b, 5);
  assert.ok(c.x > x0 + 5 && c.moving, `com escolta anda (${x0} → ${c.x})`);
  const alone = convoy({ escort: false });
  run(alone, 5);
  assert.equal(cartOf(alone, 'c1').x, 12, 'sem escolta capaz a menos de CARGO.guard metros o condutor não sai do sítio');
  assert.equal(cartOf(alone, 'c1').moving, false);
});

test('um carro que chega ao fim da estrada escapa para Roma', () => {
  const b = convoy({ cart: { x: 26, y: 0 }, route: [{ x: 40, y: 0 }] });
  const ev = eventsUntil(b, () => cartOf(b, 'c1').state !== 'romano');
  assert.equal(cartOf(b, 'c1').state, 'escapou');
  assert.ok(ev.some(e => e.type === 'carro-escapou' && e.cart === 'c1'));
  assert.equal(raidOf(b).escaparam, 1);
});

test('tomar: o grupo vai ao carro e, encostado sem escolta por perto, toma-o ao fim de CARGO.takeTime segundos', () => {
  const b = convoy({ escort: false });
  assert.deepEqual(command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' }), { ok: true });
  let touchedAt = null;
  const ev = [], g = groupOf(b, 'g'), c = cartOf(b, 'c1');
  while (!b.over && c.state !== 'nosso') {
    ev.push(...step(b));
    if (touchedAt === null && Math.hypot(g.x - c.x, g.y - c.y) <= 1.6 * Math.sqrt(5) / 2 + CARGO.reach) touchedAt = b.t;
  }
  assert.equal(c.state, 'nosso');
  assert.equal(c.tow, 'g', 'quem o tomou reboca-o');
  assert.ok(b.t - touchedAt >= CARGO.takeTime - DT - 1e-9, `precisou de estar encostado ${CARGO.takeTime} s (${(b.t - touchedAt).toFixed(1)} s)`);
  assert.ok(ev.some(e => e.type === 'carro-tomado' && e.cart === 'c1' && e.group === 'g'));
  assert.equal(groupOf(b, 'g').order.type, 'manter', 'tomado o carro, o grupo fica à espera de ordens');
});

test('com escolta romana por perto não se toma um carro', () => {
  const b = createBattle({ seed: 2, exits: EXITS, cargo: [{ id: 'c1', x: 50, y: 0, route: ROUTE }], groups: [
    { id: 'g', role: 'guerreiro', men: 5, x: 50, y: -20, facing: Math.PI / 2 },
    { id: 'escolta', role: 'legionario', men: 4, x: 50, y: 10, facing: -Math.PI / 2 },   // a 10 m do carro (guarda), longe do grupo
  ] });
  command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' });
  run(b, 15);
  assert.equal(cartOf(b, 'c1').state, 'romano');
  assert.equal(cartOf(b, 'c1').take, 0);
});

test('levar: quem reboca não passa de CARGO.towSpeed e, ao sair do campo em ordem, leva o carro', () => {
  const b = convoy({ escort: false });
  command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' });
  until(b, () => cartOf(b, 'c1').state === 'nosso');
  command(b, 'lusitanos', { group: 'g', type: 'retirar' });
  const g = groupOf(b, 'g');
  let fastest = 0;
  const ev = [];
  while (!b.over && g.left === null) { const x = g.x, y = g.y; ev.push(...step(b)); if (g.left === null) fastest = Math.max(fastest, Math.hypot(g.x - x, g.y - y)); }
  assert.ok(fastest <= CARGO.towSpeed * DT + 1e-9, `a reboque anda no máximo ${CARGO.towSpeed} m/s (${(fastest / DT).toFixed(2)})`);
  assert.equal(cartOf(b, 'c1').state, 'levado');
  assert.ok(ev.some(e => e.type === 'carro-levado' && e.cart === 'c1'));
  const r = summary(b).cargo;
  assert.deepEqual([r.levados, r.food, r.arms, r.grade], [1, CARGO.load.food, CARGO.load.arms, 'triunfo']);
});

test('queimar: encostado CARGO.burnTime segundos, o carro arde; nega a carga a Roma sem dar saque', () => {
  const b = convoy({ escort: false });
  command(b, 'lusitanos', { group: 'g', type: 'queimar', cart: 'c1' });
  const ev = eventsUntil(b, () => cartOf(b, 'c1').state !== 'romano');
  assert.equal(cartOf(b, 'c1').state, 'queimado');
  assert.ok(ev.some(e => e.type === 'carro-queimado'));
  assert.equal(groupOf(b, 'g').order.type, 'manter');
  const r = raidOf(b);
  assert.deepEqual([r.queimados, r.food, r.grade], [1, 0, 'negado']);
  assert.deepEqual(command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' }), { ok: false, why: 'carro' }, 'um carro queimado já não se toma');
});

test('um carro que arde liberta quem ia tomá-lo: a ordem passa a manter (não fica presa num carro que já não existe)', () => {
  const groups = [{ id: 'g', role: 'guerreiro', men: 5, x: 60, y: -20, facing: Math.PI / 2 }, { id: 'h', role: 'guerreiro', men: 5, x: 12, y: -70, facing: Math.PI / 2 },
    { id: 'longe', role: 'legionario', men: 4, x: 190, y: 40, facing: 0 }];
  const b = createBattle({ seed: 1, exits: EXITS, groups, cargo: [{ id: 'c1', x: 12, y: 0, route: ROUTE }] });
  command(b, 'lusitanos', { group: 'g', type: 'queimar', cart: 'c1' });
  command(b, 'lusitanos', { group: 'h', type: 'tomar', cart: 'c1' });
  until(b, () => cartOf(b, 'c1').state !== 'romano');
  assert.equal(cartOf(b, 'c1').state, 'queimado', 'quem queima chega primeiro');
  assert.deepEqual(groupOf(b, 'h').order, { type: 'manter' });
});

test('largar e retomar: se quem reboca deixa de combater, o carro fica; os romanos retomam-no encostados sem lusitanos', () => {
  const b = createBattle({ seed: 1, exits: EXITS, cargo: [{ id: 'c1', x: 12, y: 0, route: ROUTE }], groups: [
    { id: 'g', role: 'guerreiro', men: 5, x: 60, y: -20 }, { id: 'h', role: 'guerreiro', men: 3, x: 150, y: -60 },   // `h` fica longe: a batalha continua
    { id: 'longe', role: 'legionario', men: 4, x: 190, y: 40 } ] });
  command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' });
  until(b, () => cartOf(b, 'c1').state === 'nosso');
  groupOf(b, 'g').state = 'debandada';   // quebrou: já não reboca nada
  const dropped = step(b);
  assert.ok(dropped.some(e => e.type === 'carro-largado'));
  assert.equal(cartOf(b, 'c1').tow, null);
  const c = cartOf(b, 'c1'), r = groupOf(b, 'longe');
  r.x = c.x + 3; r.y = c.y + 2; r.alerted = true;   // um romano chega ao carro
  const ev = eventsUntil(b, () => c.state === 'romano', 100);
  assert.equal(c.state, 'romano');
  assert.ok(ev.some(e => e.type === 'carro-retomado' && e.group === 'longe'));
});

test('retirar o bando: todos saem, até os escondidos (sem se mostrar), e o que rebocam vai com eles', () => {
  const b = convoy({ escort: false, hidden: true });
  assert.deepEqual(command(b, 'lusitanos', { type: 'retirar-bando' }), { ok: true });
  const g = groupOf(b, 'g'), y0 = g.y;
  step(b);
  assert.ok(g.y < y0 && g.hidden, 'sai sem esperar pelo sinal e continua escondido');
  run(b);
  assert.equal(b.over, 'retirada');
  assert.equal(summary(b).lusitanos.withdrawn, 5);
  assert.equal(summary(b).cargo.grade, 'fracasso');
  assert.equal(cartOf(b, 'c1').end, 'perdido', 'o carro que ficou na estrada é de Roma');
});

test('fim com carros no campo: sem romanos ficam para o bando; sem o bando ficam para Roma', () => {
  const won = convoy({ escort: false });
  groupOf(won, 'longe').state = 'debandada';
  run(won);
  assert.equal(won.over, 'vitoria');
  assert.deepEqual([cartOf(won, 'c1').end, summary(won).cargo.tomados, summary(won).cargo.grade], ['tomado', 1, 'triunfo']);
});

test('graus do raide: triunfo, saque, negado e fracasso', () => {
  const fake = states => ({ cargo: states.map((end, i) => ({ id: `c${i}`, state: end, end: ['tomado', 'perdido'].includes(end) ? end : null, load: { food: 10, arms: 2 } })) });
  assert.equal(raidOf(fake(['levado', 'queimado'])).grade, 'triunfo');
  assert.equal(raidOf(fake(['levado', 'escapou'])).grade, 'saque');
  assert.equal(raidOf(fake(['tomado', 'escapou', 'escapou'])).grade, 'saque');
  assert.equal(raidOf(fake(['queimado', 'escapou'])).grade, 'negado');
  assert.equal(raidOf(fake(['escapou', 'perdido'])).grade, 'fracasso');
  assert.equal(raidOf({}).grade, null, 'sem carros não há grau');
});

test('ordens de carros recusadas sem mexer em nada', () => {
  const b = convoy({ escort: false });
  assert.deepEqual(command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'nenhum' }), { ok: false, why: 'carro' });
  assert.deepEqual(command(b, 'lusitanos', { group: 'g', type: 'queimar' }), { ok: false, why: 'carro' });
  const plain = ambush(1);
  assert.deepEqual(command(plain, 'lusitanos', { group: 'fundeiros', type: 'tomar', cart: 'c1' }), { ok: false, why: 'ordem' }, 'sem comboio não há ordens de carros');
  const two = createBattle({ seed: 1, exits: EXITS, cargo: [{ id: 'c1', x: 50, y: 0, route: ROUTE }], groups: [
    { id: 'a', role: 'guerreiro', men: 4, x: 50, y: -4 }, { id: 'b', role: 'guerreiro', men: 4, x: 46, y: -12 }, { id: 'r', role: 'legionario', men: 4, x: 190, y: 40 } ] });
  command(two, 'lusitanos', { group: 'a', type: 'tomar', cart: 'c1' });
  until(two, () => cartOf(two, 'c1').state === 'nosso');
  assert.deepEqual(command(two, 'lusitanos', { group: 'b', type: 'tomar', cart: 'c1' }), { ok: false, why: 'carro' }, 'um carro já rebocado por outro grupo não se toma');
});

test('carros inválidos são recusados ao criar a batalha', () => {
  const groups = [{ id: 'g', role: 'guerreiro', men: 3, x: 0, y: 0 }, { id: 'r', role: 'legionario', men: 3, x: 10, y: 0 }];
  const make = cargo => () => createBattle({ seed: 1, exits: EXITS, groups, cargo });
  assert.throws(make('x'), /lista/);
  assert.throws(make([{ id: 'g', x: 0, y: 0, route: [] }]), /repetido/, 'o id não pode ser o de um grupo');
  assert.throws(make([{ id: 'c', x: 0, y: 0, route: [] }, { id: 'c', x: 0, y: 0, route: [] }]), /repetido/);
  assert.throws(make([{ id: 'c', x: NaN, y: 0, route: [] }]), /posição/);
  assert.throws(make([{ id: 'c', x: 0, y: 0, route: [{ x: 1 }] }]), /caminho/);
  assert.throws(make([{ id: 'c', x: 0, y: 0, route: [], load: { food: -1, arms: 0 } }]), /carga/);
  assert.equal(createCargo([]).length, 0);
});

test('determinismo: a mesma semente e as mesmas ordens dão o mesmo comboio', () => {
  const play = () => {
    const b = convoy({ seed: 7 });
    const ev = [...run(b, 12)];
    command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' });
    ev.push(...run(b));
    return JSON.stringify([ev, summary(b), b.cargo]);
  };
  assert.equal(play(), play());
});

test('conservação de homens num comboio disputado', () => {
  const b = convoy({ seed: 3 });
  command(b, 'lusitanos', { group: 'g', type: 'tomar', cart: 'c1' });
  while (!b.over) {
    step(b);
    for (const side of ['lusitanos', 'romanos']) {
      const c = summary(b)[side];
      assert.equal(c.alive + c.dead + c.fled + c.withdrawn + c.escaped, c.start);
    }
  }
});

// Batalhas sem carros ficam bit a bit iguais às de antes do G1 (impressões digitais gravadas antes da mudança).
const BEFORE_G1 = {
  'ambush-1': 'dde6dbb4fe7c8943', 'session-1': '5fa923dddbaf3a2b', 'ambush-2': '52520651006b0f60', 'session-2': 'c0c792ad79c7fcfa',
  'ambush-3': '121e116fce5b5b1c', 'session-3': '2a844b18af16dc68', 'ambush-7': 'f11e9e4172d39163', 'session-7': '60a2b4e91c986b04',
  'ambush-42': '96f6ba708725fb22', 'session-42': 'b7d6e254f351a90b',
};
test('sem carros, a emboscada e a patrulha M1.2 dão exatamente o mesmo que antes do comboio', () => {
  const hash = v => createHash('sha256').update(JSON.stringify(v)).digest('hex').slice(0, 16);
  for (const seed of [1, 2, 3, 7, 42]) {
    const b = ambush(seed); run(b, 25); command(b, 'lusitanos', { type: 'sinal' });
    for (const g of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) command(b, 'lusitanos', { group: g, type: 'atacar', target: 'legionarios' });
    const ev = run(b);
    assert.equal(hash([summary(b), ev, b.groups]), BEFORE_G1[`ambush-${seed}`], `emboscada, semente ${seed}`);
    assert.equal('cargo' in summary(b), false);
    const p = defaultPlacement(); for (const [id, x, y] of [['lobos', 82, 35], ['javalis', 70, 73], ['corvos', 100, 79], ['fundeiros', 110, 42]]) placeGroup(p, id, x, y);
    const s = createSession({ seed, placement: p }), evs = [];
    while (!s.battle.over && s.battle.t < 30) evs.push(...s.tick());
    s.order({ type: 'sinal' });
    for (const g of ['lobos', 'javalis', 'corvos', 'fundeiros']) s.order({ group: g, type: 'atacar', target: 'retaguarda' });
    while (!s.battle.over) evs.push(...s.tick());
    assert.equal(hash([s.report().data, evs, s.battle.groups]), BEFORE_G1[`session-${seed}`], `patrulha M1.2, semente ${seed}`);
  }
});
