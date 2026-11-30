// Protótipo M1 — a página: preparação, ordens, sinal, pausa e velocidades, feedback, resultados e cópia para o playtest.
import { createI18n } from '../../i18n/index.js';
import { DT, CARGO, VISION } from '../data.js';
import { vauVariant } from '../maps/vau-field.js';
import { groupOf } from '../sim.js';
import { createView } from './view.js';
import { createSfx } from './sfx.js';
import { createSession, defaultPlacement, placeGroup, toggleRole, startsHidden, clockText, opOf, seedOf, PROTO_VERSION } from './session.js';
import { convoyColumn } from './setup.js';
import { towedBy, cartLive } from '../cargo.js';
import { spotRange, STUB } from './roman-stub.js';
import { radius } from '../combat.js';
import { COLUMN, WOODS } from './field.js';
import { patrolColumn, patrolPlacement, patrolResult } from '../../campaign/tactical-patrol.js';
import { CONVOY_RULESET } from '../convoy-scenario.js';

const $ = id => document.getElementById(id);
const campaign = window.frameElement?.sentinelCampaignArena;
let storage; try { storage = window.localStorage; } catch { /* sem armazenamento */ }
// O idioma escolhe-se só no menu principal do jogo (mesma chave); sem escolha gravada, o do browser, como no jogo.
const i18n = campaign?.i18n ?? createI18n({ storage, languages: navigator.languages?.length ? navigator.languages : [navigator.language] });
const t = (k, p) => i18n.t(`tactical.${k}`, p);

// O campo: o M1.2 (por omissão, e sempre na campanha) ou o Vau (?map=vau, ou <html data-map="vau"> numa página publicada).
const params = new URLSearchParams(location.search);
const vau = !campaign && (params.get('map') ?? document.documentElement.dataset.map ?? 'm12') === 'vau';
const vauConvoy = vau && params.get('op') === 'comboio';
const g4 = vauConvoy && params.get('planner') === 'g4';
const field = vau ? (await import('../maps/vau-field.js')).vauField() : null;
let view;
try { view = vau ? (await import('./view-vau.js')).createVauView($('view'), field, { quality: params.get('q') ?? 'media', convoy: vauConvoy }) : createView($('view')); } catch (error) { campaign?.fail(); throw error; }
if (view.ready) await view.ready;   // o Vau espera pelo modelo das tropas
const hiddenAt = vau ? field.startsHidden : startsHidden;
const spotNow = vau ? Math.round(VISION.range * VISION.scout) : STUB.spotOpen;   // alcance a que um batedor romano vê quem está à vista
const sfx = createSfx();
const column = campaign ? patrolColumn(campaign.request) : null;
// A operação escolhe-se pela URL (?op=comboio); sem parâmetro, e sempre na campanha, é a patrulha M1.2. ?seed=N fixa a batalha.
// Uma página publicada sem parâmetros pode fixar a operação por omissão em <html data-op>; a URL manda sempre.
const op = vau ? (vauConvoy ? 'vau-convoy' : 'vau') : campaign ? 'patrulha' : opOf(/[?&]op=/.test(location.search) ? location.search : `?op=${document.documentElement.dataset.op ?? ''}`);
const legacyConvoy = op === 'comboio';
const convoy = legacyConvoy || vauConvoy;
const initialPlacement = () => vau ? field.defaultBand() : campaign ? patrolPlacement(campaign.request) : defaultPlacement();

const ui = {
  phase: 'prep', seed: campaign?.request.seed ?? seedOf(location.search) ?? 1, placement: initialPlacement(), session: null, selected: null,
  speed: 1, paused: false, slow: 0, acc: 0, drag: null, endShown: false, bannerT: 0, spottedShown: false, flankedAt: new Map(), pops: new Map(), protectShown: new Set(), everSeen: new Set(),
};
const BAND_IDS = ui.placement.map(p => p.id);
const plannerUI = g4 ? (await import('./g4-planner-ui.js')).createPlannerUI({
  get: $, t, storage, seed: ui.seed,
  onDraft: placement => { ui.placement = placement; },
  onGroup: group => { ui.selected = group || null; },
  onOrder: cmd => order(cmd),
}) : null;

// --- textos ---
function applyTexts() {
  document.documentElement.lang = i18n.locale;
  for (const el of document.querySelectorAll('[data-t]')) el.textContent = t(el.dataset.t);
  $('seed').textContent = g4 ? t('g4.title') : t('battleNo', { seed: ui.seed });
  if (!g4 && document.activeElement !== $('seed-in')) $('seed-in').value = ui.seed;
  $('restart').title = t('restartTip');
  $('fallback').title = t('cmd.fallBackTip'); $('retreat').title = t('cmd.retreatTip');
  $('ver').textContent = vauConvoy ? CONVOY_RULESET : PROTO_VERSION;
  $('pause').setAttribute('aria-label', ui.paused ? t('time.play') : t('time.pause'));
  if (campaign) {
    $('top').querySelector('[data-t="subtitle"]').textContent = t('campaign.subtitle');
    for (const id of ['campaign-prep-error', 'campaign-result-error']) $(id).textContent = t('campaign.saveFailed');
  }
  if (vau) {
    $('top').querySelector('[data-t="title"]').textContent = t('vau.title');
    $('goal').textContent = t('vau.goal');
    $('help').querySelector('p').textContent += ` · ${t('help.vau')}`;
    $('progress').hidden = true;   // a posição da coluna só se conhece vendo-a
  }
  if (vauConvoy) {
    $('top').querySelector('[data-t="title"]').textContent = t('vauConvoy.title');
    $('top').querySelector('[data-t="subtitle"]').textContent = t('vauConvoy.subtitle');
    $('goal').textContent = t('vauConvoy.goal');
    $('help').querySelector('p').textContent += ` · ${t('vauConvoy.help')}`;
  }
  if (legacyConvoy) {
    $('top').querySelector('[data-t="title"]').textContent = t('convoy.title');
    $('goal').textContent = t('convoy.goal');
    $('help').querySelector('p').textContent += ` · ${t('help.convoy')}`;
    $('burn').title = t('cmd.burnTip'); $('withdraw-all').title = t('cmd.withdrawAllTip');
    const col = convoyNow();
    $('convoy').hidden = false;
    $('convoy').textContent = [t('convoy.escort', { groups: col.groups.map(g => `${nameOf(g.id)} (${g.men})`).join(', ') }),
      t('convoy.carts', { carts: col.carts.map(c => `${cartName(c.id)} — ${t(`cart.kind.${c.kind}`)}`).join(', ') })].join(' ');
  }
  if (plannerUI) {
    $('replay').textContent = t('g4.replayPlan');
    $('plan').textContent = t('g4.editPlan');
    plannerUI.render();
  }
  if (!$('result').hidden) showResult();
}
const unsubscribeTexts = i18n.subscribe(applyTexts);
function loseArena() { campaign.fail(); }
function releaseArena() {
  unsubscribeTexts();
  $('view').removeEventListener('webglcontextlost', loseArena);
  view.dispose();
}
if (convoy || vau) { $('same').hidden = false; $('seed-row').hidden = false; document.body.classList.add('convoy'); }
if (vauConvoy && !g4) {
  const link = new URL(location.href);
  link.searchParams.set('planner', 'g4');
  $('g4-link').href = link;
  $('g4-link').hidden = false;
}
if (g4) {
  $('g4-panel').hidden = false;
  $('same').hidden = $('seed-row').hidden = true;
}
if (campaign) {
  $('view').addEventListener('webglcontextlost', loseArena);
  $('campaign-cancel').hidden = $('campaign-return').hidden = false;
  $('replay').hidden = $('plan').hidden = true;
}

// --- estado de cada grupo para o ecrã ---
let preview = null;
/** O comboio desta semente, antes da partida (a mesma composição que a partida vai ter). */
const convoyNow = () => (preview?.seed === ui.seed ? preview : (preview = { seed: ui.seed, ...convoyColumn(ui.seed) }));
/** Com mapa, só os romanos que o bando vê agora (e os corpos dos que já viu cair): a simulação decide, a câmara não revela nada. */
function shownGroups() {
  if (g4) return ui.session.observedGroups();
  const b = ui.session.battle, seen = ui.session.visibleIds();
  for (const id of seen) ui.everSeen.add(id);
  return b.groups.filter(g => g.side === 'lusitanos' || seen.includes(g.id) || (g.left === 'morto' && ui.everSeen.has(g.id)));
}
const groupsNow = () => ui.session ? (vau ? shownGroups() : ui.session.battle.groups)
  : [...ui.placement.map(p => ({ ...p, side: 'lusitanos', facing: vau ? Math.atan2(field.ford.y - p.y, field.ford.x - p.x) : p.y < 55 ? Math.PI / 2 : -Math.PI / 2, hidden: hiddenAt(p.x, p.y), state: 'ativo', left: null, order: { type: 'manter' } })),
    ...(legacyConvoy ? convoyNow().groups.map(c => ({ id: c.id, role: c.role, men: c.men, side: 'romanos', x: c.x, y: c.y, facing: c.facing ?? 0, state: 'ativo', left: null, order: c.order })) : []),
    ...(convoy || vau ? [] : column ?? COLUMN).map(c => ({ id: c.id, role: c.role, men: c.men, side: 'romanos', x: column ? c.x - 60 : -20 - (22 - c.along), y: 58, facing: 0, state: 'ativo', left: null, order: { type: 'mover', pace: 'marcha', path: [] } }))];
