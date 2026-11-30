// Simulação da batalha tática: grupos, passo fixo, movimento, combate, rotura e fim.
// Módulo puro (sem DOM nem Three.js) e determinista: a mesma semente e as mesmas ordens dão sempre a mesma batalha.
import { makeRng } from '../campaign/rng.js';
import { DT, SIDES, ROLES, TUNING, CARGO, NAV } from './data.js';
import { dist, bearing, wrap, contactDistance, inContact, disordered, routThreshold, meleeDamage, volleyDamage, sideOf, radius } from './combat.js';
import { createCargo, cartOf, cartLive, touches, capSpeed, stepCargo, settleCargo, raidOf } from './cargo.js';
import { stepVision } from './vision.js';
import { VISION } from './data.js';

/** Ordens que um grupo aceita. 'sinal' é do lado inteiro, não de um grupo. */
export const ORDERS = ['atacar', 'manter', 'retirar', 'mover'];
/** Ordens sobre carros, só em batalhas com carros (comboio): ir tomá-lo (e rebocá-lo) ou queimá-lo. */
export const CART_ORDERS = ['tomar', 'queimar'];
/** Desfechos: vitoria e derrota do ponto de vista dos lusitanos. */
export const OUTCOMES = ['vitoria', 'derrota', 'retirada', 'escapou', 'tempo'];

const enemyOf = side => (side === 'lusitanos' ? 'romanos' : 'lusitanos');
const onField = g => g.left === null;
/** Pode combater: em campo, vivo e sem ter quebrado. */
const able = g => onField(g) && g.state === 'ativo';
const nearest = (from, list) => list.reduce((best, g) => (!best || dist(from, g) < dist(from, best) ? g : best), null);

/**
 * Cria uma batalha.
 * @param {object} setup
 * @param {number} setup.seed
 * @param {{id:string, role:string, men:number, x:number, y:number, facing?:number, hidden?:boolean, order?:object}[]} setup.groups
 *   o lado vem do papel (data.ROLES); `hidden` só para quem espera o sinal
 * @param {{lusitanos:{x:number,y:number}[], romanos:{x:number,y:number}[]}} setup.exits saídas do campo de cada lado
 * @param {(x:number, y:number) => number} [setup.coverAt] cobertura ∈ [0, 1] num ponto (terreno: PR T2)
 * @param {(a:{x,y}, b:{x,y}) => boolean} [setup.los] linha de vista entre dois pontos (terreno: PR T2)
 * @param {number} [setup.maxTime]
 * @param {object[]} [setup.cargo] carros de um comboio (cargo.js `createCargo`); sem eles a batalha é a de sempre
 * @param {object} [setup.terrain] campo com mapa (G1.5a): `nav` (nav.js), `exitGates`, `concealAt`, `rangeMul(a, b)`, `mist`, `signalRange`;
 *   sem ele, a batalha é a de sempre (movimento reto, sem visão por distância)
 * @returns {object} estado da batalha (dados simples; `env` guarda as funções do terreno)
 */
