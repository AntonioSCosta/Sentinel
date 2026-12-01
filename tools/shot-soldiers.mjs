// Captures of the two soldiers of Etapa 0, from the isolated demo (soldados-v2.html) and from the game itself.
//   CHROME_PATH=... node tools/shot-soldiers.mjs <out dir>
// Same camera, same light, same pose and the same distance for the previous kit and the V2 kit: the game shots run
// with ?kit=0 (procedural) and with the authored kit, nothing else changes. This is software WebGL (SwiftShader) on
// a cloud machine: colours and silhouettes are representative, frame times are not a GPU measurement.
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(process.env.PUPPETEER_DIR ? process.env.PUPPETEER_DIR + '/' : '/tmp/npm-tools/');
const puppeteer = require('puppeteer-core');
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = process.argv[2] || '/tmp/soldier-shots';
fs.mkdirSync(OUT, { recursive: true });
const CHROME = process.env.CHROME_PATH || '/tmp/chrome/chrome/linux-131.0.6778.204/chrome-linux64/chrome';
const MIME = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.html': 'text/html', '.png': 'image/png', '.jpg': 'image/jpeg', '.bin': 'model/gltf-binary', '.wasm': 'application/wasm', '.json': 'application/json', '.glb': 'model/gltf-binary' };

const server = http.createServer((req, res) => {
  const p = path.join(ROOT, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404).end(); return; }
  res.writeHead(200, { 'content-type': MIME[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});
await new Promise(r => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

const browser = await puppeteer.launch({
  executablePath: CHROME, headless: 'new',
  args: ['--no-sandbox', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--window-size=1280,720'],
});
const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 720 });
const errors = [];
page.on('pageerror', e => errors.push(String(e)));
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });

const views = ['front', 'profile', 'back', 'march', 'combat', 'attack', 'far'];
for (const view of views) {
  await page.goto(`${base}/soldados-v2.html?view=${view}&side=both`, { waitUntil: 'load' });
  await page.waitForFunction('window.__ready === true', { timeout: 60000 });
  await new Promise(r => setTimeout(r, 700));
  await page.screenshot({ path: path.join(OUT, `v2-${view}.png`) });
  console.log('v2', view);
}

// the same two soldiers inside the game: the authored kit and, with ?kit=0, the procedural kit it replaces
for (const kit of ['1', '0']) {
  await page.goto(`${base}/index.html?manual=1&scene=emboscada&kit=${kit}&quality=high`, { waitUntil: 'load' });
  await page.waitForFunction('!!window.__game', { timeout: 90000 });
  await page.evaluate(async () => {
    const G = window.__game;
    G.start(1);
    for (let i = 0; i < 90; i++) G.step(1 / 60);
    // stand the player beside a legionary and an ally, and look at them
    const rom = G.enemies.find(e => e.kind === 'legio' && !e.dead);
    const lus = G.allies.find(a => !a.dead) || null;
    if (rom) { G.P.pos.set(rom.pos.x + 1.9, G.heightAt(rom.pos.x + 1.9, rom.pos.z + 1.4), rom.pos.z + 1.4); G.P.yaw = Math.PI; }
    for (let i = 0; i < 12; i++) G.step(1 / 60);
    const c = rom || lus;
    if (c) {
      const t = c.pos;
      G.camera.position.set(t.x + 2.2, t.y + 1.55, t.z + 2.6);
      G.camera.lookAt(t.x, t.y + 1.2, t.z);
    }
    G.render();
  });
  await new Promise(r => setTimeout(r, 400));
  await page.screenshot({ path: path.join(OUT, kit === '1' ? 'game-v2.png' : 'game-v1.png') });
  console.log('game', kit === '1' ? 'V2' : 'V1');
}

// 46 soldiers in the real page: step cost with and without the authored kit (browser CPU, software WebGL)
const bench = await page.evaluate(async () => {
  const G = window.__game, frames = 240;
  const run = on => {
    G.setKit(on);
    G.start(1);
    for (let i = 0; i < 30; i++) G.step(1 / 60);
    const t0 = performance.now();
    for (let i = 0; i < frames; i++) G.step(1 / 60);
    return (performance.now() - t0) / frames;
  };
  const off = run(false), on = run(true);
  const list = [...G.enemies, ...G.allies].filter(e => e.m && e.m.root).slice(0, 46);
  const tris = o => { let n = 0; o.traverse(x => { if (x.isMesh && x.geometry) n += (x.geometry.index ? x.geometry.index.count : x.geometry.attributes.position.count) / 3; }); return n; };
  const meshes = o => { let n = 0; o.traverse(x => { if (x.isMesh) n++; }); return n; };
  return {
    off, on, n: list.length,
    trisOff: list.reduce((s, e) => s + tris(e.m.root), 0) / list.length,
    trisOn: list.reduce((s, e) => s + tris(e.m.root), 0) / list.length,
    meshesOn: list.reduce((s, e) => s + meshes(e.m.root), 0) / list.length,
  };
});
console.log('bench', JSON.stringify(bench));
fs.writeFileSync(path.join(OUT, 'bench.json'), JSON.stringify(bench, null, 2));
console.log('errors', errors.length ? errors.slice(0, 5) : 'none');
await browser.close();
server.close();