const lookup = id => groupsNow().find(g => g.id === id) || null;
// seleção de vários grupos (só no Vau): `ui.selected` é o principal e `ui.also` os restantes; qualquer outra mudança de `ui.selected` desfaz a seleção múltipla
ui.also = new Set(); ui.alsoFor = null;
/** Ids dos grupos selecionados (o principal primeiro), só os que ainda existem e estão em campo. */
function selectedIds() {
  if (ui.alsoFor !== ui.selected) ui.also.clear();
  if (!ui.selected) return [];
  return [ui.selected, ...ui.also].filter(id => { const g = lookup(id); return g && !g.left; });
}
const isSelected = id => selectedIds().includes(id);
/** Acrescenta ou tira um grupo da seleção (Shift + clique). */
function toggleSelect(id) {
  const ids = selectedIds();
  if (!ids.includes(id)) ids.push(id);
  else if (ids.length > 1) ids.splice(ids.indexOf(id), 1);
  else return;
  setSelection(ids, ids.includes(id) ? id : ids[0]);
}
function setSelection(ids, primary = ids[0]) {
  ui.selected = primary ?? null; ui.also = new Set(ids.filter(i => i !== primary)); ui.alsoFor = ui.selected;
}
/** Os carros (vazio na patrulha): os da simulação, ou os do comboio desta semente na preparação. */
const cartsNow = () => ui.session ? ui.session.carts() : legacyConvoy ? convoyNow().carts.map(c => ({ ...c, state: 'romano', moving: false, take: 0, burn: 0, tow: null })) : [];
const cartName = id => vauConvoy ? t(`vauConvoy.cart.${id}`) : t('cart.name', { n: String(id).replace(/\D+/g, '') });
const convoyFrame = () => ui.session?.convoyFrame?.();
const pct = (v, max) => Math.min(99, Math.floor(v / max * 100));
/** Estado de um carro numa linha curta (com a percentagem enquanto se toma, retoma ou queima). */
function cartState(c) {
  if (vauConvoy && c.control === 'abandoned') return t('vauConvoy.abandoned');
  if (c.state === 'queimado') return t('cart.state.burnt');
  if (c.burn > 0) return t('cart.state.burning', { p: pct(c.burn, CARGO.burnTime) });
  if (c.state === 'nosso') {
    if (c.take > 0) return t('cart.state.retaking', { p: pct(c.take, CARGO.takeTime) });
    return c.tow ? t('cart.state.towed', { group: nameOf(c.tow) }) : t('cart.state.dropped');
  }
  if (c.take > 0) return t('cart.state.taking', { p: pct(c.take, CARGO.takeTime) });
  return ui.phase === 'prep' || c.moving ? t('cart.state.moving') : t('cart.state.stopped');
}
/** O carro que o grupo `g` pode queimar mais perto dele: romano, ou nosso e sem outro grupo a rebocá-lo. */
const burnTarget = g => !g || !ui.session ? null : ui.session.carts()
  .filter(c => c.state === 'romano' || (c.state === 'nosso' && (!c.tow || c.tow === g.id)))
  .reduce((b, c) => (!b || Math.hypot(c.x - g.x, c.y - g.y) < Math.hypot(b.x - g.x, b.y - g.y) ? c : b), null);

/**
 * Perigo de um grupo lusitano, do mais grave para o menos: 'breaking' (em combate e mais uma baixa quebra-o),
 * 'outnumbered' (dois ou mais romanos em corpo a corpo com ele), 'flanked' (atacado pelo flanco há menos de 3 s),
 * 'threatened' (um romano vem direito a ele a menos de 30 m).
 */
function threatOf(g) {
  if (!ui.session || g.side !== 'lusitanos' || g.left || g.state !== 'ativo' || g.hidden) return null;
  const b = ui.session.battle, danger = ui.session.dangerOf(g.id);
  if (g.engaged && danger?.nearBreak) return 'breaking';
  if (danger && danger.foes.length >= 2) return 'outnumbered';
  if (b.t - (ui.flankedAt.get(g.id) ?? -99) < 3) return 'flanked';
  const foes = (vau ? groupsNow() : b.groups).filter(r => r.side === 'romanos' && r.left === null && r.state === 'ativo');   // com mapa, só os que se veem
  if (foes.some(r => r.order.type === 'atacar' && r.order.target === g.id && !r.engaged && Math.hypot(r.x - g.x, r.y - g.y) < 30)) return 'threatened';
  return null;
}
/** «contra X» (e «+n» se forem mais) para um grupo em corpo a corpo: quem combate quem. */
function vsOf(g) {
  if (!ui.session || !g.engaged) return '';
  // o alvo do próprio grupo primeiro, depois quem mais está em corpo a corpo com ele
  const foes = [...new Set([g.target, ...(ui.session.dangerOf(g.id)?.foes ?? [])].filter(id => id && (!g4 || lookup(id))))];
  if (!foes.length) return '';
  return foes.length > 1 ? t('vsMany', { group: nameOf(foes[0]), more: foes.length - 1 }) : t('vs', { group: nameOf(foes[0]) });
}
/** Exposição de um grupo lusitano: 'hidden' | 'exposed' | 'seen' (na preparação, pela posição). */
const exposureOf = g => ui.session
  ? (g4 ? (g.hidden ? 'hidden' : 'exposed') : ui.session.exposureOf(g.id))
  : hiddenAt(g.x, g.y) ? 'hidden' : 'exposed';
function stateOf(g) {
  if (g.left === 'morto' || g.left === 'fugiu' || g.left === 'retirou' || g.left === 'escapou') return t(`state.${g.left}`);
  if (ui.phase === 'prep') return g.side === 'lusitanos' ? t(g.hidden ? 'state.hidden' : 'state.exposed') : t('state.marching');
  if (ui.phase === 'over') return '';
  if (g.state === 'debandada') return t('state.routing');
  const threat = threatOf(g), vs = vsOf(g);
  if (threat) return [t(`state.${threat}`), vs].filter(Boolean).join(' · ');
  if (g.side === 'lusitanos' && g.order?.pace === 'furtivo') return t('state.sneaking');
  if (g.side === 'lusitanos' && ui.session?.battle.cargo) {
    const tow = towedBy(ui.session.battle, g);
    if (tow) return t('state.towing', { cart: cartName(tow.id) });
    if (!g.hidden && g.order?.type === 'tomar') return t('state.taking', { cart: cartName(g.order.cart) });
    if (!g.hidden && g.order?.type === 'queimar') return t('state.burning', { cart: cartName(g.order.cart) });
  }
  if (g.side === 'lusitanos' && g.order?.type === 'retirar') return g.order.x !== undefined ? t('cmd.fallBack') : t('state.retreating');
  if (g.side === 'romanos' && g.rough && g.role === 'legionario') return [t('state.noFormation'), vs].filter(Boolean).join(' · ');
  if (vs) return vs;
  if (g.engaged) return t('state.fighting');
  if (g.disorderT > 0) return t('state.surprised');
  if (g.hidden) return ['atacar', 'mover', 'tomar', 'queimar'].includes(g.order?.type) ? t('state.planned') : t('state.hidden');
  if (g.side === 'lusitanos') return t(`state.${exposureOf(g)}`);
  if (g.side === 'romanos') {
    const intent = ui.session?.intentOf(g.id);
    const label = { support: 'state.supporting', pursue: 'state.pursuing', hold: 'state.holdingRoad', shelter: 'state.sheltering', skirmish: 'state.skirmishing', protect: 'state.protecting', engage: 'state.pursuing', investigate: 'state.investigating', flee: 'state.reporting' }[intent];
    if (!g.alerted) return t('state.marching');
    const temper = g4 ? null : ui.session?.temperOf(g.id);
    return [label && g.order.type !== 'mover' ? t(label) : t('state.alert'), temper ? t(`temper.${temper}`) : ''].filter(Boolean).join(' · ');
  }
  return '';
}
const pips = g => {
  const start = g.start ?? g.men;
  return '●'.repeat(g.men) + `<i>${'●'.repeat(Math.max(0, start - g.men))}</i>`;
};

