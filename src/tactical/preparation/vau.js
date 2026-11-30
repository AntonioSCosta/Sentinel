import { CONVOY_CART_FOOTPRINT, freezeData } from '../convoy-scenario.js';
import { vauField } from '../maps/vau-field.js';
import { cartRoute } from './geometry.js';
import { createPlanner } from './plan.js';

export const VAU_PREPARATION_MISSION = 'vau-convoy';
export const VAU_PREPARATION_TUNING = freezeData({
  budget: 5,
  maxItems: 3,
  tools: {
    obstruction: { cost: 3, effect: { armTicks: 120, slowTicks: 60, speedFactor: 0.60,
      scoutRange: 16, scoutReach: 3, clearTicks: 20, scoutLimitTicks: 160 } },
    screen: { cost: 1, effect: { sightFactor: 0.80 } },
    falseTrail: { cost: 2, effect: { cueTicks: 80 } },
    slingPosition: { cost: 2, effect: { volleyFactor: 1.15 } },
    withdrawalMark: { cost: 2, effect: { boostTicks: 80, speedFactor: 1.15 } },
  },
});

const anchors = freezeData([
  { id: 'obstruction-west', kind: 'obstruction', at: { xDm: 760, yDm: 1180 }, radiusDm: 30,
    road: { fromDm: 1020, toDm: 1140 } },
  { id: 'obstruction-east', kind: 'obstruction', at: { xDm: 1748, yDm: 698 }, radiusDm: 30,
    road: { fromDm: 1950, toDm: 2080 } },
  { id: 'screen-grove', kind: 'screen', at: { xDm: 871, yDm: 1295 }, radiusDm: 30 },
  { id: 'screen-heath', kind: 'screen', at: { xDm: 1328, yDm: 408 }, radiusDm: 30 },
  { id: 'false-trail-west', kind: 'falseTrail', at: { xDm: 590, yDm: 1002 }, radiusDm: 30 },
  { id: 'false-trail-east', kind: 'falseTrail', at: { xDm: 2183, yDm: 843 }, radiusDm: 30 },
  { id: 'sling-ridge', kind: 'slingPosition', at: { xDm: 994, yDm: 326 }, radiusDm: 30 },
  { id: 'sling-terrace', kind: 'slingPosition', at: { xDm: 2274, yDm: 173 }, radiusDm: 30 },
  { id: 'withdrawal-grove', kind: 'withdrawalMark', at: { xDm: 480, yDm: 1550 }, radiusDm: 35,
    laneEnd: { xDm: 480, yDm: 1740 }, exitId: 'band-1' },
  { id: 'withdrawal-terrace', kind: 'withdrawalMark', at: { xDm: 2160, yDm: 270 }, radiusDm: 35,
    laneEnd: { xDm: 2160, yDm: 80 }, exitId: 'band-4' },
]);

const briefing = freezeData([
  { confidence: 'observed', code: 'vau.roadCrossesFord' },
  { confidence: 'estimated', code: 'vau.supplyTrafficAndScouts' },
  { confidence: 'unknown', code: 'vau.escortSpacingAndCartOrder' },
]);

export const VAU_SLICE_TUNING = freezeData({
  ...VAU_PREPARATION_TUNING,
  tools: {
    obstruction: VAU_PREPARATION_TUNING.tools.obstruction,
    withdrawalMark: VAU_PREPARATION_TUNING.tools.withdrawalMark,
  },
});

export function createVauPlanner(dispatch, preparation = VAU_PREPARATION_TUNING) {
  const field = vauField();
  return createPlanner({
    map: Object.freeze({
      id: field.id, version: 'vau-preparation-2', field, anchors,
      route: cartRoute(field, CONVOY_CART_FOOTPRINT, {
        start: 75, end: field.roadLen - 30,
        restricted: [{ from: field.fordAlong - 9, to: field.fordAlong + 9 }],
      }),
    }),
    mission: { id: VAU_PREPARATION_MISSION, rulesetVersion: 'g4-vau-convoy-1', briefing, preparation },
    dispatch,
  });
}
