// Robôs de estratégia do protótipo da emboscada (patrulha M1.2) e do comboio (G1), nas sementes 1–20. Serve para comparar revisões:
//   node tools/tactical-bots.mjs [--root <checkout>] [--json]
// `--root` aponta para outro checkout (por exemplo uma worktree da revisão anterior) e importa o código de lá.
// Os robôs jogam pior do que uma pessoa: só mostram se a mesma situação muda de resultado entre revisões.
import path from 'node:path';
import { parseArgs } from 'node:util';
import { pathToFileURL, fileURLToPath } from 'node:url';

const { values } = parseArgs({ options: { root: { type: 'string' }, json: { type: 'boolean', default: false } } });
const root = path.resolve(values.root || path.join(path.dirname(fileURLToPath(import.meta.url)), '..'));
const load = rel => import(pathToFileURL(path.join(root, rel)).href);
const { groupOf } = await load('src/tactical/sim.js');
const { WOODS } = await load('src/tactical/proto/field.js');
const { createSession, defaultPlacement, placeGroup } = await load('src/tactical/proto/session.js');

const SEEDS = Array.from({ length: 20 }, (_, i) => i + 1);
const until = (s, pred) => { while (!s.battle.over && !pred()) s.tick(); };
const mine = s => s.battle.groups.filter(g => g.side === 'lusitanos' && g.left === null && g.state === 'ativo' && !g.hidden);
const nearestWood = g => WOODS.reduce((b, w) => (!b || Math.hypot(g.x - w.x, g.y - w.y) < Math.hypot(g.x - b.x, g.y - b.y) ? w : b), null);
const placed = spots => { const p = defaultPlacement(); for (const [id, x, y] of spots) placeGroup(p, id, x, y); return p; };
const PINCER = [['lobos', 82, 35], ['javalis', 70, 73], ['corvos', 100, 79], ['fundeiros', 110, 42]];

function pincer(seed) {
  const s = createSession({ seed, placement: placed(PINCER) });
  until(s, () => groupOf(s.battle, 'velites').x >= 76);
  s.order({ type: 'sinal' });
  s.order({ group: 'lobos', type: 'atacar', target: 'velites' });
  s.order({ group: 'javalis', type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'corvos', type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'fundeiros', type: 'atacar', target: 'vanguarda' });
  return s;
}
function rear(seed) {
  const s = createSession({ seed, placement: placed([['lobos', 50, 31], ['javalis', 70, 73], ['corvos', 82, 35], ['fundeiros', 100, 79]]) });
  until(s, () => groupOf(s.battle, 'retaguarda').x >= 62);
  s.order({ type: 'sinal' });
  for (const id of ['lobos', 'javalis', 'corvos']) s.order({ group: id, type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'fundeiros', type: 'atacar', target: 'velites' });
  return s;
}
function frontal(seed) {
  const s = createSession({ seed });
  s.order({ type: 'sinal' });
  for (const id of ['lobos', 'javalis', 'corvos', 'fundeiros']) s.order({ group: id, type: 'atacar', target: 'vanguarda' });
  return s;
}
function exposed(seed) {
  const p = defaultPlacement();
  for (const g of p) placeGroup(p, g.id, g.x, 42);
  const s = createSession({ seed, placement: p });
  until(s, () => groupOf(s.battle, 'velites').x >= 76);
  s.order({ type: 'sinal' });
  s.order({ group: 'lobos', type: 'atacar', target: 'velites' });
  s.order({ group: 'javalis', type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'corvos', type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'fundeiros', type: 'atacar', target: 'vanguarda' });
  return s;
}
function turtle(seed) {
  const s = createSession({ seed, placement: placed([['lobos', 82, 35], ['javalis', 78, 30], ['corvos', 86, 38], ['fundeiros', 80, 40]]) });
  until(s, () => groupOf(s.battle, 'velites').x >= 76);
  s.order({ type: 'sinal' });
  return s;
}
/** Os Wolves ficam na orla norte (como na Batalha 2 da auditoria); os outros escondidos; sinal tardio e ataque geral. */
function lateSignalExposedWolves(seed) {
  const s = createSession({ seed, placement: placed([['javalis', 82, 35], ['corvos', 50, 35], ['fundeiros', 110, 42]]) });
  until(s, () => s.battle.t >= 9);
  s.order({ group: 'lobos', type: 'atacar', x: 50, y: 28 });
  until(s, () => s.progress() >= 0.68);
  s.order({ type: 'sinal' });
  for (const id of ['lobos', 'javalis', 'corvos', 'fundeiros']) s.order({ group: id, type: 'atacar', target: 'retaguarda' });
  return s;
}