// --- cartões dos grupos e botões ---
function renderCards() {
  const gs = groupsNow().filter(g => g.side === 'lusitanos');
  $('cards').innerHTML = gs.map((g, i) => `<button class="card${isSelected(g.id) ? ' sel' : ''}${g.left ? ' gone' : ''}${threatOf(g) ? ' threat' : ''}${!g.left && ui.phase !== 'over' && exposureOf(g) === 'exposed' ? ' exposed' : ''}" data-id="${g.id}">
    <span class="n">${t(`group.${g.id}`)} <span class="role">${t(`role.${g.role}`)}</span></span>
    <span class="pips">${pips(g)}</span><span class="state">${stateOf(g)}</span><kbd style="justify-self:end;margin:0">${i + 1}</kbd></button>`).join('');
}
function renderOrders() {
  const sel = ui.selected && lookup(ui.selected);
  const live = ui.session && !ui.session.battle.over && !ui.session.replaying;
  const usable = sel && live && sel.left === null && sel.state === 'ativo';
  $('role').hidden = g4 || ui.phase !== 'prep';
  if (ui.phase === 'prep') {
    $('role').disabled = !sel;
    $('role').textContent = sel && sel.role === 'fundeiro' ? t('prep.toWarriors') : t('prep.toSlingers');
  }
  $('hold').hidden = $('retreat').hidden = $('fallback').hidden = ui.phase === 'prep';
  $('hold').disabled = $('retreat').disabled = $('fallback').disabled = !usable;
  $('burn').hidden = !legacyConvoy || ui.phase === 'prep';
  $('withdraw-all').hidden = !convoy || ui.phase === 'prep';
  $('burn').disabled = !usable || !burnTarget(sel);
  $('withdraw-all').disabled = !live || (!vauConvoy && ui.session.stats.withdrewAt !== null);
  if (vauConvoy) renderCargoOrders();
  const given = ui.session?.battle.signals.includes('lusitanos');
  const late = !!live && !given && ui.session.columnAlerted();   // a coluna já viu alguém: o sinal já não surpreende
  $('signal').hidden = ui.phase === 'prep';
  $('signal').disabled = !live || given;
  $('signal').classList.toggle('ready', !!live && !given && !late);
  $('signal').classList.toggle('late', late);
  $('signal').title = late ? t('signal.lateTitle') : '';
  $('prep').hidden = ui.phase !== 'prep';
  $('restart').hidden = !(convoy || vau) || ui.phase === 'prep';
  const open = exposedNames();
  if (ui.phase === 'prep') $('prep-warn').textContent = open ? t('prep.exposed', { groups: open, range: spotNow }) : t(vau ? 'vau.allHidden' : 'prep.allHidden');
  $('prep-warn').classList.toggle('bad', !!open);
  // Só avisos de estado na espera (a coluna já viu alguém, ou há grupos à vista); os controlos estão em «Controlos».
  const hint = ui.phase !== 'waiting' ? '' : late ? t('wait.seen') : open ? t('wait.exposed', { groups: open, range: spotNow }) : '';
  $('hint').classList.toggle('bad', !!hint);
  $('hint').hidden = !hint; $('hint').textContent = hint;
  $('phase').textContent = t(`phase.${ui.phase === 'over' ? 'over' : ui.phase}`);
  if (g4) {
    if (ui.phase === 'prep') plannerUI.chooseGroup(ui.selected);
    plannerUI.showLive(ui.session, ui.selected, usable);
  }
  renderMarch();
}
/** Nomes dos grupos ainda à vista e por descobrir (a coluna vê-os a `spotOpen` metros), separados por vírgulas. */
function exposedNames() {
  if (ui.session && (ui.session.battle.over || ui.session.columnAlerted())) return '';
  return groupsNow().filter(g => g.side === 'lusitanos' && !g.left && exposureOf(g) === 'exposed').map(g => nameOf(g.id)).join(', ');
}
/** Estado da marcha romana, numa linha discreta junto à barra da coluna (só um número: quando retoma a marcha). */
function renderMarch() {
  const el = $('march'), m = ui.session && !ui.session.battle.over ? ui.session.march() : null;
  el.hidden = !m || m.mode === 'gone';
  if (el.hidden) return;
  el.textContent = m.mode === 'halted' && m.resumeIn !== null ? t('march.haltedIn', { n: m.resumeIn }) : t(`march.${m.mode}`);
  el.dataset.mode = m.mode;
}

// --- textos flutuantes, faixa, registo ---
/** Prioridade das mensagens sobre os grupos: uma por grupo; uma menos importante não tapa uma mais importante. */
const POP_PRIORITY = { loss: 0, kill: 0, ack: 1, good: 2, bad: 2 };
function pop(id, text, cls, priority = POP_PRIORITY[cls] ?? 1) {
  const w = view.where(id); if (!w) return;
  const now = performance.now(), cur = ui.pops.get(id);
  if (cur && cur.el.isConnected && cur.until > now && cur.priority > priority) return;
  if (cur) cur.el.remove();
  if (priority < 2 && $('labels').querySelectorAll('.pop').length >= 6) return;   // com muita coisa a acontecer, só o importante
  const lbl = labelEls.get(id);
  let p = view.project(w.x, w.y, 4.2); if (!p.visible) return;
  if (lbl && lbl.style.display !== 'none') p = { x: parseFloat(lbl.style.left), y: parseFloat(lbl.style.top) - lbl.offsetHeight - 2 };   // por cima da etiqueta, não sobre os soldados
  const el = document.createElement('div');
  el.className = `pop ${cls}`; el.textContent = text; el.style.left = `${p.x}px`; el.style.top = `${p.y}px`;
  $('labels').appendChild(el); setTimeout(() => el.remove(), 1500);
  ui.pops.set(id, { el, priority, until: now + 900 });
}
function banner(text, rome = false, secs = 1.8) {
  const b = $('banner'); b.textContent = text; b.classList.toggle('rome', rome); b.classList.add('show'); ui.bannerT = secs;
}
function feed(text) {
  const el = document.createElement('div'); el.textContent = text; $('feed').appendChild(el);
  while ($('feed').children.length > 4) $('feed').firstChild.remove();
  setTimeout(() => el.remove(), 6200);
}
const nameOf = id => t(`group.${id}`);

