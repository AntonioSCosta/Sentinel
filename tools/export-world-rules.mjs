// Exports the JS campaign rules the Godot 2D open world reuses, so both read the same numbers.
// Usage: node tools/export-world-rules.mjs [--check]
//   writes experiments/godot-sentinel-world/data/campaign_rules.json (and the RNG parity fixture);
//   --check exits 1 if the committed files differ from what the JS would produce now.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { makeRng } from '../src/campaign/rng.js';
import { YEAR_DAYS, campaignDateParts, season } from '../src/campaign/clock.js';
import { START, MEN_PER_FOOD } from '../src/campaign/state.js';
import {
  COMMUNITY_IDS, OFFICES, TRAITS, IDENTITY, POSTURES, HYSTERESIS, RECRUIT_RULE, LEVY_FREE, LEVY_TRUST,
  DEATH_TRUST, START_FOOD, HUNGER_MARGIN, NEWS_RULE, CASTIGO_PRODUCTION,
} from '../src/campaign/communities.js';
import { ATTENTION_GAIN, BANDS, ATTENTION_DECAY_DAYS, PUNISH, BURN_LOSS, SUSPECT_DAYS, TRIBUTE } from '../src/campaign/rome.js';
import { NAMES } from '../src/campaign/captains-data.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(root, 'experiments/godot-sentinel-world/data');

// Calendar: consecutive days grouped into months, as clock.js counts them.
const months = [];
for (let d = 0; d < YEAR_DAYS; d++) {
  const { month } = campaignDateParts(d);
  if (!months.length || months.at(-1).name !== month) months.push({ name: month, days: 0, season: season(d) });
  months.at(-1).days++;
}

// JSON has no Infinity: the lowest posture starts at -1e9.
const postures = POSTURES.map(p => ({ id: p.id, min: Number.isFinite(p.min) ? p.min : -1e9 }));

const rules = {
  source: 'src/campaign (exported by tools/export-world-rules.mjs; do not edit by hand)',
  start: START, men_per_food: MEN_PER_FOOD,
  calendar: { year_days: YEAR_DAYS, months, year: 147 },
  communities: { ids: COMMUNITY_IDS, offices: OFFICES, traits: TRAITS, identity: IDENTITY },
  postures, hysteresis: HYSTERESIS, recruit_rule: RECRUIT_RULE,
  levy: { free: LEVY_FREE, trust: LEVY_TRUST }, death_trust: DEATH_TRUST, start_food: START_FOOD,
  hunger_margin: HUNGER_MARGIN, news_rule: NEWS_RULE, castigo_production: CASTIGO_PRODUCTION,
  rome: { attention_gain: ATTENTION_GAIN, bands: BANDS, attention_decay_days: ATTENTION_DECAY_DAYS, punish: PUNISH,
    burn_loss: BURN_LOSS, suspect_days: SUSPECT_DAYS, tribute: TRIBUTE },
  names: NAMES,
};

// RNG parity fixture: the first draws of three seeds (as the 32-bit integers behind next()), which the Godot port
// must reproduce exactly.
const rng = Object.fromEntries([1, 147, 2026121].map(seed => {
  const r = makeRng(seed);
  return [seed, Array.from({ length: 8 }, () => r.next() * 4294967296)];   // exact 32-bit integers
}));

const files = {
  [join(out, 'campaign_rules.json')]: JSON.stringify(rules, null, 1) + '\n',
  [join(root, 'experiments/godot-sentinel-world/tests/fixtures/rng_parity.json')]: JSON.stringify(rng, null, 1) + '\n',
};

if (process.argv.includes('--check')) {
  const stale = Object.entries(files).filter(([path, text]) => {
    try { return readFileSync(path, 'utf8') !== text; } catch { return true; }
  });
  for (const [path] of stale) console.error(`stale: ${path} (run node tools/export-world-rules.mjs)`);
  process.exit(stale.length ? 1 : 0);
}
for (const [path, text] of Object.entries(files)) { writeFileSync(path, text); console.log(`wrote ${path}`); }
