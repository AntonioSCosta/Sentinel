// Carros do comboio: o primeiro objeto com estado do campo tático (Guerrilha V1, G1). Puro e determinista, sem sorteios.
// Estados: 'romano' (na estrada, segue se tiver escolta), 'nosso' (tomado; reboca-o quem o tomou), e os finais
// 'levado' (saiu do campo a reboque), 'queimado', 'escapou' (chegou ao fim da estrada) — e, ao fechar a batalha,
// 'tomado' (ficou no campo, já sem romanos) ou 'perdido' (ficou no campo, já sem o bando).
// A simulação (`sim.js`) chama `stepCargo` em cada passo e `settleCargo` no fim; o resto é para o ecrã e o relatório.
// Novos objetos com estado (obstáculos, fogo, iscas: G4) devem entrar pelo mesmo caminho: dados em `data.js`, passo aqui.
import { DT, CARGO } from './data.js';
import { dist, bearing, radius } from './combat.js';

const LIVE = ['romano', 'nosso'];
const onField = g => g.left === null;
const able = g => onField(g) && g.state === 'ativo';
export const canWorkCargo = g => able(g) && !g.hidden && !g.engaged;
/** O carro ainda está no campo (pode ser tomado, rebocado, queimado)? */
export const cartLive = c => LIVE.includes(c.state);
/** O grupo `g` toca no carro `c`? */
export const touches = (g, c) => dist(g, c) <= radius(g.men) + CARGO.reach;

/**
 * Lê e valida a lista de carros de um cenário. Cada carro: `id`, `x`, `y`, `route` (pontos da estrada à frente, por ordem;
 * no fim, o carro escapa), `load` opcional {food, arms}. Lança um erro com o motivo se algo estiver mal.
 */
export function createCargo(list, groupIds = new Set()) {
  const bad = why => { throw new Error(why); };
  const finite = Number.isFinite, count = n => Number.isSafeInteger(n) && n >= 0;
  if (!Array.isArray(list)) bad('carros: é preciso uma lista');
  const ids = new Set();
  return list.map(c => {
    if (typeof c?.id !== 'string' || !c.id) bad('id do carro: é preciso um texto não vazio');
    if (ids.has(c.id) || groupIds.has(c.id)) bad(`carro repetido: ${c.id}`);
    ids.add(c.id);
    if (!finite(c.x) || !finite(c.y)) bad(`posição de ${c.id}: x e y têm de ser números finitos`);
    if (!Array.isArray(c.route) || !c.route.every(p => finite(p?.x) && finite(p?.y))) bad(`caminho de ${c.id}: lista de pontos {x, y}`);
    const load = c.load ?? CARGO.load;
    if (!count(load.food) || !count(load.arms)) bad(`carga de ${c.id}: comida e armas inteiras ≥ 0`);
    return { id: c.id, kind: typeof c.kind === 'string' ? c.kind : null, x: c.x, y: c.y, facing: c.facing ?? 0, route: c.route.map(p => ({ x: p.x, y: p.y })), next: 0,
      state: 'romano', moving: false, tow: null, take: 0, burn: 0, load: { food: load.food, arms: load.arms }, end: null };
  });
}

/** Procura um carro pelo id. */
export const cartOf = (battle, id) => battle.cargo?.find(c => c.id === id) ?? null;
/** O carro que o grupo reboca, se reboca algum. */
export const towedBy = (battle, g) => battle.cargo?.find(c => c.state === 'nosso' && c.tow === g.id) ?? null;
/** Velocidade de um grupo: quem reboca um carro não passa de `CARGO.towSpeed`. */
export const capSpeed = (battle, g, speed) => (towedBy(battle, g) ? Math.min(speed, CARGO.towSpeed) : speed);

/** Avança o carro `c` para `to` a `speed` m/s; devolve true se chegou. */
function roll(c, to, speed) {
  const d = dist(c, to), step = speed * DT;
  if (d > 1e-9) c.facing = bearing(c, to);
  if (d <= step) { c.x = to.x; c.y = to.y; return true; }
  c.x += (to.x - c.x) / d * step; c.y += (to.y - c.y) / d * step;
  return false;
}

