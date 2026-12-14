// Export a scenario for tools that are not the simulation: the Godot demo, the map editor viewport and the art pass.
// Output is plain JSON with a coarse height grid, ground kinds, objects and routes. No functions, no engine types.
import { compileScenario, SCENARIO_FORMAT } from './scenario-format.js';

/** Neutral ground colours (linear RGB 0–1) shared by the Godot demo and any preview. Not final art. */
export const KIND_PALETTE = Object.freeze({
  prado: [0.24, 0.29, 0.16], seco: [0.36, 0.32, 0.18], urze: [0.28, 0.22, 0.2], souto: [0.12, 0.19, 0.11],
  sobreiral: [0.18, 0.25, 0.13], granito: [0.27, 0.27, 0.26], agua: [0.13, 0.2, 0.22], vau: [0.18, 0.28, 0.27],
  estrada: [0.33, 0.27, 0.19], trilho: [0.3, 0.26, 0.18], socalco: [0.3, 0.28, 0.17], clareira: [0.3, 0.32, 0.19],
});

/**
 * Bake a scenario for export. `cell` is the export grid size in metres (coarser than the simulation grid keeps the
 * JSON small); the simulation keeps its own cell from the scenario.
 */
export function exportScenario(input, { cell = 3 } = {}) {
  const compiled = compileScenario({ ...input, cell });
  const { map } = compiled;
  const heights = [], kinds = [];
  for (let j = 0; j < map.ny; j++) for (let i = 0; i < map.nx; i++) {
    heights.push(Math.round(map.grid.height[j * map.nx + i] * 10) / 10);
    kinds.push(map.kindNameAt(map.x0 + i * map.cell, map.y0 + j * map.cell));
  }
  return {
    format: SCENARIO_FORMAT,
    export: 'sentinel.terrain-export/1',
    scenario: compiled.spec.id,
    title: compiled.spec.title,
    seed: compiled.spec.seed,
    size: compiled.spec.size,
    grid: { x0: map.x0, y0: map.y0, cell: map.cell, nx: map.nx, ny: map.ny, heights, kinds },
    palette: KIND_PALETTE,
    objects: compiled.objects.map(o => ({ id: o.id, kind: o.kind, x: o.at.x, y: o.at.y, z: o.height, rotation: o.rotation, state: o.state, radius: o.radius, blocksMovement: o.blocksMovement, visual: o.visual })),
    routes: compiled.routes.map(r => ({ id: r.id, side: r.side, purpose: r.purpose, cost: Number.isFinite(r.cost) ? Math.round(r.cost) : null, pts: r.pts })),
    objectives: compiled.objectives.map(o => ({ id: o.id, kind: o.kind, x: o.at.x, y: o.at.y, z: o.height, label: o.label })),
    extractions: compiled.extractions.map(e => ({ id: e.id, x: e.at.x, y: e.at.y, z: e.height })),
    entrances: compiled.entrances.map(e => ({ id: e.id, side: e.side, x: e.at.x, y: e.at.y })),
    fords: compiled.terrainMeta.fords,
    metadata: compiled.metadata,
  };
}