export function createBattle({ seed, groups, exits, coverAt = () => 0, los = () => true, maxTime = TUNING.maxTime, cargo, terrain }) {
  const bad = why => { throw new Error(why); };
  const finite = Number.isFinite;
  if (!Array.isArray(groups)) bad('grupos: é preciso uma lista');
  if (typeof coverAt !== 'function') bad('coverAt: é preciso uma função');
  if (typeof los !== 'function') bad('los: é preciso uma função');
  if (!(finite(maxTime) && maxTime > 0)) bad('maxTime: é preciso um número positivo');
  for (const side of SIDES) {
    const list = exits?.[side];
    if (!Array.isArray(list) || !list.length || !list.every(p => finite(p?.x) && finite(p?.y))) bad(`saídas de ${side}: é preciso pelo menos um ponto {x, y} finito`);
  }
  const ids = new Set();
  const list = groups.map(s => {
    const role = ROLES[s?.role];
    if (!role) bad(`papel desconhecido: ${s?.role}`);
    if (typeof s.id !== 'string' || !s.id) bad('id do grupo: é preciso um texto não vazio');
    if (ids.has(s.id)) bad(`grupo repetido: ${s.id}`);
    ids.add(s.id);
    if (!(typeof s.men === 'number' && finite(s.men) && s.men >= 1)) bad(`homens de ${s.id}: é preciso um número ≥ 1`);
    if (!finite(s.x) || !finite(s.y)) bad(`posição de ${s.id}: x e y têm de ser números finitos`);
    if (s.facing !== undefined && !finite(s.facing)) bad(`frente de ${s.id}: tem de ser um número finito`);
    const men = Math.floor(s.men);
    return {
      id: s.id, side: role.side, role: s.role, men, start: men, dead: 0, wounds: 0,
      x: s.x, y: s.y, facing: s.facing ?? 0,
      hidden: !!s.hidden, alerted: role.side === 'lusitanos',   // os romanos começam em marcha, sem alerta
      state: 'ativo', left: null, disorderT: 0, chargeT: 0, run: 0, engaged: false, target: null, rough: false, flankOn: null,
      reloadT: 0, ammo: role.ranged ? role.ranged.ammo : 0,
      order: { type: 'manter' },
      ...(s.tag ? { tag: s.tag } : {}),   // marca opcional (batedor): só nos campos com mapa
    };
  });
  const battle = { seed, t: 0, tick: 0, groups: list, exits: structuredClone(exits), signals: [], over: null, log: [], maxTime,
    rng: makeRng(Math.max(1, Math.floor(seed) || 1)), env: { coverAt, los, ...(terrain ?? {}) } };
  if (cargo !== undefined) battle.cargo = createCargo(cargo, ids);   // só existe com carros: as outras batalhas ficam iguais
  if (battle.env.nav) stepVision(battle);   // com mapa, a visão existe desde o primeiro instante
  groups.forEach((s, i) => {   // as ordens iniciais passam pelas mesmas regras das ordens dadas depois
    if (!s.order) return;
    const r = parseOrder(battle, list[i], s.order);
    if (r.why) bad(`ordem inicial de ${s.id}: ${r.why}`);
    list[i].order = r.order;
  });
  return battle;
}

/**
 * Lê uma ordem para o grupo `g`: devolve { order } normalizada (cópia) ou { why } com o motivo da recusa.
 * Só se ataca um grupo inimigo que está em campo e que o lado vê (os escondidos não se veem).
 */
function parseOrder(battle, g, cmd) {
  if (battle.cargo && CART_ORDERS.includes(cmd?.type)) {   // um carro ainda no campo; tomar um carro que outro grupo já reboca não
    const c = cartOf(battle, cmd.cart);
    if (!c || !cartLive(c) || (cmd.type === 'tomar' && c.state === 'nosso' && c.tow && c.tow !== g.id)) return { why: 'carro' };
    return { order: { type: cmd.type, cart: c.id } };
  }
  if (!ORDERS.includes(cmd?.type)) return { why: 'ordem' };
  const finite = Number.isFinite;
  if (cmd.type === 'atacar') {
    if (cmd.target !== undefined) {
      const t = groupOf(battle, cmd.target);
      if (!t || t.side === g.side || !onField(t) || t.hidden || (battle.vision && !battle.vision[g.side].includes(t.id))) return { why: 'alvo' };   // com mapa, só se ataca o que o lado vê
      return { order: { type: 'atacar', target: t.id } };
    }
    if (finite(cmd.x) && finite(cmd.y)) return { order: { type: 'atacar', x: cmd.x, y: cmd.y } };
    return { why: 'alvo' };
  }
  if (cmd.type === 'mover') {
    const path = cmd.path;
    if (!Array.isArray(path) || !path.length || !path.every(p => finite(p?.x) && finite(p?.y))) return { why: 'caminho' };
    const pace = cmd.pace === 'marcha' ? 'marcha' : cmd.pace === 'furtivo' && battle.env.nav ? 'furtivo' : 'corrida';   // furtivo: só com mapa
    const order = { type: 'mover', path: path.map(p => ({ x: p.x, y: p.y })), pace, leave: !!cmd.leave };
    if (order.leave && battle.env.exitGates) {
      const gate = gateFor(battle, g, cmd.exitId), end = path.at(-1);
      if (!gate || gateDepth(gate, end.x, end.y) <= 0 || Math.abs(gateLateral(gate, end.x, end.y)) > gate.halfWidth) {
        return { why: 'saida' };
      }
      order.exitId = gate.id;
    }
    return { order };
  }
  if (cmd.type === 'retirar' && battle.env.preparation && cmd.exitId !== undefined) {
    if (g.side !== 'lusitanos' || cmd.x !== undefined || cmd.y !== undefined || !gateFor(battle, g, cmd.exitId)) return { why: 'saida' };
    return { order: { type: 'retirar', exitId: cmd.exitId, quiet: true } };
  }
  if (cmd.type === 'retirar' && (cmd.x !== undefined || cmd.y !== undefined)) {   // recuar para um ponto: larga o combate mas fica no campo
    if (!finite(cmd.x) || !finite(cmd.y)) return { why: 'alvo' };
    return { order: { type: 'retirar', x: cmd.x, y: cmd.y } };
  }
  return { order: { type: cmd.type } };
}