/** Quando os romanos retomam um carro: o próximo ponto da estrada é o primeiro que ainda está à frente dele. */
function rejoin(c) {
  let best = 0, bd = Infinity;
  c.route.forEach((p, i) => { const d = dist(c, p); if (d < bd) { bd = d; best = i; } });
  const p = c.route[best], q = c.route[best + 1];
  c.next = q && ((q.x - p.x) * (c.x - p.x) + (q.y - p.y) * (c.y - p.y)) > 0 ? best + 1 : best;
}

/** Grupos de um lado, capazes e à vista, que tocam no carro. */
const touching = (battle, c, side) => battle.groups.filter(g => g.side === side && able(g) && !g.hidden && touches(g, c));
/** Há escolta romana capaz e à vista a `CARGO.guard` metros do carro? */
const guarded = (battle, c) => battle.groups.some(g => g.side === 'romanos' && able(g) && dist(g, c) <= CARGO.guard);
/** Lusitanos capazes, encostados ao carro e sem estarem em corpo a corpo, com a ordem `type` para este carro. */
const working = (battle, c, type) => battle.groups.filter(g => g.side === 'lusitanos' && canWorkCargo(g)
  && g.order.type === type && g.order.cart === c.id && touches(g, c));

/**
 * Um passo dos carros (depois do movimento e do dano dos grupos). Devolve nada; acrescenta acontecimentos a `events`:
 * carro-tomado, carro-retomado, carro-largado, carro-queimado, carro-levado, carro-escapou, carro-parado, carro-segue.
 */
export function stepCargo(battle, events) {
  for (const c of battle.cargo || []) {
    if (!cartLive(c)) continue;
    // queimar: quem tem a ordem e está encostado, sem estar a combater; o progresso fica (pode retomar-se)
    const burners = working(battle, c, 'queimar');
    if (burners.length) {
      c.burn += DT;
      if (c.burn >= CARGO.burnTime - 1e-9) {
        c.state = 'queimado'; c.moving = false; c.tow = null;
        for (const g of burners) g.order = { type: 'manter' };
        events.push({ type: 'carro-queimado', cart: c.id, group: burners[0].id });
        continue;
      }
    }
    if (c.state === 'romano') {
      const takers = working(battle, c, 'tomar');
      if (takers.length && !guarded(battle, c)) c.take += DT; else c.take = 0;
      if (c.take >= CARGO.takeTime - 1e-9) {
        c.state = 'nosso'; c.moving = false; c.take = 0; c.tow = takers[0].id;
        for (const g of takers) g.order = { type: 'manter' };
        events.push({ type: 'carro-tomado', cart: c.id, group: takers[0].id });
        continue;
      }
      // o condutor segue com escolta e sem lusitanos encostados; senão pára
      const go = guarded(battle, c) && !touching(battle, c, 'lusitanos').length;
      if (go !== c.moving) { c.moving = go; events.push({ type: go ? 'carro-segue' : 'carro-parado', cart: c.id }); }
      if (!go) continue;
      const to = c.route[c.next];
      if (!to) { c.state = 'escapou'; c.moving = false; events.push({ type: 'carro-escapou', cart: c.id }); continue; }
      if (roll(c, to, CARGO.cartSpeed)) c.next++;
      if (!c.route[c.next]) { c.state = 'escapou'; c.moving = false; events.push({ type: 'carro-escapou', cart: c.id }); }
      continue;
    }
    // nosso: quem o reboca leva-o; se esse grupo saiu em ordem, o carro foi levado; se caiu ou fugiu, fica largado
    const tower = c.tow ? battle.groups.find(g => g.id === c.tow) : null;
    if (tower && tower.left === 'retirou') { c.state = 'levado'; c.tow = null; events.push({ type: 'carro-levado', cart: c.id, group: tower.id }); continue; }
    if (tower && !able(tower)) { c.tow = null; events.push({ type: 'carro-largado', cart: c.id, group: tower.id }); }
    if (!c.tow) {   // largado: um lusitano com ordem de o tomar pega nele logo
      const taker = working(battle, c, 'tomar')[0];
      if (taker) { c.tow = taker.id; taker.order = { type: 'manter' }; events.push({ type: 'carro-tomado', cart: c.id, group: taker.id }); }
    }
    // os romanos retomam-no se lhe tocarem sem lusitanos capazes encostados
    if (touching(battle, c, 'romanos').length && !touching(battle, c, 'lusitanos').length) c.take += DT; else c.take = 0;
    if (c.take >= CARGO.takeTime - 1e-9) {
      const by = touching(battle, c, 'romanos')[0];
      c.state = 'romano'; c.tow = null; c.take = 0; c.moving = false; rejoin(c);
      events.push({ type: 'carro-retomado', cart: c.id, group: by.id });
      continue;
    }
    const t = c.tow ? battle.groups.find(g => g.id === c.tow) : null;
    if (t) {   // atrás de quem o reboca, a uma folga fixa
      const gap = radius(t.men) + CARGO.follow, d = dist(c, t);
      if (d > gap) roll(c, { x: t.x + (c.x - t.x) / d * gap, y: t.y + (c.y - t.y) / d * gap }, Math.min((d - gap) / DT, CARGO.towSpeed * 3));
    }
  }
  // ordens para um carro que já não se pode tomar nem queimar (ardeu, saiu, ou outro grupo já o reboca) acabam: o grupo fica a manter
  for (const g of battle.groups) {
    const o = g.order;
    if (o.type !== 'tomar' && o.type !== 'queimar') continue;
    const c = cartOf(battle, o.cart);
    if (!c || !cartLive(c) || (o.type === 'tomar' && c.state === 'nosso' && c.tow)) g.order = { type: 'manter' };
  }
}