// --- acontecimentos da simulação → som e imagem ---
function onEvents(events) {
  const b = ui.session.battle;
  if (ui.session.replaying && ui.phase === 'waiting' && b.signals.includes('lusitanos')) ui.phase = 'battle';
  for (const e of events) {
    const g = e.group ? groupOf(b, e.group) : null;
    if (!g4 && vau && g?.side === 'romanos' && !ui.session.visibleIds().includes(g.id) && !(g.left === 'morto' && ui.everSeen.has(g.id))) continue;   // o que o bando não vê não se mostra
    switch (e.type) {
      case 'salva': {
        const to = groupOf(b, e.target);
        if (g && to) { view.volley(g, to, g.role === 'fundeiro' ? 'stone' : 'jav', g.men); g.role === 'fundeiro' ? sfx.play.sling() : sfx.play.javelin(); }
        break;
      }
      case 'baixas':
        view.hit(e.group, e.n);
        sfx.play.death(g.side === 'lusitanos');
        if (g.side === 'lusitanos') { $('hurt').style.opacity = 1; setTimeout(() => { $('hurt').style.opacity = 0; }, 140); }
        pop(e.group, `−${e.n}`, g.side === 'lusitanos' ? 'loss' : 'kill');
        if (ui.phase === 'waiting') ui.phase = 'battle';
        break;
      case 'carga':
        view.charge(e.group); sfx.play.charge();
        pop(e.group, t('pop.charge'), g.side === 'lusitanos' ? 'good' : 'bad');
        break;
      case 'flanco': {
        const ours = g.side === 'lusitanos';
        pop(e.target, t(e.side === 'costas' ? 'pop.rear' : 'pop.flank'), ours ? 'good' : 'bad', 3);
        sfx.play.flank(); view.shake(0.35);
        if (!ours) ui.flankedAt.set(e.target, b.t);
        break;
      }
      case 'terreno':
        if (e.rough && g.side === 'romanos') { pop(e.group, t('pop.formationBroken'), 'good'); feed(t('feed.woods', { group: nameOf(e.group) })); }
        break;
      case 'apoio':
        pop(e.group, t('pop.support'), 'bad'); sfx.play.alarm();
        banner(t('banner.support', { group: nameOf(e.group), ally: nameOf(e.ally) }), true, 1.8);
        break;
      case 'persegue':
        pop(e.group, t('pop.pursuing'), 'bad');
        feed(t('feed.pursue', { group: nameOf(e.group), target: nameOf(e.target) }));
        break;
      case 'segura':
        feed(t('feed.hold', { group: nameOf(e.group) }));
        break;
      case 'cerra':
        if (!ui.closeShown) { ui.closeShown = true; if (ui.bannerT > 0) feed(t('banner.closeRanks')); else banner(t('banner.closeRanks'), true, 1.6); }
        break;
      case 'quebrou':
        sfx.play.broken(g.side === 'lusitanos'); view.shake(0.4);
        pop(e.group, t('pop.broken'), g.side === 'lusitanos' ? 'bad' : 'good', 4);
        banner(t('banner.broken', { group: nameOf(e.group) }), g.side === 'lusitanos', 1.6);
        feed(t('banner.broken', { group: nameOf(e.group) }));
        break;
      case 'revelado': case 'descoberto': case 'avistado':
        if (vau || !e.cause) break;   // no Vau quem avisa é a corneta; a sessão só marca a causa na primeira vez que um grupo é visto (o sinal revela sem causa)
        pop(e.group, t('pop.seen'), 'bad', 3); sfx.play.alarm();
        feed(t(`cause.${e.cause}`, { group: nameOf(e.group), d: e.d }));   // quem foi visto e porquê
        if (!ui.spottedShown) { ui.spottedShown = true; banner(t('banner.seenGroup', { group: nameOf(e.group) }), true, 2.4); }
        break;
      case 'corneta':   // ouve-se de longe: é como o bando sabe que a coluna está avisada
        sfx.play.alarm(); banner(t('banner.horn'), true, 2.2); feed(t('feed.horn'));
        break;
      case 'exposto':
        pop(e.group, t('pop.exposed'), 'bad'); feed(t('feed.exposed', { group: nameOf(e.group) }));
        break;
      case 'investiga':
        feed(t('feed.investigate', { group: nameOf(e.group) }));
        break;
      case 'foge':
        feed(t('feed.flee', { group: nameOf(e.group) }));
        break;
      case 'carro-tomado':
        pop(e.group, t('pop.cartTaken'), 'good', 3); sfx.play.charge();
        feed(t('feed.cartTaken', { group: nameOf(e.group), cart: cartName(e.cart) }));
        break;
      case 'carro-retomado':
        sfx.play.alarm(); banner(t('banner.cartRetaken', { group: nameOf(e.group), cart: cartName(e.cart) }), true, 1.8);
        feed(t('banner.cartRetaken', { group: nameOf(e.group), cart: cartName(e.cart) }));
        break;
      case 'carro-largado':
        feed(t('feed.cartDropped', { group: nameOf(e.group), cart: cartName(e.cart) }));
        break;
      case 'carro-queimado': {
        const c = ui.session.cartOf(e.cart);
        if (c) view.flare(c.x, c.y);
        sfx.play.flank(); banner(t('banner.cartBurned', { cart: cartName(e.cart) }), false, 1.6);
        feed(t('banner.cartBurned', { cart: cartName(e.cart) }));
        break;
      }
      case 'carro-levado':
        sfx.play.broken(false); banner(t('banner.cartCarried', { group: nameOf(e.group), cart: cartName(e.cart) }), false, 2);
        feed(t('banner.cartCarried', { group: nameOf(e.group), cart: cartName(e.cart) }));
        break;
      case 'carro-escapou':
        sfx.play.alarm(); banner(t('banner.cartEscaped', { cart: cartName(e.cart) }), true, 1.8);
        feed(t('banner.cartEscaped', { cart: cartName(e.cart) }));
        break;
      case 'protege':   // a escolta corre para um carro (uma vez por grupo, para não encher o registo)
        if (ui.protectShown.has(e.group)) break;
        ui.protectShown.add(e.group); pop(e.group, t('pop.protect'), 'bad');
        feed(t('feed.protect', { group: nameOf(e.group), cart: cartName(e.cart) }));
        break;
      case 'saiu':
        feed(`${nameOf(e.group)} — ${t(`state.${e.how}`)}`);
        break;
      case 'fim':
        ui.phase = 'over';
        sfx.play.end(e.outcome === 'vitoria');
        {
          const ended = ui.session;
          setTimeout(() => { if (ui.session === ended) { ui.endShown = true; showResult(); } }, 1400);
        }
        break;
    }
  }
}

// --- partidas ---
function startBattle(watching = false) {
  sfx.unlock();
  ui.session = g4 ? plannerUI.start(watching) : createSession({ seed: ui.seed, placement: ui.placement, column: column ?? undefined, op, field });
  ui.cargoTarget = null;
  ui.everSeen = new Set();
  ui.phase = 'waiting'; ui.acc = 0; ui.endShown = false; ui.spottedShown = false; ui.closeShown = false; ui.slow = 0; ui.flankedAt = new Map(); ui.pops = new Map(); ui.protectShown = new Set();
  view.setPrep(false); view.reset();
  $('result').hidden = true; $('progress').querySelector('.sig').style.display = 'none';
  renderOrders();
}
function backToPrep(nextSeed) {
  if (nextSeed) ui.seed++;
  ui.session = null; ui.phase = 'prep'; ui.selected = null; ui.paused = false;
  ui.cargoTarget = null;
  view.reset(); view.setPrep(true);
  $('result').hidden = true; $('progress').querySelector('.sig').style.display = 'none';
  applyTexts(); renderOrders();
}
function giveSignal() {
  if (!ui.session || ui.session.battle.over) return;
  if (!ui.session.order({ type: 'sinal' }).ok) return;
  if (g4) {
    sfx.play.signal();
    ui.phase = 'battle';
    renderOrders();
    return;
  }
  const surprised = ui.session.stats.signalSurprised;
  if (surprised) {   // emboscada a sério: corneta, grito, clarão, câmara lenta
    sfx.play.signal(); view.shake(0.9); ui.slow = 0.9;
    banner(t('signal.banner'));
    $('flash').style.opacity = 1; setTimeout(() => { $('flash').style.opacity = 0; }, 160);
    feed(t('signal.surprised', { count: surprised }));
  } else {   // Roma já estava pronta: o sinal só solta os escondidos — sem festa
    sfx.play.signalLate(); view.shake(0.25);
    banner(t('signal.late'), true, 1.8);
    feed(t('signal.lateFeed'));
  }
  const sig = $('progress').querySelector('.sig'); sig.style.display = 'block'; sig.style.left = `${ui.session.progress() * 100}%`;
  sig.classList.toggle('late', !surprised);
  ui.phase = 'battle';
  renderOrders();
}
function order(cmd) {
  if (!ui.session) return false;
  const ids = selectedIds(); if (!ids.length) return false;
  let first = null;
  for (const id of ids) {
    const c = typeof cmd === 'function' ? cmd(lookup(id), id, ids) : cmd;   // `cmd` pode ser uma função: um comando por grupo
    if (!c) continue;
    const r = ui.session.order({ group: id, ...c });
    if (r.ok) { first ??= c; pop(id, t(`ack.${c.pace === 'furtivo' ? 'furtivo' : c.type === 'retirar' && c.x !== undefined ? 'recuar' : c.type}`), 'ack'); }
  }
  if (first) sfx.play.order(first.pace === 'furtivo' ? 'furtivo' : first.type === 'retirar' && first.x !== undefined ? 'recuar' : first.type);
  return !!first;
}
/**
 * Destino de cada grupo ao mover vários: o ponto clicado mais a posição relativa que cada um tinha (a disposição mantém-se,
 * apertada até 30 m do centro), levado para o chão livre mais perto e afastado dos outros destinos.
 */
function snapToGround(x, y) {   // o ponto transitável mais perto (os destinos de grupo podem ficar na estrada ou no vau, mas não em rocha ou água funda)
  const W = field.FIELD.w, H = field.FIELD.h, cx = Math.min(W - 1, Math.max(1, x)), cy = Math.min(H - 1, Math.max(1, y));
  if (field.nav.passable(cx, cy)) return { x: cx, y: cy };
  for (let r = 2; r <= 40; r += 2) for (let k = 0; k < 16; k++) {
    const a = k / 16 * 6.283185307179586, px = Math.min(W - 1, Math.max(1, cx + r * Math.cos(a))), py = Math.min(H - 1, Math.max(1, cy + r * Math.sin(a)));
    if (field.nav.passable(px, py)) return { x: px, y: py };
  }
  return { x: cx, y: cy };
}
function spreadTargets(ids, p) {
  const gs = ids.map(lookup).filter(Boolean);
  if (gs.length < 2 || !vau) return new Map(gs.map(g => [g.id, { x: p.x, y: p.y }]));
  const cx = gs.reduce((a, g) => a + g.x, 0) / gs.length, cy = gs.reduce((a, g) => a + g.y, 0) / gs.length;
  const far = Math.max(...gs.map(g => Math.hypot(g.x - cx, g.y - cy))), k = far > 30 ? 30 / far : 1;
  const out = gs.map(g => ({ id: g.id, men: g.men, ...snapToGround(p.x + (g.x - cx) * k, p.y + (g.y - cy) * k) }));
  for (let it = 0; it < 6; it++) for (let i = 0; i < out.length; i++) for (let j = i + 1; j < out.length; j++) {   // nenhum par de destinos mais perto do que os seus raios
    const a = out[i], b = out[j], need = radius(a.men) + radius(b.men) + 1.5, d = Math.hypot(b.x - a.x, b.y - a.y);
    if (d < need) { const ux = d > 1e-6 ? (b.x - a.x) / d : 1, uy = d > 1e-6 ? (b.y - a.y) / d : 0, push = (need - d) / 2;
      Object.assign(a, snapToGround(a.x - ux * push, a.y - uy * push)); Object.assign(b, snapToGround(b.x + ux * push, b.y + uy * push)); }
  }
  return new Map(out.map(o => [o.id, { x: o.x, y: o.y }]));
}
/** Tomar um carro com o grupo selecionado (ir lá e ficar encostado até ser nosso). */
function takeCart(c) {
  if (vauConvoy) { ui.cargoTarget = { kind: 'cart', id: c.id }; renderCargoOrders(); }
  else if (order({ type: 'tomar', cart: c.id })) ping(c.x, c.y);
}