/** Procura um grupo pelo id. */
export const groupOf = (battle, id) => battle.groups.find(g => g.id === id) || null;

/**
 * Dá uma ordem. `cmd.type`: 'sinal' (do lado) ou uma de ORDERS com `cmd.group`.
 * atacar: `target` (id de grupo inimigo) ou `x`,`y`; mover: `path` [{x,y}…], `pace` 'marcha'|'corrida', `leave` (sai no fim);
 * retirar: sem ponto sai do campo pela saída mais próxima; com `x`,`y` larga o combate, recua até lá e fica a manter.
 * Um grupo escondido aceita a ordem mas só a cumpre depois do sinal (ou de ser descoberto).
 * @returns {{ok:true} | {ok:false, why:string}}
 */
export function command(battle, side, cmd) {
  const no = why => ({ ok: false, why });
  if (battle.over) return no('acabou');
  if (!SIDES.includes(side)) return no('lado');
  if (cmd?.type === 'sinal') {
    if (battle.signals.includes(side)) return no('sinal-dado');
    battle.signals.push(side);
    battle.log.push({ t: battle.t, side, type: 'sinal' });
    signal(battle, side);
    return { ok: true };
  }
  if (cmd?.type === 'retirar-bando') {   // o lado inteiro deixa o campo; quem está escondido sai sem se mostrar, quem reboca leva o carro
    const list = battle.groups.filter(g => g.side === side && able(g));
    if (!list.length) return no('indisponivel');
    for (const g of list) g.order = { type: 'retirar', quiet: true };
    battle.log.push({ t: battle.t, side, type: 'retirar-bando' });
    return { ok: true };
  }
  if (!ORDERS.includes(cmd?.type) && !(battle.cargo && CART_ORDERS.includes(cmd?.type))) return no('ordem');
  const g = groupOf(battle, cmd.group);
  if (!g || g.side !== side) return no('grupo');
  if (!able(g)) return no('indisponivel');
  const { order, why } = parseOrder(battle, g, cmd);
  if (why) return no(why);
  g.order = order;
  battle.log.push({ t: battle.t, side, ...cmd });
  return { ok: true };
}

/** O sinal: os escondidos do lado aparecem, e todo o inimigo ainda sem alerta é apanhado de surpresa. */
function signal(battle, side, events = null) {
  for (const g of battle.groups) {
    if (!onField(g)) continue;
    if (g.side === side && g.hidden) { g.hidden = false; events?.push({ type: 'revelado', group: g.id }); }
  }
  for (const g of battle.groups) {
    if (!onField(g) || g.side === side) continue;
    const range = battle.env.signalRange;   // com mapa, só quem está ao alcance do grito é apanhado de surpresa
    if (range === undefined || battle.groups.some(o => o.side === side && onField(o) && dist(o, g) <= range)) surprise(battle, g);
  }
  if (battle.env.nav) battle.signalAt = battle.t;
}

