// Mobile playtest only. All movement, detection, combat and exits belong to M1.2.
import { createSession, defaultPlacement, startsHidden } from '../../src/tactical/proto/session.js';
import { canPlace, WOODS } from '../../src/tactical/proto/field.js';
import { summary, groupOf } from '../../src/tactical/sim.js';

export const objective = 11;
export const plans = {
  pincer: [[82,35],[70,73],[110,42],[50,31]],
  ridge: [[82,35],[110,42],[50,31],[92,17]],
  open: [[80,41],[70,61],[105,45],[55,38]],
};
export function deploy(plan = 'pincer') {
  // The three Corvos become Viriato and one extra warrior in each wing.
  return defaultPlacement().map(({id, role}, i) => {
    const [x,y] = plans[plan][i];
    return {id: id === 'corvos' ? 'viriato' : id, role, men: [5,5,1,4][i], x,y};
  });
}
export function place(band, id, x, y) {
  const g = band.find(p => p.id === id);
  if (!g || !canPlace(x, y) || band.some(p => p !== g && Math.hypot(x-p.x,y-p.y)<9)) return false;
  Object.assign(g, {x,y});
  return true;
}
export const active = g => g.left === null && g.state === 'ativo';
export const foes = s => s.battle.groups.filter(g => g.side === 'romanos' && active(g) && !g.hidden);
export const allies = s => s.battle.groups.filter(g => g.side === 'lusitanos' && active(g));
export const find = (s,id) => groupOf(s.battle,id);
export function create(seed, placement = deploy(), column) {
  return createSession({seed, placement, column});
}

// A preset is just a shortcut for legal player orders. No special combat modifiers.
export function signal(s, focus = 'velites', reserve = true) {
  if (!s.order({type:'sinal'}).ok) return false;
  for (const g of allies(s)) {
    if (reserve && g.id === 'viriato') continue;
    const target = foes(s).find(t => t.id === focus) ?? foes(s)[0];
    if (target) s.order({group:g.id, type:'atacar', target:target.id});
  }
  return true;
}
export function fallback(s, g) {
  const near = WOODS.reduce((a,b) => Math.hypot(a.x-g.x,a.y-g.y) <= Math.hypot(b.x-g.x,b.y-g.y) ? a : b);
  return s.order({group:g.id, type:'retirar', x:near.x, y:near.y});
}
export function score(s) {
  const {outcome, lusitanos:us, romanos:them} = summary(s.battle);
  const v = find(s,'viriato'), target = find(s,'velites');
  const held = us.withdrawn + allies(s).reduce((n,g) => n + g.men,0);
  const safe = active(v) || v.left === 'retirou';
  const broken = target.state === 'debandada' || target.left === 'fugiu' || target.left === 'morto';
  const extra = ['vanguarda','retaguarda'].some(id => {
    const g = find(s,id);
    return g.state === 'debandada' || g.left === 'fugiu' || g.left === 'morto';
  });
  const success = safe && broken && held >= objective && (outcome === 'vitoria' || us.withdrawn >= objective);
  return {outcome, us, them, held, safe, broken, extra, success};
}
export { startsHidden };
