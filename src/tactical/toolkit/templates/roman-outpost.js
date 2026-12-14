// Experimental layout 3 — Roman military outpost.
// A fortified spur above a river: one gated road from the west, a ravine path from the north, and a ford track from
// the south. Earthworks cover the open sides; the gate is closed but can be breached. Provisional layout.
import { SCENARIO_FORMAT } from '../scenario-format.js';

const id = 'roman-outpost';

export default {
  format: SCENARIO_FORMAT,
  id,
  title: 'Roman military outpost',
  notes: 'Three ways in: the west road to the gate, the north ravine onto the spur, and the ford track up the south slope. Watchtowers cover the earthworks; the supply depot and the prisoner enclosure sit inside.',
  size: { w: 200, h: 160 },
  seed: 163,
  cell: 2,
  terrain: {
    base: 'prado',
    relief: {
      base: 5, roughness: 0.8, heathAbove: 12,
      hills: [{ x: 150, y: 52, r: 58, height: 10 }],
      ridges: [{ pts: [{ x: 110, y: 18 }, { x: 150, y: 14 }, { x: 196, y: 20 }], width: 26, height: 14 }],
      walls: [{ pts: [{ x: 184, y: 32 }, { x: 192, y: 70 }, { x: 182, y: 108 }], width: 8, height: 12 }],
      slopes: [{ axis: 'y', from: 0.55, to: 0.95, drop: 7 }],
    },
    rivers: [{ id: 'border-river', pts: [{ x: 0, y: 124 }, { x: 40, y: 120 }, { x: 80, y: 128 }, { x: 120, y: 122 }, { x: 160, y: 130 }, { x: 200, y: 124 }],
      width: { start: 4, end: 6 }, depth: 1.1, bank: 6, fords: [{ id: 'south-ford', along: 100, halfWidth: 8 }] }],
    roads: [{ id: 'west-road', pts: [{ x: 0, y: 92 }, { x: 40, y: 88 }, { x: 72, y: 80 }, { x: 96, y: 70 }, { x: 116, y: 56 }, { x: 124, y: 50 }], width: 4.5 },
      { id: 'ford-road', pts: [{ x: 96, y: 160 }, { x: 100, y: 138 }, { x: 102, y: 128 }, { x: 106, y: 112 }, { x: 112, y: 90 }, { x: 118, y: 66 }, { x: 124, y: 52 }], width: 3.5, shoulder: 3 }],
    paths: [{ id: 'ravine-path', pts: [{ x: 64, y: 0 }, { x: 72, y: 26 }, { x: 84, y: 42 }, { x: 100, y: 52 }, { x: 118, y: 52 }], width: 1.8 }],
    forests: [{ id: 'west-souto', kind: 'souto', poly: [{ x: 0, y: 30 }, { x: 34, y: 26 }, { x: 50, y: 50 }, { x: 38, y: 78 }, { x: 0, y: 84 }], threshold: 0.42 },
      { id: 'south-oaks', kind: 'sobreiral', poly: [{ x: 140, y: 110 }, { x: 180, y: 106 }, { x: 198, y: 126 }, { x: 186, y: 152 }, { x: 148, y: 148 }], threshold: 0.44 }],
    patches: [{ kind: 'clareira', circle: { x: 150, y: 52, r: 24 } }],
    cliffs: [{ id: 'spur-cliff', pts: [{ x: 184, y: 32 }, { x: 192, y: 70 }, { x: 182, y: 108 }], width: 6, jag: 2.4 }],
    rocks: [{ id: 'spur-rocks', area: { poly: [{ x: 120, y: 20 }, { x: 178, y: 20 }, { x: 176, y: 42 }, { x: 126, y: 40 }] }, count: 6, radius: [2, 4] }],
  },
  objects: [
    { kind: 'gate', id: `${id}.gate.west-gate`, at: { x: 122, y: 52 }, state: 'closed' },
    { kind: 'supply-depot', id: `${id}.supply-depot.granary`, at: { x: 142, y: 48 } },
    { kind: 'prisoner-enclosure', id: `${id}.prisoner-enclosure.pen`, at: { x: 156, y: 62 } },
    { kind: 'watchtower', id: `${id}.watchtower.north-tower`, at: { x: 132, y: 34 } },
    { kind: 'watchtower', id: `${id}.watchtower.east-tower`, at: { x: 168, y: 44 } },
    { kind: 'watchtower', id: `${id}.watchtower.south-tower`, at: { x: 138, y: 72 } },
    { kind: 'campfire', id: `${id}.campfire.parade`, at: { x: 128, y: 42 } },
    { kind: 'barricade', id: `${id}.barricade.west-earthwork`, at: { x: 100, y: 76 }, rotation: 0.5 },
    { kind: 'barricade', id: `${id}.barricade.south-earthwork`, at: { x: 130, y: 82 }, rotation: -0.2 },
    { kind: 'barricade', id: `${id}.barricade.north-earthwork`, at: { x: 116, y: 38 }, rotation: 0.3 },
    { kind: 'rock-formation', id: `${id}.rock-formation.west-crag`, at: { x: 96, y: 40 } },
    { kind: 'rock-formation', id: `${id}.rock-formation.east-crag`, at: { x: 172, y: 26 } },
    { kind: 'trap-site', id: `${id}.trap-site.road-verge`, at: { x: 108, y: 58 } },
    { kind: 'trap-site', id: `${id}.trap-site.ford-bank`, at: { x: 100, y: 118 } },
    { kind: 'concealment', id: `${id}.concealment.west-scrub`, at: { x: 90, y: 62 } },
    { kind: 'concealment', id: `${id}.concealment.south-grove`, at: { x: 158, y: 96 } },
    { kind: 'abandoned-equipment', id: `${id}.abandoned-equipment.ditch`, at: { x: 104, y: 46 } },
    { kind: 'extraction-point', id: `${id}.extraction-point.west-road`, at: { x: 8, y: 92 } },
    { kind: 'extraction-point', id: `${id}.extraction-point.ravine-mouth`, at: { x: 66, y: 6 } },
  ],
  routes: [
    { id: 'west-road', side: 'romanos', purpose: 'supply road', pts: [{ x: 2, y: 92 }, { x: 40, y: 88 }, { x: 72, y: 80 }, { x: 96, y: 70 }, { x: 116, y: 56 }, { x: 122, y: 52 }] },
    { id: 'ravine-path', side: 'lusitanos', purpose: 'north approach', pts: [{ x: 64, y: 2 }, { x: 72, y: 26 }, { x: 84, y: 42 }, { x: 100, y: 52 }, { x: 116, y: 52 }] },
    { id: 'ford-road', side: 'romanos', purpose: 'south approach', pts: [{ x: 96, y: 158 }, { x: 100, y: 138 }, { x: 102, y: 128 }, { x: 106, y: 112 }, { x: 112, y: 90 }, { x: 118, y: 66 }, { x: 122, y: 54 }] },
    { id: 'south-scrub', side: 'lusitanos', purpose: 'east flank through the oaks', pts: [{ x: 190, y: 150 }, { x: 176, y: 128 }, { x: 160, y: 110 }, { x: 150, y: 94 }, { x: 146, y: 78 }] },
  ],
  objectives: [
    { id: 'breach-gate', kind: 'breach', at: { x: 122, y: 52 }, label: 'Breach the west gate' },
    { id: 'seize-supplies', kind: 'seize', at: { x: 142, y: 48 }, label: 'Seize the supply depot' },
    { id: 'free-prisoners', kind: 'rescue', at: { x: 148, y: 62 }, label: 'Free the prisoners' },
  ],
  entrances: [
    { id: 'west-road', side: 'romanos', at: { x: 2, y: 92 } },
    { id: 'south-ford', side: 'romanos', at: { x: 96, y: 158 } },
    { id: 'ravine-mouth', side: 'lusitanos', at: { x: 64, y: 2 } },
  ],
  spawns: [
    { id: 'scouts', side: 'lusitanos', men: 4, role: 'guerreiro', at: { x: 26, y: 64 } },
    { id: 'ravine-band', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 88, y: 44 } },
    { id: 'west-band', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 74, y: 74 } },
    { id: 'oak-band', side: 'lusitanos', men: 5, role: 'guerreiro', at: { x: 156, y: 108 } },
    { id: 'slingers', side: 'lusitanos', men: 4, role: 'fundeiro', at: { x: 42, y: 100 } },
  ],
  extractions: [
    { id: 'west-road', side: 'lusitanos', at: { x: 8, y: 92 } },
    { id: 'ravine-mouth', side: 'lusitanos', at: { x: 66, y: 6 } },
  ],
  metadata: {
    encounterTypes: ['outpost-assault', 'raid'],
    region: 'lusitania-border',
    terrain: ['river-valley', 'rocky-spur', 'forest'],
    settlement: 'roman-outpost',
    weather: ['clear', 'rain', 'fog'],
    timeOfDay: ['night', 'dawn', 'dusk'],
    objectives: ['breach', 'seize-supplies', 'rescue'],
    sizes: ['medium'],
  },
};