/** Depois do início: de 1 em 1 s, quem é apanhado por dois romanos recua para o bosque mais perto; os livres atacam quem entra no mato. */
function react(s) {
  while (!s.battle.over) {
    const t1 = s.battle.t; until(s, () => s.battle.t >= t1 + 1);
    const rom = s.battle.groups.filter(g => g.side === 'romanos' && g.left === null && g.state === 'ativo');
    const inWoods = rom.find(g => g.rough);
    for (const g of mine(s)) {
      if (g.order.type === 'retirar') continue;
      if (rom.filter(r => r.engaged && r.target === g.id).length >= 2) { const w = nearestWood(g); s.order({ group: g.id, type: 'retirar', x: w.x, y: w.y }); }
      else if (!g.engaged && inWoods) s.order({ group: g.id, type: 'atacar', target: inWoods.id });
    }
  }
}
/** Aos `secs` segundos todos recuam para o bosque w2 e esperam; quem estiver livre ataca um romano que entre no mato. */
const fallBackToWoods = secs => s => {
  const t0 = s.battle.t, w = WOODS[1];
  until(s, () => s.battle.t >= t0 + secs);
  for (const g of mine(s)) s.order({ group: g.id, type: 'retirar', x: w.x, y: w.y });
  while (!s.battle.over) {
    const t1 = s.battle.t; until(s, () => s.battle.t >= t1 + 1);
    const inWoods = s.battle.groups.find(g => g.side === 'romanos' && g.left === null && g.state === 'ativo' && g.rough);
    for (const g of mine(s)) {
      if (g.engaged || g.order.type === 'retirar') continue;
      if (inWoods) s.order({ group: g.id, type: 'atacar', target: inWoods.id });
      else if (g.order.type === 'atacar' && g.order.target) s.order({ group: g.id, type: 'retirar', x: w.x, y: w.y });
    }
  }
};

const STRATEGIES = [
  ['Tenaz, sem ordens depois do sinal', pincer],
  ['Tenaz, a reagir', pincer, react],
  ['Ataque à retaguarda', rear],
  ['Carga frontal, sem ordens', frontal],
  ['Carga frontal, recuo para o bosque aos 10 s', frontal, fallBackToWoods(10)],
  ['Grupos à vista, sem ordens', exposed],
  ['Todos no mato à espera depois do sinal', turtle],
  ['Wolves expostos, sinal a 68 % (Batalha 2)', lateSignalExposedWolves],
];

const rows = STRATEGIES.map(([name, make, after]) => {
  const out = {}; let losses = 0, combat = 0;
  for (const seed of SEEDS) {
    const s = make(seed);
    if (after) after(s);
    until(s, () => false);
    const r = s.report().data;
    out[r.outcome] = (out[r.outcome] || 0) + 1;
    losses += r.lusitanians.dead; combat += r.combatSeconds;
  }
  return { name, outcomes: out, meanLosses: Math.round(losses / SEEDS.length * 10) / 10, meanCombat: Math.round(combat / SEEDS.length) };
});

