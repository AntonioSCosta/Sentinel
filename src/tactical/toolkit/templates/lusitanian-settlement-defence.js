// Experimental layout 2 — Defence of a Lusitanian settlement.
// Roundhouses on a spur above a river, one gated road from the south, and two side approaches. The ford east of the
// gate is the only crossing for carts. Provisional layout: final art comes from the environment pack.
import { SCENARIO_FORMAT } from '../scenario-format.js';

const id = 'lusitanian-settlement-defence';

export default {
  format: SCENARIO_FORMAT,
  id,
  title: 'Defence of a Lusitanian settlement',
  notes: 'Hold the gate and the roundhouses. The river protects the south but the ford lets the enemy turn the flank; the terraces east of the houses give cover to whoever reaches them first.',
  size: { w: 210, h: 170 },
  seed: 152,
  cell: 2,
  terrain: {
    base: 'prado',
    relief: {
      base: 5, roughness: 0.75, heathAbove: 13,
      hills: [{ x: 60, y: 55, r: 62, height: 11 }],
      ridges: [{ pts: [{ x: 0, y: 12 }, { x: 50, y: 8 }, { x: 100, y: 14 }, { x: 160, y: 8 }, { x: 210, y: 14 }], width: 28, height: 16 }],
      slopes: [{ axis: 'x', from: 0.55, to: 0.95, drop: 6 }],
    },
    rivers: [{ id: 'south-river', pts: [{ x: 0, y: 138 }, { x: 50, y: 128 }, { x: 100, y: 136 }, { x: 150, y: 124 }, { x: 210, y: 132 }],
      width: { start: 4, end: 7 }, depth: 1.3, bank: 7, fords: [{ id: 'cart-ford', along: 160, halfWidth: 9 }] }],
    roads: [{ id: 'gate-road', pts: [{ x: 72, y: 170 }, { x: 80, y: 142 }, { x: 78, y: 120 }, { x: 70, y: 96 }, { x: 63, y: 80 }, { x: 61, y: 76 }], width: 4.5 }],
    paths: [{ id: 'west-path', pts: [{ x: 0, y: 104 }, { x: 22, y: 100 }, { x: 42, y: 90 }, { x: 56, y: 80 }], width: 1.8 },
      { id: 'east-path', pts: [{ x: 210, y: 66 }, { x: 172, y: 72 }, { x: 140, y: 84 }, { x: 108, y: 88 }, { x: 80, y: 80 }], width: 1.8 },
      { id: 'ford-track', pts: [{ x: 160, y: 170 }, { x: 156, y: 144 }, { x: 152, y: 132 }, { x: 146, y: 110 }, { x: 130, y: 96 }, { x: 108, y: 88 }], width: 1.8 }],
    forests: [{ id: 'west-souto', kind: 'souto', poly: [{ x: 0, y: 20 }, { x: 30, y: 16 }, { x: 48, y: 40 }, { x: 40, y: 70 }, { x: 20, y: 84 }, { x: 0, y: 78 }], threshold: 0.42 },
      { id: 'east-oaks', kind: 'sobreiral', poly: [{ x: 150, y: 20 }, { x: 196, y: 24 }, { x: 206, y: 50 }, { x: 180, y: 70 }, { x: 150, y: 56 }], threshold: 0.44 }],
    terraces: [{ poly: [{ x: 96, y: 96 }, { x: 130, y: 104 }, { x: 140, y: 120 }, { x: 104, y: 124 }, { x: 92, y: 112 }], step: 1.2 }],
    cliffs: [{ id: 'north-ridge', pts: [{ x: 60, y: 8 }, { x: 100, y: 14 }, { x: 160, y: 8 }, { x: 210, y: 14 }], width: 6, jag: 2.6 }],
    rocks: [{ id: 'river-stones', area: { circle: { x: 92, y: 124, r: 22 } }, count: 5, radius: [1.5, 3.5] }],
  },
  objects: [
    { kind: 'gate', id: `${id}.gate.south-gate`, at: { x: 62, y: 78 }, state: 'closed' },
    { kind: 'roundhouse', id: `${id}.roundhouse.great-house`, at: { x: 48, y: 60 }, rotation: 0.2 },
    { kind: 'roundhouse', id: `${id}.roundhouse.east-house`, at: { x: 70, y: 54 }, rotation: -0.4 },
    { kind: 'roundhouse', id: `${id}.roundhouse.north-house`, at: { x: 52, y: 42 }, rotation: 1.1 },
    { kind: 'watchtower', id: `${id}.watchtower.west-ridge`, at: { x: 34, y: 52 } },
    { kind: 'supply-depot', id: `${id}.supply-depot.granary`, at: { x: 58, y: 54 } },
    { kind: 'barricade', id: `${id}.barricade.west-approach`, at: { x: 18, y: 86 }, rotation: 0.4 },
    { kind: 'barricade', id: `${id}.barricade.east-approach`, at: { x: 106, y: 96 }, rotation: -0.2 },
    { kind: 'trap-site', id: `${id}.trap-site.road-bend`, at: { x: 66, y: 102 } },
    { kind: 'trap-site', id: `${id}.trap-site.ford`, at: { x: 150, y: 130 } },
    { kind: 'concealment', id: `${id}.concealment.west-grove`, at: { x: 40, y: 86 } },
    { kind: 'concealment', id: `${id}.concealment.east-terrace`, at: { x: 116, y: 92 } },
    { kind: 'campfire', id: `${id}.campfire.house-yard`, at: { x: 60, y: 66 } },
    { kind: 'extraction-point', id: `${id}.extraction-point.north-ridge`, at: { x: 120, y: 24 } },
  ],
  routes: [
    { id: 'south-road', side: 'romanos', purpose: 'main approach', pts: [{ x: 72, y: 170 }, { x: 80, y: 142 }, { x: 78, y: 120 }, { x: 70, y: 96 }, { x: 63, y: 80 }] },
    { id: 'west-path', side: 'lusitanos', purpose: 'west approach', pts: [{ x: 0, y: 104 }, { x: 22, y: 100 }, { x: 42, y: 90 }, { x: 56, y: 82 }] },
    { id: 'east-path', side: 'lusitanos', purpose: 'east approach', pts: [{ x: 210, y: 66 }, { x: 172, y: 72 }, { x: 140, y: 84 }, { x: 108, y: 88 }, { x: 82, y: 80 }] },
    { id: 'ford-track', side: 'romanos', purpose: 'ford crossing', pts: [{ x: 160, y: 170 }, { x: 156, y: 144 }, { x: 152, y: 132 }, { x: 146, y: 110 }, { x: 130, y: 96 }, { x: 108, y: 88 }] },
  ],
  objectives: [
    { id: 'hold-gate', kind: 'hold', at: { x: 62, y: 78 }, label: 'Hold the south gate' },
    { id: 'hold-houses', kind: 'hold', at: { x: 58, y: 52 }, label: 'Hold the roundhouses' },
    { id: 'hold-ford', kind: 'hold', at: { x: 146, y: 116 }, label: 'Hold the ford' },
  ],
  entrances: [
    { id: 'south-road', side: 'romanos', at: { x: 72, y: 168 } },
    { id: 'west-track', side: 'romanos', at: { x: 2, y: 104 } },
    { id: 'east-track', side: 'romanos', at: { x: 208, y: 66 } },
  ],
  spawns: [
    { id: 'watchmen', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 52, y: 88 } },
    { id: 'terrace-band', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 118, y: 106 } },
    { id: 'ford-guard', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 152, y: 140 } },
    { id: 'slingers', side: 'lusitanos', men: 4, role: 'fundeiro', at: { x: 96, y: 92 } },
    { id: 'reserve', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 76, y: 62 } },
  ],
  extractions: [
    { id: 'north-ridge', side: 'lusitanos', at: { x: 120, y: 24 } },
  ],
  metadata: {
    encounterTypes: ['defence', 'settlement-assault'],
    region: 'lusitania-valley',
    terrain: ['river-valley', 'hillfort-spur', 'terraced'],
    settlement: 'roundhouse-village',
    weather: ['clear', 'rain', 'fog'],
    timeOfDay: ['dawn', 'day', 'dusk', 'night'],
    objectives: ['hold-gate', 'hold-houses', 'hold-ford'],
    sizes: ['medium'],
  },
};