let cargoPanelKey = '';
function renderCargoOrders() {
  const frame = convoyFrame(), panel = $('vau-cargo'), ids = selectedIds().filter(id => lookup(id)?.state === 'ativo');
  const dropping = frame?.carriedCargo.some(bundle => ids.includes(bundle.groupId));
  $('drop-cargo').hidden = !dropping;
  const target = ui.cargoTarget;
  const cart = target?.kind === 'cart' && frame?.carts.find(c => c.id === target.id);
  const loose = target?.kind === 'cargo' && frame?.looseCargo.find(c => c.id === target.id);
  panel.hidden = !cart && !loose;
  if (panel.hidden) { cargoPanelKey = ''; return; }
  const bundles = cart ? cart.bundles : [loose];
  const taking = frame.actions.find(a => ids.includes(a.actorId)
    && (a.target.id === target.id || bundles.some(bundle => bundle.id === a.target.id)));
  const canStop = cart && !cart.immobilised && cart.control === 'roman' && ids.some(id => lookup(id)?.role === 'guerreiro');
  const canTake = ids.some(id => !frame.carriedCargo.some(b => b.groupId === id));
  const pct = taking ? Math.floor(taking.ticks * 100 / taking.total) : null;
  const key = JSON.stringify([i18n.locale, target, bundles.map(b => b.id), canStop, canTake, ids.length, pct]);
  if (key === cargoPanelKey) return;
  cargoPanelKey = key;
  const button = (kind, type, id, label) => `<button data-cargo-action="${kind}" data-cargo-kind="${type}" data-cargo-id="${id}">${label}</button>`;
  panel.innerHTML = [
    `<b>${cart ? cartName(cart.id) : t(`vauConvoy.goods.${loose.type}`)}</b>`,
    ...(canStop ? [button('immobilise', 'cart', cart.id, t('vauConvoy.stop'))] : []),
    ...bundles.flatMap(bundle => [
      ...(canTake ? [button('pickup', 'cargo', bundle.id, t('vauConvoy.take', { goods: t(`vauConvoy.goods.${bundle.type}`) }))] : []),
      ...(ids.length ? [button('destroy', 'cargo', bundle.id, t('vauConvoy.destroy', { goods: t(`vauConvoy.goods.${bundle.type}`) }))] : []),
    ]),
    ...(pct === null ? [] : [`<progress max="100" value="${pct}" aria-label="${t('vauConvoy.work')}"></progress>`]),
  ].join(' ');
}

function orderCargo(kind, target) {
  const frame = convoyFrame();
  if (!frame) return;
  const cart = frame.carts.find(c => c.id === target.id || c.bundles.some(b => b.id === target.id));
  const point = cart || frame.looseCargo.find(bundle => bundle.id === target.id);
  if (!point) return;
  const ids = selectedIds().sort((a, b) => {
    const distance = id => Math.hypot(lookup(id).x - point.x, lookup(id).y - point.y);
    return distance(a) - distance(b) || (a < b ? -1 : a > b ? 1 : 0);
  });
  if (ids.some(group => ui.session.order({ type: 'convoy', group, kind, target }).ok)) ping(point.x, point.y);
}
/** Queimar o carro mais perto do grupo selecionado. */
function burnCart() {
  if (vauConvoy) {
    const frame = convoyFrame(), id = ui.cargoTarget?.id;
    const bundle = frame?.carts.find(c => c.id === id)?.bundles[0] ?? frame?.looseCargo.find(b => b.id === id);
    if (bundle) orderCargo('destroy', { kind: 'cargo', id: bundle.id });
    return;
  }
  const c = burnTarget(ui.selected && lookup(ui.selected));
  if (c && order({ type: 'queimar', cart: c.id })) ping(c.x, c.y);
}
/** Retirar o bando inteiro: todos os grupos capazes saem pela saída mais perto, com os carros que rebocam. */
function withdrawAll() {
  if (!ui.session || ui.session.battle.over || !ui.session.order({ type: 'retirar-bando' }).ok) return;
  sfx.play.order('retirar');
  if (!vauConvoy) banner(t('banner.withdrawAll'), false, 1.8);
  feed(t('banner.withdrawAll'));
  renderOrders();
}
/** Recuar para o bosque mais perto do grupo selecionado (larga o combate e fica lá a manter). */
function fallBack() {
  const spots = [];
  order(g => {
    if (!g) return null;
    const w = vau ? field.coverSpot(g.x, g.y, 0.9) : WOODS.reduce((b, o) => (!b || Math.hypot(o.x - g.x, o.y - g.y) < Math.hypot(b.x - g.x, b.y - g.y) ? o : b), null);
    spots.push(w); return { type: 'retirar', x: w.x, y: w.y };
  });
  for (const w of spots) ping(w.x, w.y);
}

// --- resultados ---
function showResult() {
  if (!ui.session || !ui.endShown) return;
  const r = ui.session.report({ language: i18n.locale }).data;
  $('r-title').textContent = t(`result.${r.outcome}`);
  $('r-text').textContent = t(r.outcome === 'escapou' && r.lusitanians.dead + r.romans.dead > 0 ? 'result.text.escapouFought' : `result.text.${r.outcome}`);
  const lus = r.lusitanians, rom = r.romans;
  const rows = [
    [t('result.losses'), `${lus.dead} / ${lus.start}`],
    [t('result.killed'), `${rom.dead} / ${rom.start}`],
    [t('result.fled'), rom.fled], [t('result.escaped'), rom.escaped],
    [t('result.length'), t('seconds', { count: Math.round(r.combatSeconds) })],
    [t('result.signal'), r.signalAt === null ? t('result.noSignal') : vau ? t('seconds', { count: Math.round(r.signalAt) }) : t('result.signalAt', { time: Math.round(r.signalAt), percent: Math.round(r.signalColumnProgress * 100) })],
    [t('result.flanks'), t('result.flanksValue', { ours: r.flanks.lusitanos, rome: r.flanks.romanos })],
  ];
  if (r.raid) {   // comboio: o grau do raide é o título; o desfecho da batalha fica numa linha
    const g = r.raid.grade;
    $('r-title').textContent = t(`raid.grade.${g}`);
    $('r-text').textContent = t(`raid.text.${g}`);
    rows.unshift(
      [t('raid.carts'), t('raid.cartsValue', { kept: r.raid.levados + r.raid.tomados, burnt: r.raid.queimados, lost: r.raid.escaparam + r.raid.perdidos, total: r.raid.carts })],
      [t('raid.loot'), t('raid.lootValue', { food: r.raid.food, arms: r.raid.arms })],
      [t('raid.outcome'), t(`result.${r.outcome}`)]);
  }
  if (r.convoy) {
    const count = (state, type) => r.convoy.cargo.filter(b => b.state.kind === state && (!type || b.type === type))
      .reduce((sum, b) => sum + b.quantity, 0);
    $('r-title').textContent = t('vauConvoy.result');
    $('r-text').textContent = t('vauConvoy.resultText');
    rows.unshift(
      [t('vauConvoy.goods.provisions'), count('secured', 'provisions')],
      [t('vauConvoy.goods.equipment'), count('secured', 'equipment')],
      [t('vauConvoy.destroyed'), count('destroyed')],
      [t('vauConvoy.delivered'), count('delivered')],
      [t('vauConvoy.recovered'), count('romanRecovered') + count('romanHeld')],
      [t('vauConvoy.unclaimed'), count('unclaimed')],
      [t('vauConvoy.withdrawn'), lus.withdrawn],
      [t('vauConvoy.surviving'), rom.start - rom.dead],
    );
  }
  $('r-stats').innerHTML = rows.map(([k, v]) => `<dt>${k}</dt><dd>${v}</dd>`).join('');
  if (g4) {
    const notes = plannerUI.debrief(ui.session);
    const items = notes.map(note => { const li = document.createElement('li'); li.textContent = note; return li; });
    const list = document.createElement('ul');
    list.append(...items);
    $('r-why').replaceChildren(...(items.length ? [list] : []));
    $('g4-recording').hidden = false;
  } else {
    const why = r.keyMoments.map(k => `<li><span class="at">${clockText(k.t)}</span>${t(`why.${whyKey(k)}`, { ...k, group: k.group ? nameOf(k.group) : '', ally: k.ally ? nameOf(k.ally) : '', cart: k.cart ? cartName(k.cart) : '' })}</li>`).join('');
    $('r-why').innerHTML = why ? `<b>${t('why.title')}</b><ul>${why}</ul>` : '';
  }
  $('r-ver').textContent = g4 ? t('g4.title') : `${r.convoy ? r.version : PROTO_VERSION} · seed ${r.seed}`;
  $('result').hidden = false;
  $('banner').classList.remove('show'); ui.bannerT = 0;
  $(campaign ? 'campaign-return' : 'replay').focus();
}
/** Chave do catálogo de um momento do relatório (a variante diz porquê: causa, quantos inimigos, flanco). */
function whyKey(k) {
  if (k.code === 'seen') return `seen.${k.cause}`;
  if (k.code === 'lost') return k.foes > 1 ? 'lostMany' : 'lost';
  if (k.code === 'romanBroke') return k.flanked ? 'romanBrokeFlank' : k.foes > 1 ? 'romanBrokeMany' : 'romanBroke';
  return k.code;
}
async function copyResults() {
  const text = g4 ? ['r-title', 'r-text', 'r-stats', 'r-why'].map(id => $(id).innerText).join('\n')
    : ui.session.report({ language: i18n.locale }).text;
  try { await navigator.clipboard.writeText(text); $('copy-status').textContent = t('result.copied'); $('copy-text').hidden = true; }
  catch {
    const ta = $('copy-text'); ta.hidden = false; ta.value = text; ta.select();
    let ok = false; try { ok = document.execCommand('copy'); } catch { /* bloqueado */ }
    $('copy-status').textContent = ok ? t('result.copied') : t('result.copyFailed');
  }
}