// --- comboio («A Coluna do Vau»): o que importa é o grau do raide, não só o desfecho da batalha ---
const ONE_SIDE = [['lobos', 70, 70], ['javalis', 85, 72], ['corvos', 100, 74], ['fundeiros', 115, 72]];
const liveCarts = s => s.carts().filter(c => c.state === 'romano');
const leadCart = s => Math.max(-99, ...liveCarts(s).map(c => c.x));
const nearestCart = (s, g) => liveCarts(s).sort((a, b) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(b.x - g.x, b.y - g.y))[0];
/** Comboio com o bando em `spots`, sinal quando o primeiro carro chega a x = 72. */
function convoyAt(spots) {
  return seed => {
    const s = createSession({ seed, op: 'comboio', placement: placed(spots) });
    until(s, () => leadCart(s) >= 72);
    s.order({ type: 'sinal' });
    return s;
  };
}
const send = (s, ids, type) => { for (const id of ids) { const c = nearestCart(s, groupOf(s.battle, id)); if (c) s.order({ group: id, type, cart: c.id }); } };
const escortFight = s => { s.order({ group: 'lobos', type: 'atacar', target: 'velites' }); s.order({ group: 'fundeiros', type: 'atacar', target: 'vanguarda' }); };
/** Tomar dois carros e levá-los; o resto do bando prende a escolta; ao fim de 20 s retira todos. */
const snatch = s => {
  escortFight(s); send(s, ['javalis', 'corvos'], 'tomar');
  until(s, () => s.battle.t > s.stats.signalAt + 20 || s.carts().some(c => c.state === 'nosso'));
  for (const c of s.carts().filter(c => c.state === 'nosso' && c.tow)) s.order({ group: c.tow, type: 'retirar' });
  until(s, () => s.battle.t > s.stats.signalAt + 20); s.order({ type: 'retirar-bando' });
};
/** Queimar com três grupos (cada um o seu carro mais perto) e retirar aos 30 s. */
const burnAndVanish = s => {
  s.order({ group: 'fundeiros', type: 'atacar', target: 'retaguarda' }); send(s, ['javalis', 'corvos', 'lobos'], 'queimar');
  until(s, () => !liveCarts(s).length || s.battle.t > s.stats.signalAt + 30); s.order({ type: 'retirar-bando' });
};
/** Atacar só a escolta e ficar com o que restar. */
const destroyEscort = s => {
  s.order({ group: 'lobos', type: 'atacar', target: 'velites' });
  for (const id of ['javalis', 'corvos']) s.order({ group: id, type: 'atacar', target: 'retaguarda' });
  s.order({ group: 'fundeiros', type: 'atacar', target: 'vanguarda' });
};
/** Tomar e retirar o bando assim que o primeiro carro é nosso. */
const grabAndGo = s => {
  escortFight(s); send(s, ['javalis', 'corvos'], 'tomar');
  until(s, () => s.carts().some(c => c.state === 'nosso') || s.battle.t > s.stats.signalAt + 40); s.order({ type: 'retirar-bando' });
};
const nothing = s => s;

// --- Vau (G1.5a): campo com terreno, 35 contra 66, visão e corneta. Estratégias pela mesma interface que o jogador: só usam o que se vê ---
const vauRoot = await load('src/tactical/maps/vau-field.js').catch(() => null);
const vauField = vauRoot?.vauField?.();
const vauSession = vauField ? (seed => createSession({ seed, placement: vauField.defaultBand(), field: vauField })) : null;
const VAU_TIME = 420;
const seenRomans = s => s.visibleIds().map(id => groupOf(s.battle, id)).filter(g => g && g.left === null && g.state === 'ativo');
const nearestRoman = (s, from) => seenRomans(s).reduce((b, g) => (!b || Math.hypot(g.x - from.x, g.y - from.y) < Math.hypot(b.x - from.x, b.y - from.y) ? g : b), null);
const alive = s => s.battle.groups.filter(g => g.side === 'lusitanos' && g.left === null && g.state === 'ativo');
/** Dá a todos os grupos do bando a ordem de atacar o romano visível mais perto (de 3 em 3 s, pela mesma regra do jogador). */
const attackNearest = s => { for (const g of alive(s)) { const t = nearestRoman(s, g); if (t) s.order({ group: g.id, type: 'atacar', target: t.id }); } };
function vauRun(name, { wait, after }) {
  return seed => {
    const s = vauSession(seed), b = s.battle;
    let signalled = false, combatStart = null;
    while (!b.over && b.t < VAU_TIME) {
      s.tick();
      if (!signalled && wait(s)) { s.order({ type: 'sinal' }); signalled = true; combatStart = b.t; attackNearest(s); }
      if (signalled && Math.round(b.t * 10) % 30 === 0) after(s, b.t - combatStart);
    }
    return s;
  };
}
const headAtFord = s => { const g = seenRomans(s).filter(x => ['vanguarda', 'hastados', 'velites'].includes(x.id)).reduce((m, x) => Math.max(m, x.x), -99); return g > vauField.ford.x - 28; };
const VAU = [
  ['Vau: deixar passar (nunca dar o sinal)', seed => { const s = vauSession(seed); while (!s.battle.over && s.battle.t < VAU_TIME) s.tick(); return s; }],
  ['Vau: emboscada quando a cabeça chega ao vau', vauRun('vau', { wait: headAtFord, after: attackNearest })],
  ['Vau: golpe e fuga (retira 25 s depois do sinal)', vauRun('fuga', { wait: headAtFord, after: (s, dt) => { attackNearest(s); if (dt >= 25) s.order({ type: 'retirar-bando' }); } })],
  ['Vau: atacar a cabeça logo que a vejam', vauRun('cabeca', { wait: s => seenRomans(s).some(g => g.id === 'vanguarda'), after: attackNearest })],
  ['Vau: todos contra o primeiro romano visível', vauRun('todos', { wait: s => seenRomans(s).length > 0, after: attackNearest })],
  ['Vau: emboscada com a coluna esticada (cauda no vau)', vauRun('cauda', { wait: s => seenRomans(s).some(g => g.id === 'escolta2' && Math.hypot(g.x - vauField.ford.x, g.y - vauField.ford.y) < 45), after: attackNearest })],
];
if (vauSession) for (const [name, make] of VAU) {
  const outcomes = {}; let lus = 0, rom = 0, time = 0, horns = 0;
  for (const seed of SEEDS) {
    const s = make(seed), r = s.report().data;
    const o = r.outcome ?? 'tempo';
    outcomes[o] = (outcomes[o] || 0) + 1; lus += r.lusitanians.dead; rom += r.romans.dead + r.romans.fled; time += s.battle.t; horns += r.horns.length;
  }
  const n = SEEDS.length, mean = v => Math.round(v / n * 10) / 10;
  rows.push({ name, op: 'vau', outcomes, meanLusDead: mean(lus), meanRomanOut: mean(rom), meanTime: Math.round(time / n), meanHorns: mean(horns) });
}

