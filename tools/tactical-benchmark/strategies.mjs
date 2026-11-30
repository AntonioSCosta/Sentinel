// Six scripted player strategies for the tactical benchmark.
//
// Rules for every strategy:
//   * only `driver.visibleEnemies()` is inspected for enemy information;
//   * only `driver.command()` is used to act, so the simulator applies the
//     same legality checks as for a human player;
//   * no direct mutation of the battle, its signals, or hidden groups.
//
// They are deliberately simple: the goal is reproducible comparison, not a
// strong AI. Weaknesses are listed in STRATEGY_META and in the report.

const KILL_ZONE_WAIT = 300;   // seconds; fallback if the column never reaches the trigger
const RETARGET_EVERY = 2;     // seconds between retarget decisions

const byRole = (list, role) => list.filter(group => group.role === role);

const nearest = (from, list) => list.reduce((best, group) => {
  if (!best) return group;
  const d = Math.hypot(group.x - from.x, group.y - from.y);
  const bd = Math.hypot(best.x - from.x, best.y - from.y);
  return d < bd ? group : best;
}, null);

const mainBody = list => list.reduce((best, group) => (!best || group.men > best.men ? group : best), null);

const foremost = list => list.reduce((best, group) => (!best || group.x > best.x ? group : best), null);

/** Step until `pred()` is true, the battle ends, or the time limit is reached. */
function advance(driver, pred, maxSeconds = KILL_ZONE_WAIT) {
  while (!driver.battle.over && !pred() && driver.battle.t < maxSeconds) driver.step();
}

/** Wait for the head of the visible column to reach the scenario's kill zone. */
function waitForKillZone(driver, scenario) {
  advance(driver, () => {
    const head = foremost(driver.visibleEnemies());
    return !!head && head.x >= scenario.triggerX;
  });
}

function signal(driver) {
  return driver.command({ type: 'sinal' });
}

function retreatAll(driver) {
  for (const group of driver.ownGroups()) {
    if (group.order?.type === 'retirar') continue;
    driver.command({ group: group.id, type: 'retirar' });
  }
}

function alreadyAttacking(driver, group, targetId) {
  if (group.order?.type !== 'atacar' || group.order.target !== targetId) return false;
  return driver.visibleEnemies().some(target => target.id === targetId);
}

function attack(driver, group, target) {
  if (!target || alreadyAttacking(driver, group, target.id)) return false;
  return driver.command({ group: group.id, type: 'atacar', target: target.id });
}

/**
 * Full-ambush target choice: warriors take the nearest legionary, slingers
 * take the nearest velite; if the preferred role is gone, take the nearest
 * visible enemy.
 */
function fullTarget(driver, group) {
  const foes = driver.visibleEnemies();
  if (!foes.length) return null;
  const preferred = group.role === 'fundeiro' ? byRole(foes, 'velite') : byRole(foes, 'legionario');
  return nearest(group, preferred.length ? preferred : foes);
}

/** Keep every unengaged group attacking a live target. */
function pursue(driver, pickTarget) {
  let next = 0;
  while (!driver.battle.over) {
    driver.step();
    if (driver.battle.t < next) continue;
    next = driver.battle.t + RETARGET_EVERY;
    for (const group of driver.ownGroups()) {
      if (group.engaged) continue;
      attack(driver, group, pickTarget(driver, group));
    }
  }
}

