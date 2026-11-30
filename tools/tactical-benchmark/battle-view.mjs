// Small, side-effect-free views over a battle. Kept separate so the
// "no hidden information" rule can be tested without a running simulation.

/** Still on the field (not dead, not withdrawn, not fled, not escaped). */
export const onField = group => group.left === null;

/** On the field and still able to receive an order. */
export const able = group => onField(group) && group.state === 'ativo';

/** Lusitanian groups that can receive orders. Hidden own groups are known to the player. */
export const ownGroupsOf = battle =>
  battle.groups.filter(group => group.side === 'lusitanos' && able(group));

/**
 * Roman groups the player can see.
 *
 * - Legacy / M1.2 prototype: Romans on the field that are not hidden.
 * - G1.5a O Vau: Romans whose id is in `battle.vision.lusitanos` (the player's
 *   current sight), since Roman groups are never `hidden` there.
 *
 * Routing groups stay visible and can still be attacked, so they are included.
 */
export const visibleEnemiesOf = battle => {
  const romans = battle.groups.filter(group => group.side === 'romanos' && onField(group));
  if (battle.vision && Array.isArray(battle.vision.lusitanos)) {
    const visible = new Set(battle.vision.lusitanos);
    return romans.filter(group => visible.has(group.id));
  }
  return romans.filter(group => !group.hidden);
};
