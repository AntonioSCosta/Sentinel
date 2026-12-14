// Campaign map selection metadata (P4). Pure matching over the `metadata` block of a scenario spec, so the campaign can
// ask for "an ambush in the highlands at dawn" and get a map without the campaign engine knowing about terrain.
// This module does not read or change campaign state.

const list = value => (value == null ? [] : Array.isArray(value) ? value : [value]);
const intersects = (a, b) => list(a).some(v => list(b).includes(v));

/**
 * Match one scenario's metadata against a query.
 * Hard constraints: `encounterType`, `settlement`, and every id in `objectives`.
 * Soft preferences: `region`, `terrain`, `weather`, `timeOfDay`, `size` — they only change the score.
 * Returns `{ ok, score, reasons }`.
 */
export function matchMetadata(metadata, query = {}) {
  const reasons = [];
  if (!metadata) return { ok: false, score: -1, reasons: ['no metadata'] };
  if (query.encounterType && !list(metadata.encounterTypes).includes(query.encounterType)) return { ok: false, score: -1, reasons: [`encounter ${query.encounterType} not supported`] };
  if (query.settlement && metadata.settlement !== query.settlement) return { ok: false, score: -1, reasons: [`settlement ${query.settlement} does not match ${metadata.settlement}`] };
  const requiredObjectives = list(query.objectives);
  const missing = requiredObjectives.filter(id => !list(metadata.objectives).includes(id));
  if (missing.length) return { ok: false, score: -1, reasons: [`missing objectives: ${missing.join(', ')}`] };

  let score = 0;
  if (query.encounterType) score += 4;
  if (query.region && metadata.region === query.region) { score += 3; reasons.push(`region ${query.region}`); }
  const terrainHits = list(query.terrain).filter(t => list(metadata.terrain).includes(t));
  if (terrainHits.length) { score += 2 * terrainHits.length; reasons.push(`terrain ${terrainHits.join(', ')}`); }
  const weatherHits = list(query.weather).filter(w => list(metadata.weather).includes(w));
  if (weatherHits.length) { score += weatherHits.length; reasons.push(`weather ${weatherHits.join(', ')}`); }
  if (query.timeOfDay && list(metadata.timeOfDay).includes(query.timeOfDay)) { score += 1; reasons.push(`time ${query.timeOfDay}`); }
  if (query.size && list(metadata.sizes).includes(query.size)) { score += 1; reasons.push(`size ${query.size}`); }
  if (query.settlement && metadata.settlement === query.settlement) { score += 2; reasons.push(`settlement ${query.settlement}`); }
  if (requiredObjectives.length) { score += requiredObjectives.length; reasons.push(`objectives ${requiredObjectives.join(', ')}`); }
  return { ok: true, score, reasons };
}

/**
 * Rank scenarios for a query. `candidates` = [{ id, metadata }] or full specs.
 * Returns `{ selected, ranked }`, where `ranked` is deterministic (score, then id).
 */
export function selectScenario(candidates, query = {}) {
  const ranked = candidates
    .map(candidate => ({ id: candidate.id ?? candidate.spec?.id, candidate, ...matchMetadata(candidate.metadata ?? candidate.spec?.metadata, query) }))
    .filter(entry => entry.ok)
    .sort((a, b) => b.score - a.score || String(a.id).localeCompare(String(b.id)));
  return { selected: ranked[0]?.candidate ?? null, ranked };
}