/** Alerta um grupo; se ainda não estava alerta, fica desordenado `TUNING.surprise` segundos. */
function surprise(battle, g) {
  if (g.alerted) return;
  g.alerted = true;
  g.disorderT = TUNING.surprise;
}

/**
 * Revela um grupo escondido que o inimigo descobriu (por exemplo, a IA romana a ver alguém fora do mato).
 * `by`: id do grupo inimigo que o viu, que fica alerta sem surpresa. Devolve true se o grupo estava escondido.
 */
export function reveal(battle, id, by = null) {
  const g = groupOf(battle, id);
  if (!g || !onField(g) || !g.hidden) return false;
  g.hidden = false;
  const finder = by === null ? null : groupOf(battle, by);
  if (finder && finder.side !== g.side && onField(finder)) finder.alerted = true;
  return true;
}

/** Põe um grupo em alerta sem o desordenar (viu o inimigo antes de ser atacado). Devolve true se mudou. */
export function alert(battle, id) {
  const g = groupOf(battle, id);
  if (!g || !onField(g) || g.alerted) return false;
  g.alerted = true;
  return true;
}

/** Saída mais próxima do lado do grupo. */
const exitOf = (battle, g) => nearest(g, battle.exits[g.side]);
const nearestGate = (battle, g) => nearest(g, battle.env.exitGates[g.side]);

const gateFor = (battle, g, id) => battle.env.exitGates?.[g.side].find(gate => gate.id === id);
const gateDepth = (gate, x, y) => (x - gate.x) * gate.nx + (y - gate.y) * gate.ny;
const gateLateral = (gate, x, y) => (y - gate.y) * gate.nx - (x - gate.x) * gate.ny;

function moveThroughGate(battle, g, gate, speed) {
  const x = g.x, y = g.y, before = gateDepth(gate, x, y);
  // Regroup on the inner side if the group started outside or missed the opening.
  const offset = before < 0 ? 3 : -3;
  const destination = { x: gate.x + gate.nx * offset, y: gate.y + gate.ny * offset };
  moveTo(g, destination, speed, false, battle);
  const after = gateDepth(gate, g.x, g.y);
  if (before >= 0 || after < 0) return false;
  const t = -before / (after - before);
  return Math.abs(gateLateral(gate, x + (g.x - x) * t, y + (g.y - y) * t)) <= gate.halfWidth;
}

/** Avança o grupo para `to` à velocidade `speed`; devolve true se chegou. Atualiza a frente e o caminho corrido (`charging`: conta para a carga). */
function moveTo(g, to, speed, charging = true, battle = null) {
  if (battle?.env.convoy) speed *= battle.env.convoy.speedMultiplier(g.id);
  if (battle?.env.nav) return battle.env.nav.move(battle, g, to, speed, charging);   // com mapa: caminhos, terreno e separação
  const d = dist(g, to), step = speed * DT, moved = Math.min(d, step);
  if (d > 1e-9) g.facing = bearing(g, to);
  if (d <= step) { g.x = to.x; g.y = to.y; } else { g.x += (to.x - g.x) / d * step; g.y += (to.y - g.y) / d * step; }
  g.run = charging ? g.run + moved : 0;   // só a correr se ganha balanço para a carga; em marcha, não
  return dist(g, to) <= TUNING.arrive;
}

/** Roda a frente do grupo para `to`, à velocidade TUNING.turnRate. */
function turnTo(g, to) {
  const want = bearing(g, to), d = wrap(want - g.facing), max = TUNING.turnRate * DT;
  g.facing = wrap(g.facing + Math.max(-max, Math.min(max, d)));
}