export const strategies = {
  'no-attack': driver => {
    // Never signal, never order. The column is free to march past.
    driver.finish();
  },

  'full-ambush': (driver, scenario) => {
    waitForKillZone(driver, scenario);
    signal(driver);
    for (const group of driver.ownGroups()) attack(driver, group, fullTarget(driver, group));
    pursue(driver, fullTarget);
  },

  'concentrated-attack': (driver, scenario) => {
    waitForKillZone(driver, scenario);
    signal(driver);
    const target = mainBody(driver.visibleEnemies());
    for (const group of driver.ownGroups()) attack(driver, group, target);
    pursue(driver, current => mainBody(current.visibleEnemies()));
  },

  'early-retreat': driver => {
    signal(driver);
    retreatAll(driver);
    driver.finish();
  },

  'delayed-retreat': (driver, scenario) => {
    waitForKillZone(driver, scenario);
    signal(driver);
    for (const group of driver.ownGroups()) attack(driver, group, fullTarget(driver, group));
    const until = driver.battle.t + 8;
    while (!driver.battle.over && driver.battle.t < until) driver.step();
    retreatAll(driver);
    driver.finish();
  },

  'selective-engagement': (driver, scenario) => {
    waitForKillZone(driver, scenario);
    signal(driver);
    for (const group of driver.ownGroups()) {
      if (group.role === 'fundeiro') continue;   // slingers hold their ground
      attack(driver, group, nearest(group, byRole(driver.visibleEnemies(), 'velite')));
    }
    let next = 0;
    while (!driver.battle.over) {
      driver.step();
      if (driver.battle.t < next) continue;
      next = driver.battle.t + RETARGET_EVERY;
      const velites = byRole(driver.visibleEnemies(), 'velite');
      if (!velites.length) {
        retreatAll(driver);
        break;
      }
      for (const group of driver.ownGroups()) {
        if (group.role === 'fundeiro' || group.engaged) continue;
        attack(driver, group, nearest(group, velites));
      }
    }
    driver.finish();
  },
};

export const strategyNames = Object.keys(strategies);

export const STRATEGY_META = {
  'no-attack': {
    label: 'No attack',
    intent: 'Never signal and never attack; measure what the unopposed column does.',
    commands: 'none',
    weaknesses: [
      'Not a plausible player plan; it is a control for the cost of doing nothing.',
      'In the hidden scenarios the band stays concealed, so the column simply leaves.',
    ],
  },
  'full-ambush': {
    label: 'Full ambush',
    intent: 'Signal in the kill zone, send warriors at the legionaries and slingers at the velites, retarget every 2 s.',
    commands: 'signal + attack + retarget',
    weaknesses: [
      'Fixed trigger at the scenario kill zone; a human can read the column order and choose a better moment.',
      'No withdrawal threshold: it fights until the battle ends.',
      'Retargets only unengaged groups; it does not pull a group out of a losing melee.',
    ],
  },
  'concentrated-attack': {
    label: 'Concentrated attack',
    intent: 'Signal in the kill zone and put every group on the largest visible Roman group.',
    commands: 'signal + attack + retarget',
    weaknesses: [
      'Ignores the ranged screen and exposes the band to velite darts.',
      'No flanking or reserve; all groups commit to the same target.',
    ],
  },
  'early-retreat': {
    label: 'Early retreat',
    intent: 'Signal immediately and leave before contact.',
    commands: 'signal + retreat',
    weaknesses: [
      'Wastes the surprise of the signal.',
      'Does not test the Roman reaction; it is a baseline for a bloodless withdrawal.',
    ],
  },
  'delayed-retreat': {
    label: 'Delayed retreat',
    intent: 'Signal and attack in the kill zone, then withdraw after 8 s of contact.',
    commands: 'signal + attack + retreat',
    weaknesses: [
      'The 8 s delay is fixed, not adapted to casualties or morale.',
      'A group already routing cannot be saved by the retreat order.',
    ],
  },
  'selective-engagement': {
    label: 'Selective engagement',
    intent: 'Signal in the kill zone, attack only the velites with the warriors, keep the slingers back, then withdraw when the screen is gone.',
    commands: 'signal + attack (velites only) + retreat',
    weaknesses: [
      'Once the velites are gone it disengages instead of exploiting the gap.',
      'The slingers hold and do not reposition; they can be caught by legionaries.',
      'It never attacks the legionaries, so it cannot win a battle on its own.',
    ],
  },
};
