// Automated player strategies for the tactical benchmark (legacy + O Vau + convoy).
const KILL_ZONE_WAIT = 300;

const byRole = (list, role) => list.filter(g => g.role === role);
const nearest = (from, list) => list.reduce((best, g) => {
  if (!best) return g;
  const d = Math.hypot(g.x - from.x, g.y - from.y);
  const bd = Math.hypot(best.x - from.x, best.y - from.y);
  return d < bd ? g : best;
}, null);

function advance(driver, pred, maxSeconds = KILL_ZONE_WAIT) {
  while (!driver.battle.over && !pred() && driver.battle.t < maxSeconds) driver.step();
}

function waitForKillZone(driver, scenario) {
  advance(driver, () => {
    const head = driver.visibleEnemies().reduce((a, g) => (!a || g.x > a.x ? g : a), null);
    return !!head && head.x >= (scenario.triggerX || 110);
  });
}

function signal(driver) {
  return driver.command({ type: 'sinal' });
}

function retreatAll(driver) {
  for (const g of driver.ownGroups()) {
    if (g.order?.type === 'retirar') continue;
    driver.command({ group: g.id, type: 'retirar' });
  }
}

function withdraw(driver, scenario) {
  if (scenario?.kind === 'g1.5b') {
    driver.command({ type: 'retirar-bando' });
  } else {
    retreatAll(driver);
  }
}

const isConvoy = (scenario) => scenario?.kind === 'g1.5b' || !!scenario?.capabilities?.cargo;

const KNOWN_CARTS = ['forward', 'centre', 'rear'];
const KNOWN_CARGO = ['forward-1', 'forward-2', 'centre-1', 'centre-2', 'rear-1', 'rear-2'];

function visibleCarts(driver) {
  // Headless mode: convoyFrame() returns no visible carts. Use known IDs and let
  // the simulator accept/refuse based on actual visibility and reach.
  return KNOWN_CARTS.map(id => ({ id, immobilised: false }));
}

function visibleCargo(driver) {
  return KNOWN_CARGO.map(id => ({ id }));
}

function ownGroup(driver, role) {
  const groups = driver.ownGroups().filter(g => !g.engaged);
  if (role) return groups.find(g => g.role === role) || groups[0];
  return groups[0];
}