/** O grupo deixa o campo: `how` = 'retirou' | 'fugiu' | 'escapou'. */
function leave(g, how, events) {
  g.left = how;
  events.push({ type: 'saiu', group: g.id, how, men: g.men });
}

function leaveThroughGate(battle, g, how, gate, events) {
  if (battle.env.convoy && g.side === 'lusitanos' && how === 'retirou') {
    battle.convoyCrossings.push({ g, gate });
  } else {
    leave(g, how, events);
  }
}

/** Inimigos visíveis e em campo de `g` (os escondidos não se veem). */
const foesOf = (battle, g) => {
  const seen = battle.vision?.[g.side];   // com mapa, só se combate com o que o lado vê (ou que está em corpo a corpo)
  return battle.groups.filter(o => o.side !== g.side && onField(o) && !o.hidden && (!seen || seen.includes(o.id) || inContact(g, o)));
};
/** Alcance de uma arma de arremesso de `g` sobre `t`: com mapa, quem está mais alto chega mais longe. */
const reachOf = (battle, g, t, range) => (battle.env.rangeMul ? range * battle.env.rangeMul(g, t) : range);

/** Movimento e escolha do alvo de um grupo. Devolve o alvo corpo a corpo, o alvo de uma salva, ou nada. */
function act(battle, g, events) {
  const role = ROLES[g.role];
  if (g.state === 'debandada') {   // foge para a saída, sem combater
    const speed = role.speed * TUNING.routed.speed;
    const arrived = battle.env.exitGates
      ? moveThroughGate(battle, g, gateFor(battle, g, g.routExitId ??= nearestGate(battle, g).id), speed)
      : moveTo(g, exitOf(battle, g), speed, true, battle);
    if (arrived) leave(g, 'fugiu', events);
    return null;
  }
  const sneaking = g.order.type === 'mover' && g.order.pace === 'furtivo' && battle.env.nav;   // com mapa, um grupo escondido pode deslocar-se sem se mostrar
  if (g.hidden && !(g.order.type === 'retirar' && g.order.quiet) && !sneaking) return null;   // escondido: só a retirada do bando o põe em movimento
  if (g.order.type === 'retirar') {   // retirada: larga o combate (vira as costas) e sai pela saída mais próxima, ou recua até um ponto
    g.engaged = false;
    const order = g.order, inField = order.x !== undefined;
    const speed = capSpeed(battle, g, role.speed);
    if (!inField && battle.env.exitGates) {
      const gate = gateFor(battle, g, order.exitId ??= nearestGate(battle, g).id);
      const boost = battle.env.preparation?.withdrawalFactor(battle, g, gate.id) ?? 1;
      if (moveThroughGate(battle, g, gate, speed * boost)) leaveThroughGate(battle, g, 'retirou', gate, events);
      return null;
    }
    const to = inField ? order : exitOf(battle, g);
    const x = g.x, y = g.y;
    const arrived = moveTo(g, to, speed, false, battle);
    // Count actual consecutive blocked ticks for this order, including nav replans.
    if (inField && battle.env.nav && !arrived && g.x === x && g.y === y && dist(g, to) <= TUNING.arrive * 2) {
      order.stillTicks = (order.stillTicks ?? 0) + 1;
    } else if (order.stillTicks !== undefined) {
      delete order.stillTicks;
    }
    if (arrived || order.stillTicks >= NAV.stuckTicks) {
      if (inField) { g.order = { type: 'manter' }; events.push({ type: 'recuou', group: g.id }); }
      else leave(g, 'retirou', events);
    }
    return null;
  }
  const foes = foesOf(battle, g);
  const touching = foes.filter(o => inContact(g, o));
  const wasEngaged = g.engaged;
  g.engaged = touching.some(able);
  if (touching.length) {   // em corpo a corpo: pára e luta; primeiro contra quem ainda luta (o alvo que tinha, se é um deles), só depois contra quem foge
    const fighting = touching.filter(able), pool = fighting.length ? fighting : touching;
    const t = pool.find(o => o.id === g.target) || nearest(g, pool);
    if (!wasEngaged && g.run >= TUNING.charge.minRun) { g.chargeT = TUNING.charge.time; events.push({ type: 'carga', group: g.id, target: t.id }); }
    g.run = 0;
    g.target = t.id;
    turnTo(g, t);
    return { melee: t };
  }
  const o = g.order;
  if (o.type === 'tomar' || o.type === 'queimar') {   // ir ao carro e ficar encostado (cargo.js conta o tempo para o tomar ou queimar)
    const c = cartOf(battle, o.cart);
    if (!c || !cartLive(c) || (o.type === 'tomar' && c.state === 'nosso' && c.tow && c.tow !== g.id)) { g.order = { type: 'manter' }; return fire(battle, g, foes); }
    if (touches(g, c)) { g.run = 0; turnTo(g, c); return null; }
    const stop = radius(g.men) + CARGO.reach - 0.3, d = dist(g, c);
    moveTo(g, { x: c.x + (g.x - c.x) / d * stop, y: c.y + (g.y - c.y) / d * stop }, capSpeed(battle, g, role.speed), true, battle);
    return null;
  }
  if (o.type === 'atacar' && o.target !== undefined) {
    const t = groupOf(battle, o.target);
    if (!t || !onField(t)) { g.order = { type: 'manter' }; return fire(battle, g, foes); }
    if (t.hidden) return fire(battle, g, foes);
    g.target = t.id;
    if (role.ranged && g.ammo > 0 && dist(g, t) <= reachOf(battle, g, t, role.ranged.range) * 0.95 && battle.env.los(g, t)) { turnTo(g, t); return fire(battle, g, [t]); }   // sem linha de vista, aproxima-se
    const stop = contactDistance(g, t) - 0.05, d = dist(g, t);
    if (d > stop) moveTo(g, { x: t.x + (g.x - t.x) / d * stop, y: t.y + (g.y - t.y) / d * stop }, capSpeed(battle, g, role.speed), true, battle);
    return null;
  }
  if (o.type === 'atacar' || o.type === 'mover') {
    const path = o.type === 'atacar' ? [{ x: o.x, y: o.y }] : o.path;
    const speed = capSpeed(battle, g, o.pace === 'marcha' ? role.march : o.pace === 'furtivo' ? role.march * NAV.sneak : role.speed);
    if (o.type === 'mover' && o.leave && battle.env.exitGates && path.length === 1) {
      const gate = gateFor(battle, g, o.exitId);
      if (gate && moveThroughGate(battle, g, gate, speed)) {
        leaveThroughGate(battle, g, g.side === 'romanos' ? 'escapou' : 'retirou', gate, events);
      }
      return null;
    }
    if (moveTo(g, path[0], speed, o.pace !== 'marcha' && o.pace !== 'furtivo', battle)) {
      if (path.length > 1 && o.type === 'mover') path.shift();
      else if (o.type === 'mover' && o.leave) leave(g, g.side === 'romanos' ? 'escapou' : 'retirou', events);
      else g.order = { type: 'manter' };
    }
    return null;
  }
  g.run = 0;   // parado
  return fire(battle, g, foes);
}

