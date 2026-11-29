// Automated player strategies for the tactical benchmark.
// Each strategy is a function (battle, adapter) => void that drives the battle to completion.

const until = (battle, step, pred) => {
  while (!battle.over && !pred()) step(battle);
};

export const strategies = {
  'no-attack': (battle, { step }) => {
    // Reveal and let Romans pass; no orders given.
    battle.signals.push('lusitanos');
    // trigger signal for lusitanos side to reveal
    try { /* no-op */ } catch {}
    while (!battle.over) step(battle);
  },
  'full-ambush': (battle, { step, command, groupOf }) => {
    until(battle, step, () => {
      const v = groupOf(battle, 'velites');
      return v && v.x >= 76;
    });
    command(battle, 'lusitanos', { type: 'sinal' });
    for (const id of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) {
      const target = id === 'fundeiros' ? 'vanguarda' : 'velites';
      command(battle, 'lusitanos', { group: id, type: 'atacar', target });
    }
    while (!battle.over) step(battle);
  },
  'concentrated-attack': (battle, { step, command, groupOf }) => {
    until(battle, step, () => {
      const v = groupOf(battle, 'velites');
      return v && v.x >= 76;
    });
    command(battle, 'lusitanos', { type: 'sinal' });
    for (const id of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) {
      command(battle, 'lusitanos', { group: id, type: 'atacar', target: 'vanguarda' });
    }
    while (!battle.over) step(battle);
  },
  'early-retreat': (battle, { step, command }) => {
    command(battle, 'lusitanos', { type: 'sinal' });
    for (const id of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) {
      command(battle, 'lusitanos', { group: id, type: 'retirar' });
    }
    while (!battle.over) step(battle);
  },
  'delayed-retreat': (battle, { step, command, groupOf }) => {
    until(battle, step, () => {
      const v = groupOf(battle, 'velites');
      return v && v.x >= 76;
    });
    command(battle, 'lusitanos', { type: 'sinal' });
    for (const id of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) {
      command(battle, 'lusitanos', { group: id, type: 'atacar', target: 'velites' });
    }
    // retreat after 5 seconds
    const startT = battle.t;
    until(battle, step, () => battle.t >= startT + 5);
    for (const id of ['guerreiros-norte', 'guerreiros-sul', 'fundeiros']) {
      command(battle, 'lusitanos', { group: id, type: 'retirar' });
    }
    while (!battle.over) step(battle);
  },
  'selective-engagement': (battle, { step, command, groupOf }) => {
    until(battle, step, () => {
      const v = groupOf(battle, 'velites');
      return v && v.x >= 76;
    });
    command(battle, 'lusitanos', { type: 'sinal' });
    command(battle, 'lusitanos', { group: 'guerreiros-norte', type: 'atacar', target: 'velites' });
    command(battle, 'lusitanos', { group: 'guerreiros-sul', type: 'atacar', target: 'retaguarda' });
    // fundeiros hold
    while (!battle.over) step(battle);
  },
};

export const strategyNames = Object.keys(strategies);