// --- rato e teclado ---
const canvas = $('view');
const nearestGroup = (p, side) => {
  let best = null, bd = Infinity;
  for (const g of groupsNow()) {
    if (g.side !== side || g.left) continue;
    const d = Math.hypot(g.x - p.x, g.y - p.y);
    if (d < radius(g.men) + 3 && d < bd) { best = g; bd = d; }
  }
  return best;
};
/** O carro vivo debaixo do ponteiro (a menos de 3 m do centro), só durante a partida. */
const cartUnder = p => !ui.session || ui.session.battle.over ? null : ui.session.carts()
  .filter(c => (vauConvoy || cartLive(c)) && Math.hypot(c.x - p.x, c.y - p.y) < 3)
  .sort((a, b) => Math.hypot(a.x - p.x, a.y - p.y) - Math.hypot(b.x - p.x, b.y - p.y))[0] ?? null;
function ping(x, y) {
  const p = view.project(x, y, 0.2); const el = document.createElement('div');
  el.className = 'ping'; el.style.left = `${p.x}px`; el.style.top = `${p.y}px`; $('labels').appendChild(el); setTimeout(() => el.remove(), 650);
}
let panDrag = null, box = null;
const boxEl = document.createElement('div');   // o retângulo da seleção por arrasto (Shift + arrastar)
boxEl.style.cssText = 'position:fixed;display:none;pointer-events:none;border:1px dashed #f4e7c0;background:rgba(244,231,192,0.12);z-index:30';
document.body.appendChild(boxEl);
/** Seleciona (ou acrescenta à seleção) os grupos lusitanos cujo centro cai dentro do retângulo, em píxeis do ecrã. */
function selectInBox(x0, y0, x1, y1) {
  const r = canvas.getBoundingClientRect(), lo = { x: Math.min(x0, x1) - r.left, y: Math.min(y0, y1) - r.top }, hi = { x: Math.max(x0, x1) - r.left, y: Math.max(y0, y1) - r.top };
  const ids = groupsNow().filter(g => g.side === 'lusitanos' && !g.left && g.state === 'ativo' && g.men > 0).filter(g => {
    const q = view.project(g.x, g.y, 1); return q.visible && q.x >= lo.x && q.x <= hi.x && q.y >= lo.y && q.y <= hi.y;
  }).map(g => g.id);
  if (!ids.length) return;
  const all = [...new Set([...selectedIds(), ...ids])];
  setSelection(all, ui.selected && all.includes(ui.selected) ? ui.selected : all[0]);
}
canvas.addEventListener('pointerdown', ev => {
  sfx.unlock();
  const p = view.pick(ev.clientX, ev.clientY); if (!p) return;
  if (g4 && ui.phase === 'prep' && ev.button === 0 && plannerUI.useOpeningPoint(p)) return;
  const foe = ui.session && !ui.session.battle.over ? nearestGroup(p, 'romanos') : null;
  const cart = cartUnder(p);
  if (vauConvoy && (ev.button === 0 || ev.button === 2) && !ev.shiftKey) {
    const loose = convoyFrame()?.looseCargo.find(bundle => Math.hypot(bundle.x - p.x, bundle.y - p.y) < 1.8);
    if (loose) { ui.cargoTarget = { kind: 'cargo', id: loose.id }; renderCargoOrders(); return; }
  }
  if ((ev.button === 0 || ev.button === 2) && !ev.shiftKey && cart && ui.selected && !nearestGroup(p, 'lusitanos')) { takeCart(cart); return; }
  if (ev.button === 0 && foe && ui.selected && !nearestGroup(p, 'lusitanos')) { order({ type: 'atacar', target: foe.id }); ping(foe.x, foe.y); return; }
  if (ev.button === 0 && vau && ev.shiftKey && ui.session && !ui.session.battle.over) {   // vários grupos: Shift + clique alterna, Shift + arrastar faz uma caixa
    const g = nearestGroup(p, 'lusitanos');
    box = { x0: ev.clientX, y0: ev.clientY, x1: ev.clientX, y1: ev.clientY, hit: g ? g.id : null };   // um clique num grupo alterna-o; um arrasto, mesmo a partir de um grupo, é uma caixa
    canvas.setPointerCapture(ev.pointerId);
    return;
  }
  if (ev.button === 0) {
    const g = nearestGroup(p, 'lusitanos');
    ui.selected = g ? g.id : null;
    if (g && ui.phase === 'prep') { ui.drag = g.id; canvas.setPointerCapture(ev.pointerId); }
    else if (!g) { panDrag = { x: ev.clientX, y: ev.clientY, grab: !!view.grabStart }; view.grabStart?.(ev.clientX, ev.clientY); canvas.setPointerCapture(ev.pointerId); }
  } else if (ev.button === 1) { panDrag = { x: ev.clientX, y: ev.clientY, rotate: true }; canvas.setPointerCapture(ev.pointerId); }
  else if (ev.button === 2 && ui.session && ui.selected && !ui.session.battle.over) {
    if (ev.shiftKey) { const tg = spreadTargets(selectedIds(), p); if (order(g => g && tg.has(g.id) ? { type: 'retirar', ...tg.get(g.id) } : null)) ping(p.x, p.y); }
    else if (foe) { order({ type: 'atacar', target: foe.id }); ping(foe.x, foe.y); }
    else if (vau && !ui.session.battle.signals.includes('lusitanos')) {   // antes do sinal: mover (em silêncio, se está escondido)
      const tg = spreadTargets(selectedIds(), p);   // vários grupos: cada um para o seu lugar, com a disposição que tinham
      if (order(g => g && tg.has(g.id) ? { type: 'mover', path: [tg.get(g.id)], pace: g.hidden ? 'furtivo' : 'marcha' } : null)) { for (const q of tg.values()) ping(q.x, q.y); }
    } else { order({ type: 'atacar', x: p.x, y: p.y }); ping(p.x, p.y); }
  }
});
canvas.addEventListener('pointermove', ev => {
  if (box) {
    box.x1 = ev.clientX; box.y1 = ev.clientY;
    Object.assign(boxEl.style, { display: 'block', left: `${Math.min(box.x0, box.x1)}px`, top: `${Math.min(box.y0, box.y1)}px`, width: `${Math.abs(box.x1 - box.x0)}px`, height: `${Math.abs(box.y1 - box.y0)}px` });
    return;
  }
  if (ui.drag) {
    const p = view.pick(ev.clientX, ev.clientY);
    if (p && g4) plannerUI.move(ui.drag, p);
    else if (p) placeGroup(ui.placement, ui.drag, p.x, p.y, field);
    return;
  }
  if (panDrag) {
    const dx = ev.clientX - panDrag.x, dy = ev.clientY - panDrag.y; panDrag.x = ev.clientX; panDrag.y = ev.clientY;
    if (panDrag.rotate) { view.rotate(-dx * 0.006); view.tilt?.(dy * 0.004); }
    else if (panDrag.grab) view.grabMove(ev.clientX, ev.clientY);   // o chão acompanha o cursor
    else { const k = view.camera.dist / 900; view.pan(-dx * k, -dy * k); }
    canvas.style.cursor = 'grabbing';
    return;
  }
  const p = view.pick(ev.clientX, ev.clientY);
  if (!p) return;
  const own = nearestGroup(p, 'lusitanos'), foe = ui.session && ui.selected ? nearestGroup(p, 'romanos') : null;
  canvas.style.cursor = own ? (ui.phase === 'prep' ? 'grab' : 'pointer') : ui.selected && cartUnder(p) ? 'pointer' : foe ? 'crosshair' : 'default';
});
const endDrag = () => {
  if (box) {
    if (Math.abs(box.x1 - box.x0) > 4 || Math.abs(box.y1 - box.y0) > 4) selectInBox(box.x0, box.y0, box.x1, box.y1); else if (box.hit) toggleSelect(box.hit);
    box = null; boxEl.style.display = 'none';
  }
  ui.drag = null; panDrag = null; view.grabEnd?.(); canvas.style.cursor = 'default'; };