const probe = createSession({ seed: 1, op: 'comboio' });
const CONVOY = probe.op === 'comboio' ? [   // uma revisão anterior ao G1 (--root) não tem comboio: só a patrulha
  ['Comboio: não fazer nada', convoyAt(PINCER), nothing],
  ['Comboio: tomar dois carros e fugir', convoyAt(PINCER), snatch],
  ['Comboio: queimar e sumir', convoyAt(PINCER), burnAndVanish],
  ['Comboio: destruir a escolta', convoyAt(PINCER), destroyEscort],
  ['Comboio: tomar um e retirar logo', convoyAt(PINCER), grabAndGo],
  ['Comboio: de um só lado, destruir a escolta', convoyAt(ONE_SIDE), destroyEscort],
  ['Comboio: de um só lado, tomar e fugir', convoyAt(ONE_SIDE), snatch],
] : [];
for (const [name, make, after] of CONVOY) {
  const grades = {}, out = {}; let losses = 0, food = 0, arms = 0;
  for (const seed of SEEDS) {
    const s = make(seed);
    after(s);
    until(s, () => false);
    const r = s.report().data;
    grades[r.raid.grade] = (grades[r.raid.grade] || 0) + 1; out[r.outcome] = (out[r.outcome] || 0) + 1;
    losses += r.lusitanians.dead; food += r.raid.food; arms += r.raid.arms;
  }
  const n = SEEDS.length, mean = v => Math.round(v / n * 10) / 10;
  rows.push({ name, op: 'comboio', grades, outcomes: out, meanLosses: mean(losses), meanFood: mean(food), meanArms: mean(arms) });
}

if (values.json) console.log(JSON.stringify(rows, null, 1));
else for (const r of rows) {
  if (r.op === 'vau') console.log(`${r.name.padEnd(54)} ${JSON.stringify(r.outcomes).padEnd(36)} baixas suas ${String(r.meanLusDead).padStart(4)}  romanos fora ${String(r.meanRomanOut).padStart(4)}  ${r.meanTime} s  cornetas ${r.meanHorns}`);
  else if (r.op === 'comboio') console.log(`${r.name.padEnd(48)} ${JSON.stringify(r.grades).padEnd(44)} baixas ${String(r.meanLosses).padStart(4)}  espólio ${r.meanFood} comida, ${r.meanArms} armas`);
  else console.log(`${r.name.padEnd(48)} ${JSON.stringify(r.outcomes).padEnd(44)} baixas ${String(r.meanLosses).padStart(4)}  combate ${r.meanCombat} s`);
}