/** Um grupo parado com armas de arremesso escolhe o alvo mais perto, ao alcance e à vista. */
function fire(battle, g, foes) {
  const r = ROLES[g.role].ranged;
  if (!r || g.ammo <= 0 || g.reloadT > 0) return null;
  const inRange = foes.filter(o => dist(g, o) <= reachOf(battle, g, o, r.range) && battle.env.los(g, o));
  const t = inRange.find(o => o.id === g.target) || nearest(g, inRange);
  if (!t) return null;
  turnTo(g, t);
  return { volley: t };
}

/**
 * Avança a batalha um passo de DT segundos.
 * @returns {object[]} acontecimentos do passo (revelado, terreno, carga, flanco, salva, baixas, quebrou, saiu, fim)
 */
export function step(battle) {
  if (battle.over) return [];
  const events = [], { rng } = battle;
  battle.tick++;
  battle.t = Math.round(battle.tick * DT * 1000) / 1000;
  for (const g of battle.groups) {
    if (!onField(g)) continue;
    g.disorderT = Math.max(0, g.disorderT - DT);
    g.chargeT = Math.max(0, g.chargeT - DT);
    g.reloadT = Math.max(0, g.reloadT - DT);
    const c = battle.env.coverAt(g.x, g.y), rough = Number.isFinite(c) && c >= TUNING.roughCover;
    if (rough !== g.rough && ROLES[g.role].formation) events.push({ type: 'terreno', group: g.id, rough });   // a formação desfaz-se ou refaz-se
    g.rough = rough;
  }
  // escondidos tocados por um inimigo são descobertos (quem os encontra fica alerta, sem surpresa)
  for (const g of battle.groups) {
    if (!onField(g) || !g.hidden) continue;
    const finder = battle.groups.find(o => o.side !== g.side && able(o) && !o.hidden && inContact(g, o));
    if (finder) { g.hidden = false; finder.alerted = true; events.push({ type: 'revelado', group: g.id, by: finder.id }); }
  }
  // movimento e alvos: tudo decidido sobre o mesmo instante, o dano é aplicado depois, de uma vez
  if (battle.env.convoy) battle.convoyCrossings = [];
  const hits = new Map();
  const hit = (t, dmg) => hits.set(t.id, (hits.get(t.id) || 0) + dmg);
  const jitter = () => 1 + (rng.next() * 2 - 1) * TUNING.jitter;
  for (const g of battle.groups) {
    if (!onField(g)) continue;
    const a = act(battle, g, events);
    if (!a || !able(g)) continue;
    if (a.melee) {
      hit(a.melee, meleeDamage(g, a.melee, DT) * jitter());
      const side = sideOf(a.melee, g);   // um ataque pelo flanco ou pelas costas é anunciado uma vez por alvo
      if (side !== 'frente' && g.flankOn !== a.melee.id) { g.flankOn = a.melee.id; events.push({ type: 'flanco', group: g.id, target: a.melee.id, side }); }
      else if (side === 'frente' && g.flankOn === a.melee.id) g.flankOn = null;
      surprise(battle, a.melee);
    } else if (a.volley) {
      const t = a.volley, r = ROLES[g.role].ranged;
      const dmg = volleyDamage(g, t, battle.env.coverAt(t.x, t.y)) * jitter();
      hit(t, dmg);
      g.reloadT = r.reload; g.ammo--;
      events.push({ type: 'salva', group: g.id, target: t.id });
      surprise(battle, t);
    }
  }
  for (const g of battle.groups) {
    const dmg = hits.get(g.id);
    if (!(dmg > 0) || !Number.isFinite(dmg) || !onField(g)) continue;   // nunca deixar um NaN entrar nas contas
    const hp = ROLES[g.role].hp;
    g.wounds += dmg;
    const deaths = Math.min(g.men, Math.floor(g.wounds / hp));
    if (!deaths) continue;
    g.wounds -= deaths * hp; g.men -= deaths; g.dead += deaths;
    events.push({ type: 'baixas', group: g.id, n: deaths });
    if (g.men === 0) { g.state = 'destruido'; g.left = 'morto'; g.wounds = 0; events.push({ type: 'destruido', group: g.id }); }
  }
  for (const g of battle.groups) {
    if (!able(g) || g.dead / g.start < routThreshold(g)) continue;
    g.state = 'debandada'; g.engaged = false;
    events.push({ type: 'quebrou', group: g.id });
  }
  if (battle.env.nav) {
    for (const g of battle.groups) {   // quem se desloca em silêncio e sai do mato, mostra-se
      if (g.side !== 'lusitanos' || !g.hidden || !onField(g) || g.order.type !== 'mover' || g.order.pace !== 'furtivo') continue;
      if (battle.env.concealAt(g.x, g.y) < 0.5) { g.hidden = false; events.push({ type: 'exposto', group: g.id }); }
    }
    if (battle.tick % VISION.every === 0) stepVision(battle);
  }
  if (battle.env.convoy) {
    const exits = [];
    for (const { g, gate } of battle.convoyCrossings) {
      if (!able(g) || battle.groups.some(o => o.side !== g.side && able(o) && inContact(g, o))) continue;
      leave(g, 'retirou', events);
      exits.push({ groupId: g.id, exitId: gate.id });
    }
    events.push(...battle.env.convoy.afterCombat(battle, exits));
    const result = battle.env.convoy.result();
    if (result) {
      const grade = result.grade;
      finish(battle, grade === 'failure' ? 'derrota' : grade === 'withdrawal' ? 'retirada' : 'vitoria', events);
    }
    return events;
  }
  if (battle.cargo) stepCargo(battle, events);
  const end = outcomeOf(battle);
  if (end) finish(battle, end, events);
  return events;
}