canvas.addEventListener('pointerup', endDrag); canvas.addEventListener('pointercancel', endDrag);
canvas.addEventListener('contextmenu', ev => ev.preventDefault());
canvas.addEventListener('wheel', ev => { ev.preventDefault(); if (view.zoomAt) view.zoomAt(ev.deltaY, ev.clientX, ev.clientY, ev.deltaMode); else view.zoom(ev.deltaY > 0 ? 1.1 : 0.9); }, { passive: false });

const keys = new Set();
window.addEventListener('keydown', ev => {
  if (ev.target.tagName === 'SELECT' || ev.target.tagName === 'TEXTAREA' || ev.target.tagName === 'INPUT') return;
  keys.add(ev.code);
  if (ev.code === 'Space') { ev.preventDefault(); giveSignal(); }
  else if (ev.code === 'KeyH') order({ type: 'manter' });
  else if (ev.code === 'KeyR' && ev.shiftKey && convoy) withdrawAll();
  else if (ev.code === 'KeyR') order({ type: 'retirar' });
  else if (ev.code === 'KeyX' && convoy) burnCart();
  else if (ev.code === 'KeyB') fallBack();
  else if (ev.code === 'KeyP') togglePause();
  else if (ev.code === 'KeyF') setSpeed(ui.speed === 1 ? 2 : ui.speed === 2 ? 4 : 1);
  else if (/^Digit[1-9]$/.test(ev.code)) ui.selected = BAND_IDS[+ev.code.slice(5) - 1] ?? ui.selected;
  else if (ev.code === 'Tab') { ev.preventDefault(); const i = BAND_IDS.indexOf(ui.selected); ui.selected = BAND_IDS[(i + (ev.shiftKey ? -1 : 1) + BAND_IDS.length) % BAND_IDS.length]; }
  else if (ev.code === 'KeyC' && vau) { const g = ui.selected && lookup(ui.selected); if (g) view.focus(g.x, g.y); }
  else if (ev.code === 'Home' && vau) view.focus(field.ford.x - 26, field.ford.y - 10, 118);
  else if (ev.code === 'Escape') ui.selected = null;
});
window.addEventListener('keyup', ev => keys.delete(ev.code));
window.addEventListener('blur', () => keys.clear());

function togglePause() { ui.paused = !ui.paused; $('pause').classList.toggle('on', ui.paused); $('pause').textContent = ui.paused ? '▶' : '❚❚'; applyTexts(); }
function setSpeed(s) { ui.speed = s; for (const b of document.querySelectorAll('[data-speed]')) b.classList.toggle('on', +b.dataset.speed === s); }

// A barra de baixo muda de altura (duas linhas em ecrãs estreitos): a dica e o registo ficam sempre por cima dela.
new ResizeObserver(() => { const b = `${$('bar').offsetHeight + 22}px`; $('hint').style.bottom = $('feed').style.bottom = b; }).observe($('bar'));
$('cards').addEventListener('click', ev => { const c = ev.target.closest('.card'); if (!c) return; if (vau && ev.shiftKey && ui.session) toggleSelect(c.dataset.id); else ui.selected = c.dataset.id; });
$('start').addEventListener('click', async () => {
  if (!campaign) { startBattle(); return; }
  sfx.unlock();
  const start = $('start');
  start.disabled = true;
  $('campaign-prep-error').hidden = true;
  const placement = structuredClone(ui.placement);
  try {
    if (!await campaign.prepare(placement)) { $('campaign-prep-error').hidden = false; return; }
    ui.placement = placement;
    startBattle();
  } catch { campaign.fail(); }
  finally { start.disabled = false; }
});
$('reset').addEventListener('click', () => { if (g4) plannerUI.reset(); else ui.placement = initialPlacement(); });
$('campaign-cancel').addEventListener('click', () => campaign?.cancel());
$('campaign-return').addEventListener('click', async () => {
  if (!campaign || !ui.session?.battle.over) return;
  const button = $('campaign-return');
  button.disabled = true;
  $('campaign-result-error').hidden = true;
  try {
    if (!await campaign.finish(patrolResult(campaign.request, ui.session.battle))) $('campaign-result-error').hidden = false;
  } catch { $('campaign-result-error').hidden = false; }
  finally { button.disabled = false; }
});
$('role').addEventListener('click', () => { if (ui.selected) toggleRole(ui.placement, ui.selected); });
$('hold').addEventListener('click', () => order({ type: 'manter' }));
$('retreat').addEventListener('click', () => order({ type: 'retirar' }));
$('fallback').addEventListener('click', fallBack);
$('signal').addEventListener('click', giveSignal);
$('burn').addEventListener('click', burnCart);
$('drop-cargo').addEventListener('click', () => {
  for (const group of selectedIds()) ui.session?.order({ type: 'convoy', group, kind: 'drop' });
});
$('vau-cargo').addEventListener('click', event => {
  const button = event.target.closest('button[data-cargo-action]');
  if (button) orderCargo(button.dataset.cargoAction, { kind: button.dataset.cargoKind, id: button.dataset.cargoId });
});
$('withdraw-all').addEventListener('click', withdrawAll);
$('pause').addEventListener('click', togglePause);
for (const b of document.querySelectorAll('[data-speed]')) b.addEventListener('click', () => setSpeed(+b.dataset.speed));
$('replay').addEventListener('click', () => { if (!g4) ui.seed++; applyTexts(); startBattle(); });
$('plan').addEventListener('click', () => backToPrep(!g4));
$('g4-recording').addEventListener('click', () => startBattle(true));
$('same').addEventListener('click', () => backToPrep(false));
// Recomeçar a meio: volta à preparação com a mesma semente e a mesma colocação, para tentar outro plano já.
$('restart').addEventListener('click', () => { $('restart').blur(); backToPrep(false); });
/** Escolher a batalha (semente) na preparação: um número inteiro positivo; «Nova batalha» passa à seguinte. */
function setSeed(n) { if (ui.phase !== 'prep' || !Number.isInteger(n) || n < 1) { applyTexts(); return; } ui.seed = n; applyTexts(); }
$('seed-in').addEventListener('change', () => setSeed(Number($('seed-in').value)));
$('seed-new').addEventListener('click', () => setSeed(ui.seed + 1));
$('copy').addEventListener('click', copyResults);
$('sound').addEventListener('click', () => { sfx.unlock(); sfx.setMuted(!sfx.muted); $('sound').classList.toggle('on', !sfx.muted); });
$('help-btn').addEventListener('click', () => { $('help').hidden = !$('help').hidden; });

// --- etiquetas sobre os grupos ---
const labelEls = new Map();
const SVGNS = 'http://www.w3.org/2000/svg';
const leaders = document.createElementNS(SVGNS, 'svg');
leaders.id = 'leaders';
$('labels').appendChild(leaders);
function renderLabels() {
  const seen = new Set();
  const carried = convoyFrame()?.carriedCargo ?? [];
  for (const g of groupsNow()) {
    if (g.left || g.men <= 0 || g.x < 0) continue;   // a coluna fora do campo, na preparação, não tem etiqueta
    seen.add(g.id);
    let el = labelEls.get(g.id);
    if (!el) { el = document.createElement('div'); $('labels').appendChild(el); labelEls.set(g.id, el); }
    const w = view.where(g.id) || g, p = view.project(w.x, w.y, 3.6);
    el.style.display = p.visible ? '' : 'none';
    const threat = threatOf(g);
    el.className = `lbl ${g.side === 'romanos' ? 'rom' : ''}${isSelected(g.id) ? ' sel' : ''}${threat ? ' danger' : ''}${g.engaged ? ' fight' : ''}`;
    el.dataset.ax = p.x; el.dataset.ay = p.y;
    const goods = carried.find(bundle => bundle.groupId === g.id);
    const s = goods ? t('vauConvoy.carrying', { goods: t(`vauConvoy.goods.${goods.type}`) }) : stateOf(g);
    el.innerHTML = `<b>${t(`group.${g.id}`)}</b> <span class="p">${pips(g)}</span>${s ? `<div class="s">${s}</div>` : ''}`;
  }
  for (const c of cartsNow()) {
    if (c.state === 'levado' || c.state === 'escapou' || c.x < 0) continue;
    const key = `cart:${c.id}`; seen.add(key);
    let el = labelEls.get(key);
    if (!el) { el = document.createElement('div'); $('labels').appendChild(el); labelEls.set(key, el); }
    const p = view.project(c.x, c.y, 3.2);
    el.style.display = p.visible ? '' : 'none';
    el.className = `lbl cart${c.state === 'romano' ? ' rom' : c.state === 'nosso' ? ' ours' : ''}${c.take > 0 || c.burn > 0 ? ' danger' : ''}`;
    el.dataset.ax = p.x; el.dataset.ay = p.y;
    const cargoText = vauConvoy ? c.bundles.map(bundle => t(`vauConvoy.goods.${bundle.type}`)).join(' · ') : t(`cart.kind.${c.kind}`);
    el.innerHTML = `<b>${cartName(c.id)}</b> <span class="p">${cargoText}</span><div class="s">${cartState(c)}</div>`;
  }
  for (const [id, el] of labelEls) if (!seen.has(id)) { el.remove(); labelEls.delete(id); }
  declutter();
}
/**
 * Afasta as etiquetas que se tapam, para os lados ou para cima (o eixo em que se tapam menos), e liga cada etiqueta
 * deslocada ao seu grupo com um traço fino. As etiquetas lusitanas mexem-se menos do que as romanas.
 */