export const strategies = {
  'no-attack': (driver, scenario) => {
    if (isConvoy(scenario)) {
      const until = driver.battle.t + 60;
      while (!driver.battle.over && driver.battle.t < until) driver.step();
      withdraw(driver, scenario);
      driver.finish();
      return;
    }
    driver.finish();
  },

  'full-ambush': (driver, scenario) => {
    if (!isConvoy(scenario)) {
      waitForKillZone(driver, scenario);
      signal(driver);
      for (const g of driver.ownGroups()) {
        const foes = driver.visibleEnemies();
        const t = foes.reduce((a, c) => (!a || c.men > a.men ? c : a), null);
        if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      }
      let next = 0;
      while (!driver.battle.over) {
        driver.step();
        if (driver.battle.t < next) continue;
        next = driver.battle.t + 2;
        for (const g of driver.ownGroups()) {
          if (g.engaged) continue;
          const foes = driver.visibleEnemies();
          const t = foes.reduce((a, c) => (!a || c.men > a.men ? c : a), null);
          if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
        }
      }
      return;
    }
    waitForKillZone(driver, scenario);
    signal(driver);
    const deadline = driver.battle.t + 120;
    while (!driver.battle.over && driver.battle.t < deadline) {
      driver.step();
      const foes = driver.visibleEnemies();
      for (const g of driver.ownGroups()) {
        if (g.engaged) continue;
        const t = foes.reduce((a, c) => (!a || c.men > a.men ? c : a), null);
        if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      }
      for (const cart of visibleCarts(driver)) {
        const actor = ownGroup(driver, 'guerreiro');
        if (actor && !cart.immobilised) driver.command({ type: 'convoy', kind: 'immobilise', group: actor.id, target: { kind: 'cart', id: cart.id } });
      }
      for (const cargo of visibleCargo(driver)) {
        const actor = ownGroup(driver, 'guerreiro');
        if (actor) driver.command({ type: 'convoy', kind: 'pickup', group: actor.id, target: { kind: 'cargo', id: cargo.id } });
      }
      if (driver.convoyResult && driver.convoyResult()) { withdraw(driver, scenario); break; }
    }
    withdraw(driver, scenario);
    driver.finish();
  },

  'concentrated-attack': (driver, scenario) => {
    if (!isConvoy(scenario)) {
      waitForKillZone(driver, scenario);
      signal(driver);
      const t = driver.visibleEnemies().reduce((a, c) => (!a || c.men > a.men ? c : a), null);
      for (const g of driver.ownGroups()) if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      let next = 0;
      while (!driver.battle.over) {
        driver.step();
        if (driver.battle.t < next) continue;
        next = driver.battle.t + 2;
        const t2 = driver.visibleEnemies().reduce((a, c) => (!a || c.men > a.men ? c : a), null);
        for (const g of driver.ownGroups()) {
          if (g.engaged) continue;
          if (t2) driver.command({ group: g.id, type: 'atacar', target: t2.id });
        }
      }
      return;
    }
    // Convoy: concentrated attack on the largest Roman escort; no cargo interaction.
    waitForKillZone(driver, scenario);
    signal(driver);
    const caDeadline = driver.battle.t + 120;
    while (!driver.battle.over && driver.battle.t < caDeadline) {
      driver.step();
      const foes = driver.visibleEnemies();
      const t = foes.reduce((a, c) => (!a || c.men > a.men ? c : a), null);
      for (const g of driver.ownGroups()) {
        if (g.engaged) continue;
        if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      }
      if (driver.convoyResult && driver.convoyResult()) { withdraw(driver, scenario); break; }
    }
    withdraw(driver, scenario);
    driver.finish();
  },

  'early-retreat': (driver, scenario) => {
    signal(driver);
    withdraw(driver, scenario);
    driver.finish();
  },

  'delayed-retreat': (driver, scenario) => {
    if (!isConvoy(scenario)) {
      waitForKillZone(driver, scenario);
      signal(driver);
      for (const g of driver.ownGroups()) {
        const foes = driver.visibleEnemies();
        const t = foes.reduce((a, c) => (!a || c.men > a.men ? c : a), null);
        if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      }
      const until = driver.battle.t + 8;
      while (!driver.battle.over && driver.battle.t < until) driver.step();
      withdraw(driver, scenario);
      driver.finish();
      return;
    }
    waitForKillZone(driver, scenario);
    signal(driver);
    const until = driver.battle.t + 30;
    while (!driver.battle.over && driver.battle.t < until) {
      driver.step();
      for (const cart of visibleCarts(driver)) {
        const actor = ownGroup(driver, 'guerreiro');
        if (actor && !cart.immobilised) driver.command({ type: 'convoy', kind: 'immobilise', group: actor.id, target: { kind: 'cart', id: cart.id } });
      }
    }
    withdraw(driver, scenario);
    driver.finish();
  },

  'destroy-cargo': (driver, scenario) => {
    waitForKillZone(driver, scenario);
    signal(driver);
    const dcDeadline = driver.battle.t + 120;
    while (!driver.battle.over && driver.battle.t < dcDeadline) {
      driver.step();
      for (const cargo of visibleCargo(driver)) {
        const actor = ownGroup(driver, 'guerreiro');
        if (actor) driver.command({ type: 'convoy', kind: 'destroy', group: actor.id, target: { kind: 'cargo', id: cargo.id } });
      }
      if (driver.convoyResult && driver.convoyResult()) { withdraw(driver, scenario); break; }
    }
    withdraw(driver, scenario);
    driver.finish();
  },

  'selective-engagement': (driver, scenario) => {
    if (!isConvoy(scenario)) {
      waitForKillZone(driver, scenario);
      signal(driver);
      for (const g of driver.ownGroups()) {
        if (g.role === 'fundeiro') continue;
        const velites = driver.visibleEnemies().filter(e => e.role === 'velite');
        const t = nearest(g, velites.length ? velites : driver.visibleEnemies());
        if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
      }
      let next = 0;
      while (!driver.battle.over) {
        driver.step();
        if (driver.battle.t < next) continue;
        next = driver.battle.t + 2;
        const velites = driver.visibleEnemies().filter(e => e.role === 'velite');
        if (!velites.length) { withdraw(driver, scenario); break; }
        for (const g of driver.ownGroups()) {
          if (g.role === 'fundeiro' || g.engaged) continue;
          const t = nearest(g, velites);
          if (t) driver.command({ group: g.id, type: 'atacar', target: t.id });
        }
      }
      driver.finish();
      return;
    }
    waitForKillZone(driver, scenario);
    signal(driver);
    let done = false;
    const selDeadline = driver.battle.t + 120;
    while (!driver.battle.over && !done && driver.battle.t < selDeadline) {
      driver.step();
      const carts = visibleCarts(driver);
      if (carts.length) {
        const cart = carts[0];
        const actor = ownGroup(driver, 'guerreiro');
        if (actor && !cart.immobilised) driver.command({ type: 'convoy', kind: 'immobilise', group: actor.id, target: { kind: 'cart', id: cart.id } });
        for (const cargo of visibleCargo(driver)) {
          const a = ownGroup(driver, 'guerreiro');
          if (a) { driver.command({ type: 'convoy', kind: 'pickup', group: a.id, target: { kind: 'cargo', id: cargo.id } }); }
        }
      }
      if (driver.convoyResult && driver.convoyResult()) { withdraw(driver, scenario); done = true; }
    }
    withdraw(driver, scenario);
    driver.finish();
  },
};

export const strategyNames = Object.keys(strategies);

export const STRATEGY_META = {
  'no-attack': { label: 'No attack', intent: 'Never signal; convoy passes.', commands: 'none', weaknesses: ['Control.'] },
  'full-ambush': { label: 'Full engagement', intent: 'Signal, fight escorts, capture all visible cargo, withdraw.', commands: 'signal + attack + convoy', weaknesses: ['Commits all groups; no withdrawal threshold.'] },
  'concentrated-attack': { label: 'Concentrated attack', intent: 'All groups on largest escort; ignore cargo.', commands: 'signal + attack', weaknesses: ['No cargo gain.'] },
  'early-retreat': { label: 'Early retreat', intent: 'Signal and leave immediately.', commands: 'signal + retreat', weaknesses: ['Baseline bloodless withdrawal.'] },
  'delayed-retreat': { label: 'Delayed retreat', intent: 'Engage 30 s, then withdraw.', commands: 'signal + attack + convoy + retreat', weaknesses: ['Fixed delay.'] },
  'selective-engagement': { label: 'Selective engagement', intent: 'Capture one cart/bundle then withdraw.', commands: 'signal + convoy (one)', weaknesses: ['Leaves most cargo.'] },
  'destroy-cargo': { label: 'Destroy cargo', intent: 'Destroy visible cargo, withdraw.', commands: 'signal + convoy (destroy)', weaknesses: ['No resource gain.'] },
};