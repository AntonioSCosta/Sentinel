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
 * Roman groups the player can see: on the field and not hidden.
 * Routing groups stay visible and can still be attacked, so they are included.
 */
export const visibleEnemiesOf = battle =>
  battle.groups.filter(group => group.side === 'romanos' && onField(group) && !group.hidden);