function declutter() {
  const W = innerWidth, H = innerHeight;
  const list = [...labelEls.values()].filter(el => el.style.display !== 'none').map(el => {
    const ax = +el.dataset.ax, ay = +el.dataset.ay;
    return { el, ax, ay, x: ax, y: ay, w: el.offsetWidth + 6, h: el.offsetHeight + 2, k: el.classList.contains('rom') ? 0.65 : 0.35 };
  });
  for (let iter = 0; iter < 16; iter++) {
    let moved = false;
    for (let i = 0; i < list.length; i++) for (let j = i + 1; j < list.length; j++) {
      const a = list[i], b = list[j];
      const dx = b.x - a.x, dy = (b.y - b.h / 2) - (a.y - a.h / 2);
      const ox = (a.w + b.w) / 2 - Math.abs(dx), oy = (a.h + b.h) / 2 - Math.abs(dy);
      if (ox <= 0 || oy <= 0) continue;
      moved = true;
      const wa = a.k / (a.k + b.k), wb = 1 - wa;
      if (ox < oy) { const sx = dx === 0 ? (a.ax <= b.ax ? 1 : -1) : Math.sign(dx); a.x -= sx * ox * wa; b.x += sx * ox * wb; }
      else { const sy = dy === 0 ? (a.ay <= b.ay ? 1 : -1) : Math.sign(dy); a.y -= sy * oy * wa; b.y += sy * oy * wb; }
    }
    for (const l of list) { l.x = Math.max(l.w / 2, Math.min(W - l.w / 2, l.x)); l.y = Math.max(l.h, Math.min(H, l.y)); }   // dentro do ecrã, a cada volta
    if (!moved) break;
  }
  let lines = '';
  for (const l of list) {
    l.el.style.left = `${l.x}px`; l.el.style.top = `${l.y}px`;
    if (Math.hypot(l.x - l.ax, l.y - l.ay) > 14) lines += `<line x1="${l.x}" y1="${l.y}" x2="${l.ax}" y2="${l.ay + 8}" class="${l.el.classList.contains('rom') ? 'rom' : ''}"/>`;
  }
  leaders.innerHTML = lines;
}

/**
 * Anéis do alcance de deteção romana: na preparação, à volta de todos os grupos (largos e vermelhos a descoberto,
 * curtos e claros no mato); depois, só enquanto a coluna não viu ninguém — os grupos à vista e o selecionado.
 */
function detectionRings() {
  if (g4) return [];
  if (vau && ui.phase === 'prep') {   // o que um batedor romano veria de cada grupo (a névoa da semente incluída)
    const mist = field.mistOf(vauVariant(ui.seed));
    return ui.placement.map(p => ({ x: p.x, y: p.y, r: Math.max(VISION.floor, VISION.range * VISION.scout * mist * (1 - VISION.conceal * field.concealAt(p.x, p.y))), kind: hiddenAt(p.x, p.y) ? 'hidden' : 'exposed' }));
  }
  if (ui.phase === 'prep') return ui.placement.map(p => { const hidden = hiddenAt(p.x, p.y); return { x: p.x, y: p.y, r: spotRange(p.x, p.y, hidden), kind: hidden ? 'hidden' : 'exposed' }; });
  if (!ui.session || ui.session.battle.over || ui.session.columnAlerted()) return [];
  return ui.session.battle.groups.filter(g => g.side === 'lusitanos' && g.left === null).flatMap(g => {
    const kind = ui.session.exposureOf(g.id), r = ui.session.detectionRange(g.id);
    return r !== null && (kind === 'exposed' || isSelected(g.id)) ? [{ x: g.x, y: g.y, r, kind }] : [];
  });
}

// --- ciclo ---
let last = performance.now(), uiT = 0, clashT = 0, campaignReady = false;
function frame(now) {
  const real = ui.fixedDt ?? Math.min(0.1, (now - last) / 1000); last = now;   // `ui.fixedDt`: só para testes e capturas (passo de imagem fixo)
  // câmara pelo teclado, em tempo real (não depende da simulação nem da pausa)
  const kx = (keys.has('KeyD') || keys.has('ArrowRight') ? 1 : 0) - (keys.has('KeyA') || keys.has('ArrowLeft') ? 1 : 0);
  const ky = (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0);
  const kr = (keys.has('KeyQ') ? 1 : 0) - (keys.has('KeyE') ? 1 : 0), fast = keys.has('ShiftLeft') || keys.has('ShiftRight');
  if (view.cameraKeys) { view.cameraKeys({ x: kx, y: ky, rot: kr, fast }); view.cameraUpdate(real); }
  else {
    const k = view.camera.dist / 60 * real * 40;
    view.pan(kx * k, -ky * k); view.rotate(kr * real * 1.2);
  }

  let simDt = 0;
  if (ui.session && !ui.session.battle.over && !ui.paused) {
    const slow = ui.slow > 0 ? 0.3 : 1;
    ui.slow = Math.max(0, ui.slow - real);
    ui.acc += real * ui.speed * slow;
    let n = 0;
    while (ui.acc >= DT && n < 60) { onEvents(ui.session.tick()); ui.acc -= DT; n++; }
    simDt = real * ui.speed * slow;
  }
  const visDt = ui.paused ? 0 : (ui.session ? Math.max(simDt, real * 0.3) : real);
  const threats = new Set(groupsNow().filter(g => threatOf(g)).map(g => g.id));
  view.sync(groupsNow(), visDt, { selected: new Set(selectedIds()), showPlans: ui.phase === 'waiting', lookup, threats });
  view.syncCarts(cartsNow(), visDt);
  if (vauConvoy) view.syncConvoy(convoyFrame(), visDt);
  view.setRanges(detectionRings());
  view.render();
  if (g4) plannerUI.draw(view, ui.session);
  if (campaign && !campaignReady) { campaignReady = true; campaign.ready(releaseArena); }

  // som de combate e tambor de marcha
  if (ui.session && !ui.paused) {
    const b = ui.session.battle;
    const fights = (vau ? groupsNow() : b.groups).filter(g => g.engaged && g.left === null).length;
    clashT -= real * ui.speed;
    if (fights && clashT <= 0) { sfx.play.clash(); clashT = 0.35 / fights + Math.random() * 0.2; }
    const marching = (vau ? groupsNow() : b.groups).some(g => g.side === 'romanos' && g.left === null && !g.alerted);
    sfx.play.march(real * ui.speed, marching && !b.over, Math.min(1, ui.session.progress() * 1.6));
  }
  // barra da coluna e relógio
  const prog = ui.session ? ui.session.progress() : 0;
  $('progress').querySelector('.mark').style.left = `${prog * 100}%`;
  $('progress').querySelector('.done').style.width = `${prog * 100}%`;
  const secs = ui.session ? Math.floor(ui.session.battle.t) : 0;
  $('clock').textContent = `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, '0')}`;
  if (ui.bannerT > 0) { ui.bannerT -= real; if (ui.bannerT <= 0) $('banner').classList.remove('show'); }
  renderLabels();
  uiT -= real;
  if (uiT <= 0) { uiT = 0.15; renderCards(); renderOrders(); }
  requestAnimationFrame(frame);
}

applyTexts(); renderCards(); renderOrders(); view.setPrep(true);
requestAnimationFrame(frame);

// Gancho para testes automáticos e para o playtest (consola): não faz parte da interface.
if (!g4) window.__proto = {
  get ui() { return ui; }, view, i18n,
  seed(n) { ui.seed = n; applyTexts(); },
  start: startBattle, signal: giveSignal, order: (id, cmd) => { ui.selected = id; order(cmd); }, selectedIds,
  place: (id, x, y) => placeGroup(ui.placement, id, x, y, field), role: id => toggleRole(ui.placement, id),
  run(seconds) { const end = ui.session.battle.t + seconds; while (!ui.session.battle.over && ui.session.battle.t < end) onEvents(ui.session.tick()); },
  info: () => view.info(), view, field, vau, visible: () => (ui.session ? ui.session.visibleIds() : []),
  op, withdrawAll, burn: burnCart, carts: () => cartsNow(),
};
