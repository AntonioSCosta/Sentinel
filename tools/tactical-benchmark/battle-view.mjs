// Small, side-effect-free views over a battle.
export const onField = group => group.left === null;
export const able = group => onField(group) && group.state === 'ativo';

export const ownGroupsOf = battle =>
  battle.groups.filter(group => group.side === 'lusitanos' && able(group));

export const visibleEnemiesOf = battle => {
  const romans = battle.groups.filter(group => group.side === 'romanos' && onField(group));
  if (battle.vision && Array.isArray(battle.vision.lusitanos)) {
    const visible = new Set(battle.vision.lusitanos);
    return romans.filter(group => visible.has(group.id));
  }
  return romans.filter(group => !group.hidden);
};
