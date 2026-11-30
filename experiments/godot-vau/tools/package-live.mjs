// Packages the interactive Godot client for desktop testing: the exported Godot executable + a `sim/` folder with the
// official Node.js runtime (pinned, SHA-256 verified), the bridge and ONLY the simulator modules it imports (resolved
// from the given checkout, never edited). Nothing here goes into the repository.
// Usage: node tools/package-live.mjs --platform win|linux --godot <exported exe> --out <dir> [--sim-root <checkout>]
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';

const NODE_VERSION = 'v24.22.3';   // the version CI pins (AGENTS.md)
const arg = (n, d) => { const i = process.argv.indexOf(n); return i > 0 ? process.argv[i + 1] : d; };
const HERE = path.dirname(fileURLToPath(import.meta.url)), PROJ = path.join(HERE, '..');
const platform = arg('--platform'), godot = arg('--godot'), out = arg('--out'), simRoot = path.resolve(arg('--sim-root', path.join(PROJ, '..', '..')));
if (!['win', 'linux'].includes(platform) || !godot || !out) throw new Error('usage: --platform win|linux --godot <exe> --out <dir>');
const cache = path.join(process.env.TMPDIR || '/tmp', 'sentinel-node-cache'); fs.mkdirSync(cache, { recursive: true });

// 1. Node runtime, verified against the official SHASUMS256.txt
const file = platform === 'win' ? `node-${NODE_VERSION}-win-x64.zip` : `node-${NODE_VERSION}-linux-x64.tar.xz`;
const base = `https://nodejs.org/dist/${NODE_VERSION}/`;
const get = (url, to) => { if (!fs.existsSync(to)) execFileSync('curl', ['-sSfL', '--max-time', '300', '-o', to, url]); };
get(base + 'SHASUMS256.txt', path.join(cache, `SHASUMS256-${NODE_VERSION}.txt`));
get(base + file, path.join(cache, file));
const want = fs.readFileSync(path.join(cache, `SHASUMS256-${NODE_VERSION}.txt`), 'utf8').split('\n').find(l => l.endsWith('  ' + file))?.split(' ')[0];
const have = createHash('sha256').update(fs.readFileSync(path.join(cache, file))).digest('hex');
if (!want || want !== have) throw new Error(`checksum mismatch for ${file}`);
const unpack = path.join(cache, file.replace(/\.(zip|tar\.xz)$/, ''));
if (!fs.existsSync(unpack)) platform === 'win' ? execFileSync('unzip', ['-q', path.join(cache, file), '-d', cache]) : execFileSync('tar', ['-xJf', path.join(cache, file), '-C', cache]);

// 2. the simulator closure: static relative imports from the modules the bridge loads
const ENTRY = ['src/tactical/proto/session-vau.js', 'src/tactical/maps/vau-field.js', 'src/tactical/data.js', 'src/i18n/catalogs/en/tactical.js'];
const seen = new Set();
const walk = rel => {
  if (seen.has(rel)) return; seen.add(rel);
  const src = fs.readFileSync(path.join(simRoot, rel), 'utf8');
  for (const m of src.matchAll(/(?:import|export)[^'"]*?from\s*['"]([^'"]+)['"]|import\(\s*['"]([^'"]+)['"]\s*\)/g)) {
    const spec = m[1] ?? m[2];
    if (!spec.startsWith('.')) throw new Error(`${rel} imports a package (${spec}); the bridge closure must stay dependency-free`);
    walk(path.posix.normalize(path.posix.join(path.posix.dirname(rel), spec)));
  }
};
ENTRY.forEach(walk);

