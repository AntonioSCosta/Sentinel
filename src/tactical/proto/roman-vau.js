// G1.5a — reação romana no Vau. Não é a IA do T3: regras simples e testáveis, todas locais. Cada grupo só sabe o que vê
// (linha de vista, distância e ocultação do terreno, `vision.js`), o que um aliado lhe diz pela corneta (com atraso) e o que
// se passa ao lado dele; ninguém lê o plano do jogador nem os escondidos que não encontrou. Os batedores vão à frente; quem
// vê o inimigo toca a corneta; quem a ouve fica alerta, pára e reage ao que ouviu. Dá ordens pela mesma `command()` dos
// lusitanos. Determinista: a única escolha que varia (o temperamento de cada grupo de legionários) vem da semente.
import { command, reveal, alert, groupOf } from '../sim.js';
import { ROLES, TUNING, HORN } from '../data.js';
import { sees } from '../vision.js';
import { stepVision } from '../vision.js';
import { makeRng } from '../../campaign/rng.js';
import { dist } from '../combat.js';

/** Afinação da reação romana no Vau. */
export const BRAIN = {
  every: 5,          // decide de 5 em 5 passos (0,5 s)
  engage: 38,        // legionários atacam quem veem até aqui (cautelosos: só em campo aberto)
  skirmish: 34,      // vélites param e atiram em quem veem até aqui
  support: 45,       // um grupo livre apoia um aliado em combate até esta distância
  investigate: 60,   // os agressivos vão ver de onde veio o aviso, se a posição está até aqui
  hold: 14,          // segundos parados depois de ouvirem a corneta, antes de retomarem a marcha
  fresh: 18,         // segundos em que uma posição ouvida ainda conta
  fallBack: 10,      // vélites com um legionário inimigo a esta distância recuam
  fleeBack: 42,      // metros que um batedor recua pela estrada ao ver o inimigo
  patience: 40,      // segundos parados a olhar para inimigos que não podem atacar, antes de retomarem a marcha
  ignore: 35,        // … e segundos em que depois só reagem ao que está ao alcance do ataque
  aggressive: 0.5,   // probabilidade (por semente) de um grupo de legionários ser agressivo
};

const onField = g => g.left === null;
const able = g => onField(g) && g.state === 'ativo';
const near = (g, list) => list.reduce((b, t) => (!b || dist(g, t) < dist(g, b) || (dist(g, t) === dist(g, b) && t.id < b.id) ? t : b), null);

/**
 * Cria o controlador do Vau. `field`: o campo (`vauField()`); `update(battle)` depois de cada passo, devolve
 * acontecimentos para o ecrã: avistado/descoberto (Roma viu alguém), corneta (alguém tocou), alerta (um grupo ouviu),
 * apoio, investiga, segura, foge. `intentOf(id)` e `temperOf(id)` dizem o que cada grupo está a fazer e como é.
 */
