// Experimental layout 1 — Mountain pass ambush.
// A column must cross a rock-walled pass. The band has three ways to reach the road: the forested north flank, the
// narrow goat path over the ridge, and the overgrown south approach. Provisional layout: the Astra agent owns the
// final terrain art, so these shapes are authoring data, not finished maps.
import { SCENARIO_FORMAT } from '../scenario-format.js';

const id = 'mountain-pass-ambush';

export default {
  format: SCENARIO_FORMAT,
  id,
  title: 'Mountain pass ambush',
  notes: 'A Roman column follows the pass road. Two cliff walls funnel it past a narrow neck; the band approaches from the north forest, over the goat path, or through the south scrub.',
  size: { w: 220, h: 160 },
  seed: 147,
  cell: 2,
  terrain: {
    base: 'prado',
    relief: {
      base: 6, roughness: 0.85, heathAbove: 12,
      hills: [{ x: 4, y: 40, r: 42, height: 12 }, { x: 216, y: 118, r: 38, height: 10 }],
      ridges: [{ pts: [{ x: 0, y: 14 }, { x: 60, y: 20 }, { x: 120, y: 12 }, { x: 180, y: 18 }, { x: 220, y: 12 }], width: 30, height: 25 },
        { pts: [{ x: 0, y: 148 }, { x: 60, y: 142 }, { x: 120, y: 150 }, { x: 180, y: 144 }, { x: 220, y: 150 }], width: 28, height: 21 }],
      walls: [{ pts: [{ x: 0, y: 56 }, { x: 38, y: 52 }, { x: 58, y: 57 }], width: 9, height: 15 },
        { pts: [{ x: 110, y: 58 }, { x: 150, y: 52 }, { x: 190, y: 57 }, { x: 220, y: 53 }], width: 9, height: 16 },
        { pts: [{ x: 0, y: 111 }, { x: 40, y: 108 }, { x: 70, y: 113 }], width: 8, height: 13 },
        { pts: [{ x: 140, y: 110 }, { x: 180, y: 113 }, { x: 220, y: 108 }], width: 8, height: 14 }],
    },
    roads: [{ id: 'pass-road', pts: [{ x: 0, y: 86 }, { x: 36, y: 84 }, { x: 70, y: 80 }, { x: 100, y: 82 }, { x: 122, y: 78 }, { x: 150, y: 80 }, { x: 180, y: 84 }, { x: 220, y: 82 }], width: 5 }],
    paths: [{ id: 'goat-path', pts: [{ x: 30, y: 150 }, { x: 44, y: 120 }, { x: 52, y: 100 }, { x: 70, y: 84 }, { x: 92, y: 62 }, { x: 118, y: 44 }, { x: 150, y: 34 }, { x: 190, y: 28 }], width: 1.8 },
      { id: 'hunter-track', pts: [{ x: 200, y: 0 }, { x: 186, y: 30 }, { x: 170, y: 52 }, { x: 150, y: 66 }, { x: 130, y: 80 }, { x: 126, y: 100 }, { x: 110, y: 124 }, { x: 84, y: 140 }, { x: 40, y: 148 }], width: 1.8 }],
    forests: [{ id: 'north-wood', kind: 'souto', poly: [{ x: 18, y: 58 }, { x: 60, y: 52 }, { x: 86, y: 66 }, { x: 78, y: 96 }, { x: 44, y: 100 }, { x: 12, y: 88 }], threshold: 0.4 },
      { id: 'south-oaks', kind: 'sobreiral', poly: [{ x: 130, y: 104 }, { x: 176, y: 98 }, { x: 198, y: 118 }, { x: 186, y: 146 }, { x: 146, y: 142 }, { x: 128, y: 124 }], threshold: 0.42 }],
    patches: [{ kind: 'seco', poly: [{ x: 92, y: 88 }, { x: 128, y: 92 }, { x: 140, y: 106 }, { x: 104, y: 104 }], density: 0.45 }],
    cliffs: [{ id: 'north-wall', pts: [{ x: 0, y: 56 }, { x: 38, y: 52 }, { x: 58, y: 57 }], width: 7, jag: 3 },
      { id: 'north-wall-east', pts: [{ x: 110, y: 58 }, { x: 150, y: 52 }, { x: 190, y: 57 }, { x: 220, y: 53 }], width: 7, jag: 3.2 },
      { id: 'south-wall', pts: [{ x: 0, y: 111 }, { x: 40, y: 108 }, { x: 70, y: 113 }], width: 6, jag: 2.6 },
      { id: 'south-wall-east', pts: [{ x: 140, y: 110 }, { x: 180, y: 113 }, { x: 220, y: 108 }], width: 6, jag: 2.8 }],
    rocks: [{ id: 'ridge-tors', area: { poly: [{ x: 150, y: 20 }, { x: 210, y: 22 }, { x: 208, y: 48 }, { x: 160, y: 44 }] }, count: 7, radius: [2, 5] },
      { id: 'south-tors', area: { poly: [{ x: 20, y: 118 }, { x: 64, y: 116 }, { x: 70, y: 140 }, { x: 24, y: 144 }] }, count: 5, radius: [1.5, 4] }],
  },
  objects: [
    { kind: 'barricade', id: `${id}.barricade.west-verge`, at: { x: 100, y: 72 }, rotation: 0.2 },
    { kind: 'barricade', id: `${id}.barricade.east-verge`, at: { x: 144, y: 72 }, rotation: -0.3 },
    { kind: 'trap-site', id: `${id}.trap-site.road-west`, at: { x: 88, y: 78 }, meta: { target: 'road' } },
    { kind: 'trap-site', id: `${id}.trap-site.road-east`, at: { x: 158, y: 86 }, meta: { target: 'road' } },
    { kind: 'concealment', id: `${id}.concealment.north-verge`, at: { x: 86, y: 64 } },
    { kind: 'concealment', id: `${id}.concealment.south-verge`, at: { x: 140, y: 96 } },
    { kind: 'rock-formation', id: `${id}.rock-formation.north-neck`, at: { x: 108, y: 60 } },
    { kind: 'rock-formation', id: `${id}.rock-formation.south-neck`, at: { x: 112, y: 104 } },
    { kind: 'rock-formation', id: `${id}.rock-formation.east-tors`, at: { x: 190, y: 92 } },
    { kind: 'watchtower', id: `${id}.watchtower.ridge-lookout`, at: { x: 108, y: 44 } },
    { kind: 'abandoned-equipment', id: `${id}.abandoned-equipment.roadside`, at: { x: 60, y: 88 } },
    { kind: 'campfire', id: `${id}.campfire.north-wood`, at: { x: 46, y: 90 } },
    { kind: 'extraction-point', id: `${id}.extraction-point.north-track`, at: { x: 192, y: 30 } },
    { kind: 'extraction-point', id: `${id}.extraction-point.south-forest`, at: { x: 170, y: 138 } },
  ],
  routes: [
    { id: 'roman-march', side: 'romanos', purpose: 'column march', pts: [{ x: 0, y: 86 }, { x: 70, y: 80 }, { x: 122, y: 78 }, { x: 180, y: 84 }, { x: 220, y: 82 }] },
    { id: 'north-flank', side: 'lusitanos', purpose: 'concealed approach through the south-wall gap', pts: [{ x: 84, y: 140 }, { x: 86, y: 124 }, { x: 88, y: 108 }, { x: 80, y: 92 }, { x: 70, y: 84 }, { x: 92, y: 62 }, { x: 118, y: 44 }, { x: 150, y: 34 }] },
    { id: 'goat-path', side: 'lusitanos', purpose: 'high route over the ridge', pts: [{ x: 118, y: 44 }, { x: 150, y: 34 }, { x: 190, y: 28 }] },
    { id: 'south-scrub', side: 'lusitanos', purpose: 'south approach through the gap', pts: [{ x: 160, y: 140 }, { x: 136, y: 132 }, { x: 116, y: 122 }, { x: 100, y: 112 }, { x: 92, y: 104 }, { x: 96, y: 94 }, { x: 110, y: 88 }, { x: 130, y: 84 }] },
  ],
  objectives: [
    { id: 'ambush-road', kind: 'hold', at: { x: 100, y: 82 }, label: 'Ambush the road at the neck' },
    { id: 'seal-east', kind: 'block', at: { x: 158, y: 86 }, label: 'Seal the eastern exit' },
    { id: 'watch-road', kind: 'reach', at: { x: 108, y: 44 }, label: 'Take the ridge lookout' },
  ],
  entrances: [
    { id: 'roman-west', side: 'romanos', at: { x: 2, y: 86 } },
    { id: 'roman-east', side: 'romanos', at: { x: 218, y: 82 } },
  ],
  spawns: [
    { id: 'wolves', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 80, y: 64 } },
    { id: 'boars', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 140, y: 96 } },
    { id: 'ravens', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 90, y: 104 } },
    { id: 'bears', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 120, y: 58 } },
    { id: 'slingers', side: 'lusitanos', men: 4, role: 'fundeiro', at: { x: 160, y: 88 } },
  ],
  extractions: [
    { id: 'north-track', side: 'lusitanos', at: { x: 192, y: 30 } },
    { id: 'south-forest', side: 'lusitanos', at: { x: 170, y: 138 } },
  ],
  metadata: {
    encounterTypes: ['ambush'],
    region: 'lusitania-highlands',
    terrain: ['mountain-pass', 'rocky', 'forest'],
    settlement: 'none',
    weather: ['clear', 'fog', 'rain'],
    timeOfDay: ['dawn', 'day', 'dusk'],
    objectives: ['ambush', 'block-road', 'take-lookout'],
    sizes: ['medium'],
  },
};
