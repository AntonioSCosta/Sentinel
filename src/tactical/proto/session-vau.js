// G1.5a — uma partida no Vau: preparação → batalha (simulação com terreno + reação romana local) → relatório de playtest.
// Puro (sem DOM nem Three.js). A simulação é a fonte única do estado do campo: o ecrã só lê, desenha o que o bando vê
// (`visibleIds`) e chama `tick`, `order` e `report`. Mesma interface que `session.js` (M1.2), que continua como está.
import { createBattle, command, step, summary, groupOf } from '../sim.js';
import { routThreshold } from '../combat.js';
import { VISION } from '../data.js';
import { vauField, vauVariant } from '../maps/vau-field.js';
import { createRomanVau } from './roman-vau.js';
import { CONVOY_RULESET, createVauConvoySetup } from '../convoy-scenario.js';
import { createVauConvoy } from './convoy-vau.js';

export const VAU_VERSION = 'g1.5a-vau-1';

/** Texto em inglês de um momento-chave, para o relatório copiado (o ecrã usa o catálogo de traduções). */
export function vauMomentText(k) {
  const at = k.t === undefined ? '' : `${Math.floor(k.t / 60)}:${String(Math.floor(k.t % 60)).padStart(2, '0')} — `;
  switch (k.code) {
    case 'noSignal': return `${at}You never gave the signal.`;
    case 'seen': return `${at}The ${k.by} saw the ${k.group}${k.cause === 'cover' ? ' in its cover' : ''} from ${k.d} m. No surprise was possible there.`;
    case 'horn': return `${at}The ${k.group} sounded the horn: the column was warned.`;
    case 'signalV': return `${at}Signal: ${k.count} Roman units caught by surprise.`;
    case 'signalLateV': return `${at}Signal, but no Roman unit was surprised.`;
    case 'lost': return `${at}The ${k.group} broke${k.foes > 1 ? `, fighting ${k.foes} Roman units at once` : ''}.`;
    case 'romanBroke': return `${at}The ${k.group} broke${k.flanked ? ' after being attacked from the flank or rear' : k.foes > 1 ? ` under attack from ${k.foes} bands` : ''}.`;
    case 'escaped': return `${at}The column marched on: it was never forced to fight.`;
    case 'sneak': return `${at}The ${k.group} moved unseen through the cover.`;
    default: return `${at}${k.code}`;
  }
}