export function createRomanVau(field, seed = 1) {
  const st = new Map(), last = new Map(), intents = new Map(), pending = [];
  let rng = null, lastHorn = -99;
  const stateOf = id => { let s = st.get(id); if (!s) st.set(id, s = { known: new Map(), holdUntil: 0, alarmed: false, temper: null, idleSince: null, ignoreUntil: 0 }); return s; };
  const give = (battle, g, cmd) => {
    const key = JSON.stringify(cmd);
    if (last.get(g.id) === key) return false;
    if (!command(battle, 'romanos', { group: g.id, ...cmd }).ok) return false;
    last.set(g.id, key); intents.set(g.id, cmd.intent ?? null);
    return true;
  };
  const resume = (battle, g) => give(battle, g, { type: 'mover', path: field.roadAhead(g.x, !!battle.env.convoy),
    pace: 'marcha', leave: true, exitId: 'roman-east', intent: 'march' });

  /** Toca a corneta: quem a ouvir, a menos de HORN.range e depois de um atraso, fica alerta e sabe onde estava o inimigo. */
  function sound(battle, g, enemies, events) {
    if (battle.t - lastHorn < HORN.repeat) return;
    lastHorn = battle.t;
    events.push({ type: 'corneta', group: g.id, x: g.x, y: g.y });
    for (const o of battle.groups) {
      if (o.side !== 'romanos' || o === g || !able(o)) continue;
      const d = dist(g, o);
      if (d <= HORN.range) pending.push({ at: battle.t + HORN.delay + d / HORN.speed, to: o.id, from: g.id, enemies: enemies.map(e => ({ id: e.id, x: e.x, y: e.y })) });
    }
  }

  function update(battle) {
    if (battle.tick % BRAIN.every !== 0) return [];
    const events = [], t = battle.t;
    if (!rng) {   // o temperamento de cada grupo de legionários, por semente e pela ordem dos grupos
      rng = makeRng(((seed | 0) ^ 0x5eed1) >>> 0 || 1);
      for (const g of battle.groups) if (g.role === 'legionario') stateOf(g.id).temper = rng.next() < BRAIN.aggressive ? 'agressivo' : 'cauteloso';
    }
    const romans = battle.groups.filter(g => g.side === 'romanos' && able(g)), lus = battle.groups.filter(g => g.side === 'lusitanos' && onField(g));
    // 1. o que cada grupo vê (o que está escondido e é encontrado deixa de estar escondido)
    const seenBy = new Map();
    for (const r of romans) {
      const seen = lus.filter(l => sees(battle, r, l));
      seenBy.set(r.id, seen);
      for (const l of seen) {
        const d = Math.round(dist(r, l));
        if (l.hidden) { if (reveal(battle, l.id, r.id)) events.push({ type: 'descoberto', group: l.id, by: r.id, d }); }
        else if (!r.alerted && alert(battle, r.id)) events.push({ type: 'avistado', group: l.id, by: r.id, d });
        stateOf(r.id).known.set(l.id, { x: l.x, y: l.y, t });
      }
    }
    stepVision(battle);   // a ordem de atacar só aceita o que Roma já vê: atualiza antes de decidir
    // 2. cornetas: quem viu o inimigo ou foi apanhado de surpresa toca; quem a ouve alerta-se
    for (const r of romans) {
      const s = stateOf(r.id), seen = seenBy.get(r.id);
      if (seen.length) sound(battle, r, seen, events);
      else if (r.alerted && !s.alarmed) sound(battle, r, [...s.known.keys()].map(id => groupOf(battle, id)).filter(Boolean), events);
      if (r.alerted) s.alarmed = true;
    }
    for (let i = pending.length - 1; i >= 0; i--) {
      const m = pending[i];
      if (m.at > t) continue;
      pending.splice(i, 1);
      const o = groupOf(battle, m.to);
      if (!o || !able(o)) continue;
      const s = stateOf(o.id);
      if (alert(battle, o.id)) events.push({ type: 'alerta', group: o.id });
      if (t >= s.ignoreUntil) s.holdUntil = Math.max(s.holdUntil, t + BRAIN.hold);
      for (const e of m.enemies) s.known.set(e.id, { x: e.x, y: e.y, t });
    }
    // 3. decisões locais
    for (const g of romans) {
      if (g.disorderT > 0 || g.engaged || g.state !== 'ativo') continue;
      const s = stateOf(g.id), role = ROLES[g.role], seen = seenBy.get(g.id).filter(l => !l.hidden);
      const escort = battle.env.convoy?.guardOrder(battle, g, seen);
      if (escort) { give(battle, g, escort); continue; }
      const fresh = [...s.known.entries()].filter(([, k]) => t - k.t <= BRAIN.fresh).map(([id, k]) => ({ id, ...k }));
      const rough = p => battle.env.coverAt(p.x, p.y) >= TUNING.roughCover;
      // apoio: um aliado ao lado em combate mostra onde está o inimigo
      const helping = !seen.length ? battle.groups.filter(o => o.side === 'romanos' && o !== g && able(o) && o.engaged && dist(g, o) <= BRAIN.support) : [];
      const foes = helping.map(o => groupOf(battle, o.target)).filter(f => f && onField(f) && !f.hidden);
      if (g.tag === 'batedor') {   // os batedores avisam e recuam para junto da coluna
        if (seen.length) {
          const back = field.roadAt(Math.max(0, field.map.def.fordAlong - 30));
          if (give(battle, g, { type: 'retirar', x: back.x, y: back.y, intent: 'flee' })) events.push({ type: 'foge', group: g.id });
        } else if (g.order.type !== 'retirar' && !g.alerted) {
          const inspection = battle.env.preparation?.scoutOrder(battle, g, BRAIN.every);
          if (inspection) give(battle, g, inspection);
          else resume(battle, g);
        }
        continue;
      }
      if (role.ranged) {   // vélites: param a atirar em quem veem; com um legionário em cima, recuam
        const close = seen.filter(l => ROLES[l.role].melee && dist(g, l) <= BRAIN.fallBack);
        if (close.length) { const back = field.roadAt(Math.max(0, field.map.def.fordAlong - 40)); give(battle, g, { type: 'retirar', x: back.x, y: back.y, intent: 'shelter' }); continue; }
        if (seen.some(l => dist(g, l) <= BRAIN.skirmish)) { if (give(battle, g, { type: 'manter', intent: 'skirmish' })) events.push({ type: 'segura', group: g.id }); continue; }
      }
      const target = near(g, seen.length ? seen : foes);
      if (target && (dist(g, target) <= (seen.length ? BRAIN.engage : BRAIN.support)) && (!rough(target) || s.temper === 'agressivo')) {
        if (give(battle, g, { type: 'atacar', target: target.id, intent: seen.length ? 'engage' : 'support' })) events.push({ type: seen.length ? 'persegue' : 'apoio', group: g.id, target: target.id, ...(seen.length ? {} : { ally: helping[0].id }) });
        continue;
      }
      const waiting = (seen.length && t >= s.ignoreUntil) || t < s.holdUntil;
      if (!waiting) s.idleSince = null;
      else if (s.idleSince === null) s.idleSince = t;
      else if (t - s.idleSince > BRAIN.patience) {   // já esperou demasiado por quem não pode atacar: segue caminho
        s.idleSince = null; s.holdUntil = 0; s.ignoreUntil = t + BRAIN.ignore; s.known.clear();
        resume(battle, g);
        continue;
      }
      if (waiting) {   // viu o inimigo longe, ou ouviu a corneta: pára em linha e espera (os agressivos vão ver)
        const spot = near(g, fresh.filter(f => dist(g, f) <= BRAIN.investigate));
        if (!seen.length && spot && s.temper === 'agressivo') {
          if (give(battle, g, { type: 'atacar', x: Math.round(spot.x), y: Math.round(spot.y), intent: 'investigate' })) events.push({ type: 'investiga', group: g.id });
        } else if (give(battle, g, { type: 'manter', intent: 'hold' })) events.push({ type: 'segura', group: g.id });
        continue;
      }
      resume(battle, g);   // nada à vista, nada de novo: retoma a marcha
    }
    return events;
  }
  return { update, intentOf: id => intents.get(id) ?? null, temperOf: id => st.get(id)?.temper ?? null, march: () => ({ mode: 'gone', resumeIn: null }), pending };
}
