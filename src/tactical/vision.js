// G1.5a — quem vê quem. A visão é estado da simulação (nunca da câmara): um grupo só é visível para um lado se algum grupo
// desse lado, capaz de combater, o vê por distância, ocultação do terreno e linha de vista. O ecrã só desenha o que está
// nestas listas; mexer ou aproximar a câmara não revela nada. Módulo puro e determinista (sem sorteios).
import { VISION } from './data.js';
import { dist } from './combat.js';

const onField = g => g.left === null;
const able = g => onField(g) && g.state === 'ativo';

/** Distância (m) a que `observer` vê `target`: o alcance base, mais longo nos batedores e mais curto na névoa, cortado pela ocultação do terreno de quem é visto. */
export function sightRange(env, observer, target) {
  const base = VISION.range * (observer.tag === 'batedor' ? VISION.scout : 1) * (env.mist ?? 1);
  const c = env.concealAt ? env.concealAt(target.x, target.y) : 0;
  return Math.max(VISION.floor, base * (1 - VISION.conceal * c));
}

/** `observer` vê `target` agora? Quem quebrou ou morreu não vê; o que está encostado vê-se sempre. */
export function sees(battle, observer, target) {
  if (!able(observer)) return false;
  const d = dist(observer, target);
  if (d <= VISION.floor) return true;
  return d <= sightRange(battle.env, observer, target) && battle.env.los(observer, target);
}

/**
 * Atualiza `battle.vision`: `{ lusitanos: [ids de grupos romanos que o bando vê], romanos: [ids de grupos lusitanos que
 * Roma vê], known: { lado: { id: {x, y, t} } } }`. Um grupo perdido de vista continua visível `VISION.grace` segundos.
 * `known` guarda a última posição vista (a corneta e o rasto no ecrã usam-na).
 */
export function stepVision(battle) {
  const v = battle.vision ??= { lusitanos: [], romanos: [], known: { lusitanos: {}, romanos: {} } };
  for (const side of ['lusitanos', 'romanos']) {
    const own = battle.groups.filter(g => g.side === side && able(g)), known = v.known[side], list = [];
    for (const t of battle.groups) {
      if (t.side === side || !onField(t)) continue;
      if (own.some(o => sees(battle, o, t))) known[t.id] = { x: t.x, y: t.y, t: battle.t };
      if (known[t.id] && battle.t - known[t.id].t <= VISION.grace + 1e-9) list.push(t.id);
    }
    v[side] = list;
  }
  return v;
}

/** Os grupos inimigos de `side` que `side` vê agora, como objetos. */
export function visibleFor(battle, side) {
  const ids = battle.vision?.[side] ?? [];
  return battle.groups.filter(g => ids.includes(g.id) && onField(g));
}
