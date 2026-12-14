// Sentinel tactical terrain & scenario toolkit v2 — public surface.
export { composeTerrain, resampleLine, offsetPolyline, riverBanks, organicRibbon, scatter, crossingOf } from './terrain-composition.js';
export { OBJECT_KINDS, OBJECT_KIND_IDS, OBJECT_ID_PATTERN, compileObject, objectId, objectObstacles, slugify } from './scenario-objects.js';
export { SCENARIO_FORMAT, SCENARIO_ID_PATTERN, normalizeScenario, compileScenario, scenarioHash, serializeScenario } from './scenario-format.js';
export { VALIDATION_CODES, ELEVATION_LIMIT, validateScenario, validateCompiled, nearestPassable, canReach } from './scenario-validate.js';
export { matchMetadata, selectScenario } from './scenario-select.js';
export { SCENARIO_TEMPLATES, SCENARIO_TEMPLATE_IDS, templateById } from './templates/index.js';
export { KIND_PALETTE, exportScenario } from './export.js';