// 3. assemble
fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(path.join(out, 'sim', 'bridge'), { recursive: true });
const exe = path.basename(godot); fs.copyFileSync(godot, path.join(out, exe)); fs.chmodSync(path.join(out, exe), 0o755);
const nodeBin = platform === 'win' ? path.join(unpack, 'node.exe') : path.join(unpack, 'bin', 'node');
fs.copyFileSync(nodeBin, path.join(out, 'sim', platform === 'win' ? 'node.exe' : 'node')); fs.chmodSync(path.join(out, 'sim', platform === 'win' ? 'node.exe' : 'node'), 0o755);
fs.copyFileSync(path.join(unpack, 'LICENSE'), path.join(out, 'sim', 'NODE-LICENSE.txt'));
fs.copyFileSync(path.join(PROJ, 'bridge', 'server.mjs'), path.join(out, 'sim', 'bridge', 'server.mjs'));
for (const rel of seen) { fs.mkdirSync(path.join(out, 'sim', path.dirname(rel)), { recursive: true }); fs.copyFileSync(path.join(simRoot, rel), path.join(out, 'sim', rel)); }
fs.writeFileSync(path.join(out, 'sim', 'package.json'), JSON.stringify({ type: 'module', private: true }) + '\n');
let rev = 'unknown'; try { rev = execFileSync('git', ['-C', simRoot, 'rev-parse', '--short', 'HEAD']).toString().trim(); } catch {}
fs.writeFileSync(path.join(out, 'sim', 'VERSION.txt'), `simulator ${rev} from ${path.basename(simRoot)}; node ${NODE_VERSION}; ${seen.size} modules\n`);
// 4. launchers and readme
// The benchmark runs: [label, engine flags, user args]. Same deterministic battle and segments each time (docs/godot/adoption-gate.md
// §12); vsync off measures capacity, the one vsync-on run measures what a player sees on a 60 Hz screen.
const PERF_RUNS = [
  ['compat-low', '', 'q=low'], ['compat-medium', '', 'q=medium'], ['compat-high', '', 'q=high'], ['compat-medium-vsync', '', 'q=medium vsync=1'],
  ['fplus-low', '--rendering-method forward_plus', 'q=low'], ['fplus-medium', '--rendering-method forward_plus', 'q=medium'], ['fplus-high', '--rendering-method forward_plus', 'q=high'],
];
if (platform === 'win') {
  fs.writeFileSync(path.join(out, 'JOGAR - Play the battle.bat'), `@echo off\r\nstart "" "%~dp0${exe}" --maximized\r\n`);
  fs.writeFileSync(path.join(out, 'JOGAR - Play (Forward+ renderer).bat'), `@echo off\r\nstart "" "%~dp0${exe}" --maximized --rendering-method forward_plus\r\n`);
  fs.writeFileSync(path.join(out, 'run-benchmark.bat'), ['@echo off', 'cd /d "%~dp0"', ...['faithful', 'presentation'].map(v => `"${exe}" --resolution 1920x1080 -- bench=1 shots=benchmark variant=${v} quit=1`), 'echo Results: %~dp0benchmark', 'pause', ''].join('\r\n'));
  // the live battle, scripted, once per graphics preset (adoption gate): frame times, GDScript and bridge costs per segment
  fs.writeFileSync(path.join(out, 'BENCHMARK - Desempenho (12 min).bat'), ['@echo off', 'cd /d "%~dp0"', 'echo Sentinel benchmark: 7 runs of the same scripted battle, about 12 minutes. Do not touch the mouse or keyboard.',
    ...PERF_RUNS.map(([label, flags, user]) => `"${exe}" --fullscreen --resolution 1920x1080 ${flags} -- perfrun=benchmark label=${label} ${user}`),
    'echo.', 'echo Done. Send the files in %~dp0benchmark (perf-*.json).', 'pause', ''].join('\r\n'));
} else {
  fs.writeFileSync(path.join(out, 'play.sh'), `#!/bin/sh\ncd "$(dirname "$0")" && exec ./${exe} --maximized "$@"\n`, { mode: 0o755 });
  fs.writeFileSync(path.join(out, 'run-benchmark.sh'), `#!/bin/sh\ncd "$(dirname "$0")"\nfor v in faithful presentation; do ./${exe} --resolution 1920x1080 -- bench=1 shots=benchmark variant=$v quit=1; done\necho "Results: $(pwd)/benchmark"\n`, { mode: 0o755 });
  fs.writeFileSync(path.join(out, 'run-perf.sh'), ['#!/bin/sh', 'cd "$(dirname "$0")"', ...PERF_RUNS.map(([label, flags, user]) => `./${exe} --fullscreen --resolution 1920x1080 ${flags} -- perfrun=benchmark label=${label} ${user}`), 'echo "Results: $(pwd)/benchmark/perf-*.json"', ''].join('\n'), { mode: 0o755 });
}
fs.writeFileSync(path.join(out, 'README.txt'), [
  'Sentinel - Godot interactive feasibility gate "O Vau" (experiment/godot-vau-live). Test build, not the game.',
  'The battle is simulated by the existing JavaScript simulator (sim/, run with the bundled Node.js); Godot only renders it.',
  '', `PLAY: ${platform === 'win' ? '"JOGAR - Play the battle.bat" (or "JOGAR - Play (Forward+ renderer).bat" to try the Vulkan/D3D12 renderer)' : './play.sh  (./play.sh --rendering-method forward_plus for the Forward+ renderer)'}`,
  `BENCHMARK: ${platform === 'win' ? '"BENCHMARK - Desempenho (12 min).bat"' : './run-perf.sh'} -> benchmark/perf-*.json. Same scripted battle 7 times: Compatibility low/medium/high and medium with vsync,`,
  '  Forward+ low/medium/high; 1920x1080 fullscreen; do not touch mouse or keyboard while it runs. (docs/godot/adoption-gate.md section 12)',
  `Engine comparison with Three.js (replay, 5 cameras): ${platform === 'win' ? 'run-benchmark.bat' : './run-benchmark.sh'} (docs/godot/vau-live.md section 6)`,
  '', 'Enter start | Space ambush signal | left click / Shift / drag box: select bands | right click: move (hidden bands sneak) or attack a visible Roman',
  'Shift+right click: fall back to a point | H hold | R leave the field | P pause | 1/2/3 speed | right drag pan | middle drag rotate | wheel zoom | F5 restart | F1 help',
  'F2 graphics quality (low / medium / high) | F3 performance overlay (frame times, render CPU/GPU, GDScript per subsystem, bridge and Node costs)',
  'Command line (after --): q=low|medium|high  perf=1 (overlay on)  perflog=perf.csv (one line per second)',
  '', 'Renderer: Godot 4.7.2 Compatibility (OpenGL 3.3). Unsigned build: Windows SmartScreen may warn. Node.js is MIT licensed (sim/NODE-LICENSE.txt).', ''].join(platform === 'win' ? '\r\n' : '\n'));
console.log(JSON.stringify({ out, node: NODE_VERSION, modules: seen.size, simRev: rev }));
