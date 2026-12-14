#!/usr/bin/env node
// Sentinel tactical map tool — validate, inspect, select and export the experimental scenario layouts.
// Usage:
//   node tools/sentinel-map-tool.mjs list
//   node tools/sentinel-map-tool.mjs validate [--all | <scenario-id> ...]
//   node tools/sentinel-map-tool.mjs select --encounter ambush --terrain rocky --time-of-day dawn
//   node tools/sentinel-map-tool.mjs export [--out art/tactical-terrain-v2-demo/data] [--cell 3] [<scenario-id> ...]
import fs from 'node:fs';
import path from 'node:path';
import { SCENARIO_TEMPLATES, SCENARIO_TEMPLATE_IDS, templateById } from '../src/tactical/toolkit/templates/index.js';
import { validateScenario } from '../src/tactical/toolkit/scenario-validate.js';
import { selectScenario } from '../src/tactical/toolkit/scenario-select.js';
import { exportScenario } from '../src/tactical/toolkit/export.js';
import { exportGodot2D } from '../src/tactical/toolkit/godot2d-export.js';

const argv = process.argv.slice(2);
const command = argv[0] ?? 'help';
const flag = name => { const i = argv.indexOf(`--${name}`); return i >= 0 ? argv[i + 1] : undefined; };
const targets = argv.slice(1).filter(a => !a.startsWith('--') && !['all'].includes(a) && !Object.values({ out: flag('out'), cell: flag('cell'), enc: flag('encounter'), terrain: flag('terrain'), time: flag('time-of-day'), region: flag('region'), objectives: flag('objectives'), in: flag('in') }).includes(a));

function usage() {
  console.log(`Sentinel tactical map tool

  list                                    show the scenario templates
  validate [--all | <id> ... | --in <file>]  check reachability, entrances, overlaps, slopes, navigation
  select --encounter <type> [--terrain ..] rank templates for a campaign encounter (P4)
  export [--out <dir>] [--cell 3] [<id>]  write JSON for the Godot demo and the art pass
  spec <id> [--out <file>]                write an editable sentinel.scenario/1 JSON (default: stdout)
  godot2d [--in <file>] [--out <dir>] [<id>]  write a Godot 2D tile scenario (default: mountain-pass-ambush)

Scenarios: ${SCENARIO_TEMPLATE_IDS.join(', ')}`);
}

function list() {
  for (const template of SCENARIO_TEMPLATES) {
    const m = template.metadata;
    console.log(`${template.id.padEnd(32)} ${String(template.size.w)}×${template.size.h} m  ${m.encounterTypes.join('/')}  ${m.terrain.join(', ')}  ${template.objects.length} objects, ${template.routes.length} routes`);
  }
}

function validate() {
  const input = flag('in');
  if (input) {
    const spec = JSON.parse(fs.readFileSync(path.resolve(input), 'utf8'));
    const report = validateScenario(spec);
    console.log(`${input}: ${report.summary}`);
    for (const error of report.errors) console.log(`  ERROR ${error.code}: ${error.message}${error.at ? ` @ ${error.at.x},${error.at.y}` : ''}`);
    for (const warning of report.warnings) console.log(`  warn  ${warning.code}: ${warning.message}${warning.at ? ` @ ${warning.at.x},${warning.at.y}` : ''}`);
    if (!report.ok) process.exitCode = 1;
    return;
  }
  const ids = argv.includes('--all') ? SCENARIO_TEMPLATE_IDS : targets.length ? targets : SCENARIO_TEMPLATE_IDS;
  let failed = 0;
  for (const id of ids) {
    const report = validateScenario(templateById(id));
    console.log(`\n${id}: ${report.summary}`);
    for (const error of report.errors) console.log(`  ERROR ${error.code}: ${error.message}${error.at ? ` @ ${error.at.x},${error.at.y}` : ''}`);
    for (const warning of report.warnings) console.log(`  warn  ${warning.code}: ${warning.message}${warning.at ? ` @ ${warning.at.x},${warning.at.y}` : ''}`);
    if (!report.ok) failed++;
  }
  if (failed) { console.error(`\n${failed} scenario(s) failed validation`); process.exitCode = 1; }
}

function select() {
  const query = {
    encounterType: flag('encounter'), region: flag('region'), terrain: flag('terrain'), weather: flag('weather'),
    timeOfDay: flag('time-of-day'), size: flag('size'), objectives: flag('objectives')?.split(',').map(s => s.trim()).filter(Boolean),
  };
  const { selected, ranked } = selectScenario(SCENARIO_TEMPLATES, query);
  if (!selected) { console.log('No scenario matches those constraints.'); process.exitCode = 2; return; }
  for (const entry of ranked) console.log(`${String(entry.score).padStart(3)}  ${entry.id}  ${entry.reasons.join('; ')}`);
  console.log(`\nselected: ${selected.id}`);
}

function exportAll() {
  const out = path.resolve(flag('out') ?? 'art/tactical-terrain-v2-demo/data');
  const cell = Number(flag('cell') ?? 3);
  fs.mkdirSync(out, { recursive: true });
  const ids = targets.length ? targets : SCENARIO_TEMPLATE_IDS;
  for (const id of ids) {
    const data = exportScenario(templateById(id), { cell });
    const file = path.join(out, `${id}.json`);
    fs.writeFileSync(file, `${JSON.stringify(data)}\n`);
    console.log(`${path.relative(process.cwd(), file)}  ${data.grid.nx}×${data.grid.ny} grid, ${data.objects.length} objects`);
  }
}

function writeSpec() {
  const id = targets[0] ?? 'mountain-pass-ambush';
  const spec = templateById(id);
  const json = JSON.stringify(spec, null, 2);
  const out = flag('out');
  if (out) { fs.writeFileSync(path.resolve(out), `${json}\n`); console.log(path.relative(process.cwd(), path.resolve(out))); }
  else console.log(json);
}

function godot2d() {
  const out = path.resolve(flag('out') ?? 'experiments/godot-sentinel-2d/data/scenarios');
  fs.mkdirSync(out, { recursive: true });
  const input = flag('in');
  if (input) {
    const spec = JSON.parse(fs.readFileSync(path.resolve(input), 'utf8'));
    const report = validateScenario(spec);
    if (!report.ok) {
      for (const error of report.errors) console.error(`${error.code}: ${error.message}`);
      console.error(`\n${input} failed validation; nothing written`);
      process.exitCode = 1;
      return;
    }
    const data = exportGodot2D(spec);
    const file = path.join(out, `${spec.id}.json`);
    fs.writeFileSync(file, `${JSON.stringify(data)}\n`);
    console.log(`${path.relative(process.cwd(), file)}  ${data.grid.w}×${data.grid.h} tiles, ${data.props.length} props, ${data.prep_anchors.length} anchors, ${data.exits.length} exits`);
    return;
  }
  const ids = targets.length ? targets : ['mountain-pass-ambush'];
  for (const id of ids) {
    const data = exportGodot2D(templateById(id));
    const file = path.join(out, `${id}.json`);
    fs.writeFileSync(file, `${JSON.stringify(data)}\n`);
    console.log(`${path.relative(process.cwd(), file)}  ${data.grid.w}×${data.grid.h} tiles, ${data.props.length} props, ${data.prep_anchors.length} anchors, ${data.exits.length} exits`);
  }
}

if (command === 'list') list();
else if (command === 'validate') validate();
else if (command === 'select') select();
else if (command === 'export') exportAll();
else if (command === 'spec') writeSpec();
else if (command === 'godot2d') godot2d();
else usage();
