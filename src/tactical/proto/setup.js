// The authored M1.2 layout shared by the standalone prototype and the campaign adapter.
import { makeRng } from '../../campaign/rng.js';
import { BAND, COLUMN_VARIANTS, CONVOY_VARIANTS, ROAD, concealAt, roadPoint } from './field.js';
import { CARGO } from '../data.js';

export const PROTO_VERSION = 'm1.2-proto-1';
export const defaultPlacement = () => BAND.map(group => ({ ...group }));
export const startsHidden = (x, y) => concealAt(x, y) > 0.5;
export const columnVariant = seed => makeRng(((seed | 0) ^ 0xc01) >>> 0 || 1).int(0, COLUMN_VARIANTS.length - 1);

/** Operações do protótipo: a patrulha M1.2 (por omissão) e o comboio (Guerrilha V1, G1). */
export const OPS = ['patrulha', 'comboio'];
/** A operação pedida no endereço (`?op=comboio`); qualquer outra coisa é a patrulha. */
export const opOf = search => (new URLSearchParams(search ?? '').get('op') === 'comboio' ? 'comboio' : 'patrulha');
/** A semente pedida no endereço (`?seed=12`), para repetir uma batalha; null se não houver ou não for um inteiro positivo. */
export function seedOf(search) {
  const raw = new URLSearchParams(search ?? '').get('seed'), n = Number(raw);
  return raw !== null && Number.isSafeInteger(n) && n > 0 ? n : null;
}
/** Qual das ordens do comboio sai nesta semente (gerador próprio: não mexe no da patrulha). */
export const convoyVariant = seed => makeRng(((seed | 0) ^ 0xca7) >>> 0 || 1).int(0, CONVOY_VARIANTS.length - 1);

/**
 * O comboio desta semente: `groups` (escolta em marcha pela estrada, como a patrulha) e `carts` (para `createBattle`:
 * posição, caminho até ao fim da estrada, onde escapam, e carga de mantimentos ou de armas).
 */
export function convoyColumn(seed) {
  const groups = [], carts = [];
  for (const c of CONVOY_VARIANTS[convoyVariant(seed)]) {
    const at = roadPoint(c.along), route = ROAD.filter(p => p.x > at.x + 1);
    if (c.cart) carts.push({ id: c.id, kind: c.cart, x: at.x, y: at.y, facing: at.facing, route, load: { ...CARGO.loads[c.cart] } });
    else groups.push({ id: c.id, role: c.role, men: c.men, ...at, order: { type: 'mover', path: route, pace: 'marcha', leave: true } });
  }
  return { groups, carts };
}

export function marchingColumn(seed) {
  return COLUMN_VARIANTS[columnVariant(seed)].map(c => {
    const at = roadPoint(c.along);
    return { id: c.id, role: c.role, men: c.men, ...at,
      order: { type: 'mover', path: ROAD.filter(p => p.x > at.x + 1), pace: 'marcha', leave: true } };
  });
}