/** Cria a partida do Vau a partir da colocação feita na preparação. Os grupos em mato, urze ou rocha começam escondidos. */
export function createVauSession({ seed, placement, field = vauField(), convoy = false, preparation }) {
  for (const p of placement) if (!field.canPlace(p.x, p.y)) throw new Error(`colocação inválida: ${p.id}`);
  const variant = vauVariant(seed), mist = field.mistOf(variant);
  const column = field.column(seed, convoy);
  const toRoad = p => Math.atan2(field.roadAt(field.fordAlong).y - p.y, field.roadAt(field.fordAlong).x - p.x);
  const band = placement.map(p => ({ id: p.id, role: p.role, men: p.men, x: p.x, y: p.y, facing: toRoad(p), hidden: field.startsHidden(p.x, p.y) }));
  const height = (a, b) => field.map.heightAt(a.x, a.y) - field.map.heightAt(b.x, b.y);
  const raid = convoy ? createVauConvoy(createVauConvoySetup({ seed, placement, encounterId: `vau-convoy-${seed}` }), field, preparation) : null;
  const battle = createBattle({ seed, groups: [...column, ...band], exits: field.EXITS, coverAt: field.coverAt, los: field.los,
    terrain: { nav: field.nav, exitGates: field.exitGates, concealAt: field.concealAt, mist, signalRange: 110,
      ...(raid && { convoy: raid }), ...(preparation && { preparation }),
      rangeMul: (a, b) => Math.max(0.8, Math.min(1.35, 1 + 0.012 * height(a, b))) } });
  const brain = createRomanVau(field, seed);
  const stats = { orders: 0, refused: 0, signalAt: null, signalSurprised: 0, firstBloodAt: null, discovered: [], charges: 0, volleys: 0, flanks: { lusitanos: 0, romanos: 0 },
    fallBacks: 0, broke: [], seen: [], flankedOn: {}, horns: [], sneaks: [], exposed: [], responses: [] };
  const placementLog = placement.map(p => ({ id: p.id, role: p.role, men: p.men, x: Math.round(p.x), y: Math.round(p.y), hidden: field.startsHidden(p.x, p.y) }));
  const foesOn = id => battle.groups.filter(o => o.left === null && o.state === 'ativo' && o.engaged && o.target === id);

  function keyMoments(s) {
    const cands = [];
    const seen = stats.seen.find(x => stats.signalAt === null || x.t <= stats.signalAt);
    if (seen) cands.push({ p: 1, code: 'seen', t: seen.t, group: seen.group, by: seen.by, cause: seen.cause, d: seen.d });
    const horn = stats.horns[0];
    if (horn) cands.push({ p: 2, code: 'horn', t: horn.t, group: horn.group });
    if (stats.signalAt === null) cands.push({ p: 1, code: 'noSignal', t: s.t });
    else cands.push({ p: 1, code: stats.signalSurprised ? 'signalV' : 'signalLateV', t: stats.signalAt, count: stats.signalSurprised });
    const lost = stats.broke.find(b => b.side === 'lusitanos');
    if (lost) cands.push({ p: 2, code: 'lost', t: lost.t, group: lost.group, foes: lost.foes });
    const romanBroke = stats.broke.find(b => b.side === 'romanos');
    if (romanBroke) cands.push({ p: 2, code: 'romanBroke', t: romanBroke.t, group: romanBroke.group, foes: romanBroke.foes, flanked: !!stats.flankedOn[romanBroke.group] });
    if (s.outcome === 'escapou') cands.push({ p: 2, code: 'escaped', t: s.t });
    if (stats.sneaks[0]) cands.push({ p: 3, code: 'sneak', t: stats.sneaks[0].t, group: stats.sneaks[0].group });
    return cands.map((c, i) => ({ c, i })).sort((a, b) => a.c.p - b.c.p || a.i - b.i).slice(0, 5).map(x => x.c).sort((a, b) => a.t - b.t)
      .map(({ p, ...k }) => ({ ...k, t: Math.round(k.t * 10) / 10 }));
  }

  return {
    battle, seed, stats, variant, op: raid ? 'vau-convoy' : 'vau', field, mist,
    /** Avança um passo (0,1 s): simulação e reação romana. Devolve os acontecimentos (o ecrã filtra os que a visão não permite mostrar). */
    tick() {
      if (battle.over) return [];
      const events = step(battle);
      events.push(...brain.update(battle));
      for (const e of events) {
        const g = e.group ? groupOf(battle, e.group) : null;
        if (e.type === 'baixas' && stats.firstBloodAt === null) stats.firstBloodAt = battle.t;
        if (e.type === 'descoberto' || e.type === 'avistado') {
          const cause = e.type === 'avistado' ? 'open' : 'cover';
          if (!stats.seen.some(x => x.group === e.group)) { stats.seen.push({ group: e.group, t: battle.t, cause, d: e.d ?? 0, by: e.by ?? null }); e.cause = cause; }
          if (e.type === 'descoberto') stats.discovered.push({ group: e.group, t: battle.t });
        }
        if (e.type === 'revelado' && e.by && !stats.seen.some(x => x.group === e.group)) { stats.seen.push({ group: e.group, t: battle.t, cause: 'contact', d: 0, by: e.by }); e.cause = 'contact'; }
        if (e.type === 'corneta') stats.horns.push({ t: battle.t, group: e.group });
        if (e.type === 'exposto') stats.exposed.push({ t: battle.t, group: e.group });
        if (e.type === 'carga') stats.charges++;
        if (e.type === 'salva' && g?.side === 'lusitanos') stats.volleys++;
        if (e.type === 'flanco') { stats.flanks[groupOf(battle, e.group).side]++; stats.flankedOn[e.target] = (stats.flankedOn[e.target] || 0) + 1; }
        if (e.type === 'quebrou') stats.broke.push({ group: g.id, side: g.side, t: battle.t, foes: foesOn(g.id).length });
        if (['apoio', 'persegue', 'segura', 'investiga', 'foge'].includes(e.type)) stats.responses.push({ type: e.type, group: e.group, t: battle.t });
      }
      for (const g of battle.groups) if (g.side === 'lusitanos' && g.hidden && g.order.type === 'mover' && g.order.pace === 'furtivo' && g.left === null && !stats.sneaks.some(s => s.group === g.id)) stats.sneaks.push({ t: battle.t, group: g.id });
      return events;
    },
    /** Ordem do jogador (lado lusitano). */
    order(cmd) {
      const r = raid && cmd.type === 'convoy' ? raid.give(battle, cmd) : command(battle, 'lusitanos', cmd);
      if (!r.ok) { stats.refused++; return r; }
      if (raid && cmd.type !== 'convoy') {
        if (cmd.type === 'retirar-bando') {
          for (const group of battle.groups) if (group.side === 'lusitanos') raid.cancel(group.id);
        } else if (cmd.group) raid.cancel(cmd.group);
      }
      if (cmd.type === 'sinal') {
        stats.signalAt = battle.t;
        stats.signalSurprised = battle.groups.filter(g => g.side === 'romanos' && g.left === null && g.disorderT > 0).length;
      } else stats.orders++;
      if (cmd.type === 'retirar' && cmd.x !== undefined) stats.fallBacks++;
      return r;
    },
    intentOf: id => brain.intentOf(id),
    temperOf: id => brain.temperOf(id),
    carts: () => raid?.presentation(battle).carts ?? [],
    cartOf: id => raid?.presentation(battle).carts.find(c => c.id === id) ?? null,
    ...(raid && { convoyFrame: () => raid.presentation(battle), convoyResult: raid.result }),
    /** O que o bando vê dos romanos: ids dos grupos visíveis agora (a única fonte para o ecrã) e a última posição vista dos que se perderam. */
    visibleIds: () => battle.vision?.lusitanos ?? [],
    lastSeen: () => battle.vision?.known.lusitanos ?? {},
    progress: () => 0,
    march: () => brain.march(),
    columnAlerted: () => stats.horns.length > 0,   // o bando ouviu a corneta: é a única forma de saber que Roma está alerta
    /** Exposição de um grupo lusitano: 'hidden', 'seen' (Roma vê-o agora) ou 'exposed' (à vista do terreno mas ainda não visto). */
    exposureOf(id) {
      const g = groupOf(battle, id);
      if (!g || g.side !== 'lusitanos') return null;
      if (g.hidden) return 'hidden';
      return stats.horns.length && stats.seen.some(x => x.group === id) ? 'seen' : 'exposed';   // só se sabe que foi visto depois de ouvir a corneta
    },
    /** Alcance a que um batedor romano vê agora o grupo `id` (m): o pior caso para o jogador. null se saiu. */
    detectionRange(id) {
      const g = groupOf(battle, id);
      if (!g || g.left !== null) return null;
      return Math.max(VISION.floor, VISION.range * VISION.scout * mist * (1 - VISION.conceal * field.concealAt(g.x, g.y)));
    },
    dangerOf(id) {
      const g = groupOf(battle, id);
      if (!g || g.left !== null || g.state !== 'ativo') return null;
      return { foes: foesOn(id).map(o => o.id), nearBreak: g.men > 0 && (g.dead + 1) / g.start >= routThreshold(g) };
    },
    report(meta = {}) {
      const s = summary(battle), lus = s.lusitanos, rom = s.romanos, combat = stats.signalAt ?? stats.firstBloodAt;
      const version = raid ? CONVOY_RULESET : VAU_VERSION;
      const data = {
        version, map: 'vau', seed, columnOrder: variant, mist, outcome: s.outcome, time: s.t, signalAt: stats.signalAt,
        combatSeconds: combat === null ? 0 : Math.round((s.t - combat) * 10) / 10, orders: stats.orders, refusedOrders: stats.refused,
        charges: stats.charges, slingVolleys: stats.volleys, discovered: stats.discovered, seen: stats.seen, horns: stats.horns, sneaks: stats.sneaks,
        placement: placementLog, flanks: stats.flanks, fallBacks: stats.fallBacks, keyMoments: keyMoments(s), lusitanians: lus, romans: rom,
        ...(raid && { convoy: raid.result() }), ...meta,
      };
      const text = [
        `Sentinel Vau${raid ? '' : ' prototype'} ${version} — seed ${seed} (column ${variant}${mist < 1 ? ', mist' : ''})`,
        `Outcome: ${s.outcome} after ${s.t}s (combat ${data.combatSeconds}s)`,
        `Signal: ${stats.signalAt === null ? 'never' : `${stats.signalAt}s`}; orders: ${data.orders}; charges: ${data.charges}; sling volleys: ${data.slingVolleys}; moves unseen: ${stats.sneaks.length}`,
        `Your band: ${lus.start} men, ${lus.dead} dead, ${lus.fled} fled, ${lus.withdrawn} withdrew`,
        `Romans: ${rom.start} men, ${rom.dead} dead, ${rom.fled} fled, ${rom.escaped} escaped`,
        `Seen by Rome: ${stats.seen.length ? stats.seen.map(d => `${d.group} at ${d.t}s (${d.cause}, ${d.d} m)`).join(', ') : 'none'}; horns: ${stats.horns.length}`,
        ...data.keyMoments.map(k => `Why: ${vauMomentText(k)}`),
        `Placement: ${placementLog.map(p => `${p.id}(${p.role} ${p.men}) ${p.hidden ? 'hidden' : 'exposed'} @${p.x},${p.y}`).join('; ')}`,
      ].join('\n');
      return { data, text: `${text}\n\n${JSON.stringify(data)}` };
    },
  };
}