/** Corre a batalha até acabar ou até `seconds` segundos de jogo. Devolve todos os acontecimentos. */
export function run(battle, seconds = Infinity) {
  const out = [], until = battle.t + seconds;
  while (!battle.over && battle.t < until - 1e-9) out.push(...step(battle));
  return out;
}

/** Homens de um lado por destino: em campo, mortos, fugidos, retirados, escapados. */
function tally(battle, side) {
  const s = { start: 0, alive: 0, dead: 0, fled: 0, withdrawn: 0, escaped: 0 };
  for (const g of battle.groups) {
    if (g.side !== side) continue;
    s.start += g.start; s.dead += g.dead;
    if (g.left === null) s.alive += g.men;
    else if (g.left === 'fugiu') s.fled += g.men;
    else if (g.left === 'retirou') s.withdrawn += g.men;
    else if (g.left === 'escapou') s.escaped += g.men;
  }
  return s;
}

/**
 * O desfecho, se a batalha acabou neste instante; senão null.
 * - Nenhum romano pode combater: «escapou» se saíram em ordem mais romanos do que os mortos e fugidos; senão «vitoria».
 * - Nenhum lusitano pode combater: «retirada» se ninguém quebrou nem morreu tudo (só saíram em ordem); senão «derrota».
 * - Passou o tempo máximo: «tempo».
 */
