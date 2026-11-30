import { groundPoint, metres } from '../preparation/geometry.js';
import { createDefaultPlan, editPlan, plannerSnapshot, readPlan, resolvePlan } from '../preparation/plan.js';
import { createPreparedVauSession, replayPreparedVau } from '../preparation/session.js';
import { createVauPlanner, VAU_PREPARATION_MISSION, VAU_SLICE_TUNING } from '../preparation/vau.js';

const SAVE_KEY = 'sentinel.g4.plans.v1';
const newId = () => crypto.randomUUID();

export function createPlannerUI({ get, t, storage, seed, onDraft, onGroup, onOrder }) {
  const status = (key = '') => { get('g4-editor-status').textContent = key && t(key); };
  const liveStatus = (key = '') => { get('g4-live-status').textContent = key && t(key); };
  const nameOf = id => t('group.' + id);
  const action = (label, run) => {
    const button = document.createElement('button');
    button.textContent = t(label);
    button.addEventListener('click', run);
    return button;
  };
  const options = (el, rows, value = el.value) => {
    el.replaceChildren(...rows.map(([key, text]) => new Option(text, key)));
    if (rows.some(([key]) => key === value)) el.value = value;
  };
  const displayState = item => t('g4.state.' + item.state) + (item.uncertain ? ' · ' + t('g4.unobserved') : '');
  const anchorName = item => t('g4.site.' + item.anchorId);
  let dispatch, planner, draft, frame, selected, openingPoint, recording;
  let liveKey, saved = [];
  const pins = new Map();
  try {
    const local = JSON.parse(storage?.getItem(SAVE_KEY) ?? '[]');
    if (Array.isArray(local)) saved = local.filter(row => row?.plan && row.dispatch);
  } catch { /* Start with an empty list when storage is unavailable. */ }

  function showSaved() {
    options(get('g4-saved'), saved.map(row => [row.plan.id, row.plan.name]));
    get('g4-load').disabled = saved.length === 0;
  }

  function renderEditor() {
    const group = frame.plan.groups.find(row => row.id === selected);
    get('g4-group').value = selected ?? '';
    get('g4-opening').value = openingPoint ?? group?.opening.kind ?? 'hold';
    get('g4-opening').disabled = !group;
    get('g4-place').disabled = !group || !get('g4-anchor').value;
    get('g4-deploy').disabled = get('g4-place').disabled;
    get('g4-budget').textContent = t('g4.budget', { remaining: frame.budget.remaining, total: frame.budget.total });
    get('g4-items').replaceChildren(...frame.plan.items.map(item => {
      const row = document.createElement('div');
      row.textContent = t('g4.tool.' + item.kind) + ' · ' + nameOf(item.groupId) + ' ';
      row.append(action('g4.remove', () => apply({ kind: 'removeItem', itemId: item.id })));
      return row;
    }));
  }

  function render() {
    options(get('g4-map'), [[frame.map.id, t('g4.oVau')]]);
    options(get('g4-mission'), [[frame.plan.missionId, t('g4.convoyRaid')]]);
    options(get('g4-group'), [['', t('g4.chooseGroup')], ...frame.groups.map(group => [group.id, nameOf(group.id)])], selected);
    options(get('g4-opening'), ['hold', 'quietApproach', 'advanceOnSignal'].map(key => [key, t('g4.opening.' + key)]));
    options(get('g4-anchor'), [['', t('g4.chooseSite')], ...frame.anchors.map(anchor => {
      const tool = frame.tools.find(row => row.kind === anchor.kind);
      return [anchor.id, t('g4.siteOption', { tool: t('g4.tool.' + anchor.kind), site: t('g4.site.' + anchor.id), cost: tool.cost })];
    })]);
    options(get('g4-exit'), frame.map.exits.map((gate, index) => [gate.id, t('g4.gate', { number: index + 1 })]));
    get('g4-intel-lines').replaceChildren(...frame.briefing.map(line => {
      const li = document.createElement('li');
      li.textContent = t('g4.intel.' + line.confidence) + ' · ' + t('g4.intel.' + line.code);
      return li;
    }));
    showSaved();
    renderEditor();
  }

  function setDraft(next) {
    draft = next.plan;
    frame = plannerSnapshot(planner, draft).frame;
    onDraft(next.launch.placement);
  }

  function setup(nextSeed, nextName) {
    dispatch = { version: 1, id: newId(), missionId: VAU_PREPARATION_MISSION, seed: nextSeed };
    planner = createVauPlanner(dispatch, VAU_SLICE_TUNING);
    setDraft(createDefaultPlan(planner, { id: newId(), name: nextName || t('g4.defaultName') }));
    get('g4-name').value = draft.name;
    render();
  }

  function apply(edit, quietly = false) {
    const next = editPlan(planner, draft, { version: 1, planId: draft.id, expectedRevision: draft.revision, edit });
    if (!next.ok) {
      if (!quietly) status('g4.error.' + next.code);
      return false;
    }
    status();
    setDraft(next);
    renderEditor();
    return true;
  }

  function chooseGroup(group) {
    if ((group || null) === (selected || null)) return;
    selected = group;
    openingPoint = null;
    renderEditor();
  }

  get('g4-group').addEventListener('change', event => { chooseGroup(event.target.value); onGroup(selected); });
  get('g4-opening').addEventListener('change', event => {
    openingPoint = event.target.value === 'hold' ? null : event.target.value;
    if (openingPoint) status('g4.choosePoint');
    else apply({ kind: 'setOpening', groupId: selected, opening: { kind: 'hold' } });
  });
  get('g4-anchor').addEventListener('change', renderEditor);
  get('g4-place').addEventListener('click', () => {
    const anchor = frame.anchors.find(row => row.id === get('g4-anchor').value);
    if (anchor) apply({ kind: 'placeItem', tool: anchor.kind, anchorId: anchor.id, groupId: selected });
  });
  get('g4-deploy').addEventListener('click', () => {
    const anchor = frame.anchors.find(row => row.id === get('g4-anchor').value);
    if (anchor) apply({ kind: 'moveGroup', groupId: selected, at: anchor.at });
  });
  get('g4-new').addEventListener('click', () => { setup(dispatch.seed + 1); status(); });
  get('g4-save').addEventListener('click', () => {
    const named = resolvePlan(planner, { ...draft, id: newId(), revision: 0, name: get('g4-name').value.trim() });
    if (!named.ok) { status('g4.error.invalidPlan'); return; }
    const rows = [...saved, { plan: named.plan, dispatch }];
    try {
      if (!storage) throw new Error('Storage unavailable');
      storage.setItem(SAVE_KEY, JSON.stringify(rows));
      saved = rows;
      showSaved();
      get('g4-saved').value = named.plan.id;
      status('g4.savedNotice');
    } catch { status('g4.error.storage'); }
  });
  get('g4-load').addEventListener('click', () => {
    const row = saved.find(record => record.plan.id === get('g4-saved').value);
    if (!row) return;
    try {
      const context = createVauPlanner(row.dispatch, VAU_SLICE_TUNING);
      const result = readPlan(context, JSON.stringify(row.plan));
      if (!result.ok) { status('g4.error.' + result.code); return; }
      planner = context;
      dispatch = context.dispatch;
      openingPoint = null;
      setDraft(result);
      get('g4-name').value = draft.name;
      status();
      render();
    } catch { status('g4.error.incompatibleMission'); }
  });
  get('g4-withdraw').addEventListener('click', () => onOrder({ type: 'retirar', exitId: get('g4-exit').value }));

  function showLive(session, actor, usable) {
    const active = session && !session.battle.over;
    get('g4-live').hidden = !active;
    get('g4-withdraw').disabled = !usable || !!session?.replaying;
    const items = active ? session.preparationFrame().items : [];
    const key = JSON.stringify([items, actor, !!session?.replaying]);
    if (key === liveKey) return;
    liveKey = key;
    const rows = items.map(item => {
      const row = document.createElement('div');
      row.dataset.preparation = item.kind;
      row.dataset.state = item.state;
      row.textContent = t('g4.tool.' + item.kind) + ' · ' + nameOf(item.groupId) + ' · ' + displayState(item);
      if (item.reason) row.title = t('g4.reason.' + item.reason);
      if (item.kind === 'obstruction' && item.state === 'ready' && !session.replaying) {
        const arm = action('g4.arm', () => {
          const result = session.order({ version: 1, type: 'preparation', kind: 'activate',
            group: item.groupId, target: { kind: 'preparation', id: item.id } });
          liveStatus(result.ok ? '' : 'g4.error.' + result.code);
        });
        arm.disabled = !item.canActivate;
        if (item.activationBlock) arm.title = t('g4.error.' + item.activationBlock);
        row.append(' ', arm);
      }
      return row;
    });
    get('g4-live-items').replaceChildren(...rows);
  }

  function draw(view, session) {
    const markers = session ? session.preparationFrame().items.map(item => ({ ...item.anchor, state: item.state }))
      : frame.plan.items.map(item => frame.anchors.find(anchor => anchor.id === item.anchorId));
    if (!session) {
      const preview = frame.anchors.find(anchor => anchor.id === get('g4-anchor').value);
      if (preview && !markers.some(row => row.id === preview.id)) markers.push(preview);
    }
    const current = new Set(markers.map(marker => marker.id));
    for (const [id, pin] of pins) if (!current.has(id)) { pin.remove(); pins.delete(id); }
    for (const marker of markers) {
      if (!pins.has(marker.id)) {
        const pin = document.createElement('span');
        pin.className = 'g4-pin';
        get('g4-markers').append(pin);
        pins.set(marker.id, pin);
      }
      const pin = pins.get(marker.id), at = metres(marker.at), position = view.project(at.x, at.y, 0.6);
      pin.textContent = t('g4.tool.' + marker.kind);
      pin.dataset.state = marker.state ?? '';
      pin.hidden = !position.visible;
      pin.style.left = position.x + 'px';
      pin.style.top = position.y + 'px';
    }
  }

  setup(seed);
  return {
    render, showLive, draw, chooseGroup,
    move: (groupId, at) => apply({ kind: 'moveGroup', groupId, at: groundPoint(at) }, true),
    useOpeningPoint(at) {
      if (!openingPoint) return false;
      const kind = openingPoint;
      if (apply({ kind: 'setOpening', groupId: selected, opening: { kind, to: groundPoint(at) } })) {
        openingPoint = null;
        renderEditor();
      }
      return true;
    },
    reset() {
      openingPoint = null;
      setDraft(createDefaultPlan(planner, { id: newId(), name: draft.name }));
      render();
      status();
    },
    start(watching = false) {
      openingPoint = null;
      liveStatus();
      return watching ? replayPreparedVau(planner, recording) : createPreparedVauSession(planner, draft);
    },
    debrief(session) {
      recording = session.replayRecord();
      return session.preparationFrame().events.filter(event => event.reason).map(event => t('g4.reason.' + event.reason));
    },
  };
}