/** No fim da batalha: o que ficou no campo é do lado que ficou (`tomado` para o bando, `perdido` se o bando saiu). */
export function settleCargo(battle, events) {
  const romans = battle.groups.some(g => g.side === 'romanos' && able(g));
  const band = battle.groups.some(g => g.side === 'lusitanos' && able(g));
  for (const c of battle.cargo || []) {
    if (!cartLive(c)) continue;
    const ours = c.state === 'nosso' ? !romans || band : !romans && band;
    c.end = ours ? 'tomado' : 'perdido';
    events.push({ type: ours ? 'carro-fica' : 'carro-perdido', cart: c.id });
  }
}

/** Grau de sucesso de um raide a partir do que aconteceu aos carros. */
export const GRADES = ['triunfo', 'saque', 'negado', 'fracasso'];

/**
 * Resumo do raide: quantos carros e o que lhes aconteceu, a carga ganha (levados + tomados) e o grau.
 * - triunfo: nenhum carro chegou a Roma e pelo menos metade ficou com o bando;
 * - saque: pelo menos um carro ficou com o bando;
 * - negado: nenhum ficou com o bando, mas pelo menos um ardeu;
 * - fracasso: nada disso.
 */
export function raidOf(battle) {
  const list = battle.cargo || [], fate = c => c.end ?? c.state;
  const n = k => list.filter(c => fate(c) === k).length;
  const kept = list.filter(c => ['levado', 'tomado'].includes(fate(c)));
  const r = { carts: list.length, levados: n('levado'), tomados: n('tomado'), queimados: n('queimado'), escaparam: n('escapou'), perdidos: n('perdido'),
    noCampo: list.filter(c => cartLive(c) && !c.end).length,
    food: kept.reduce((s, c) => s + c.load.food, 0), arms: kept.reduce((s, c) => s + c.load.arms, 0) };
  const ours = r.levados + r.tomados, rome = r.escaparam + r.perdidos;
  r.grade = !list.length ? null : ours && !rome && ours * 2 >= list.length ? 'triunfo' : ours ? 'saque' : r.queimados ? 'negado' : 'fracasso';
  return r;
}