export function outcomeOf(battle) {
  if (battle.env.convoy) return battle.over;
  const lus = battle.groups.filter(g => g.side === 'lusitanos'), rom = battle.groups.filter(g => g.side === 'romanos');
  if (!lus.some(able)) return lus.some(g => g.left === 'retirou') && !lus.some(g => g.state === 'debandada' || g.left === 'fugiu') ? 'retirada' : 'derrota';
  if (!rom.some(able)) {
    const r = tally(battle, 'romanos'), broken = r.dead + r.fled + rom.filter(g => g.left === null).reduce((n, g) => n + g.men, 0);
    return r.escaped > broken ? 'escapou' : 'vitoria';
  }
  return battle.t >= battle.maxTime - 1e-9 ? 'tempo' : null;
}

/** Fecha a batalha: quem ainda estava em debandada no campo conta como fugido. */
function finish(battle, outcome, events) {
  for (const g of battle.groups) if (g.left === null && g.state === 'debandada') leave(g, 'fugiu', events);
  if (battle.cargo) settleCargo(battle, events);
  battle.over = outcome;
  events.push({ type: 'fim', outcome, t: battle.t });
}

/**
 * Resumo da batalha: desfecho (ou null), tempo e contas de homens por lado.
 * Em cada lado: start = alive + dead + fled + withdrawn + escaped, sempre. Num comboio, `cargo` (cargo.js `raidOf`).
 */
export function summary(battle) {
  const s = { outcome: battle.over, t: battle.t, lusitanos: tally(battle, 'lusitanos'), romanos: tally(battle, 'romanos') };
  if (battle.cargo) s.cargo = raidOf(battle);   // só num comboio: o que aconteceu aos carros e o grau do raide
  return s;
}

export { enemyOf, disordered };
