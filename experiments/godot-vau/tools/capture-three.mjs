// Captures the CURRENT Three.js Vau at the same battle times and cameras as the Godot prototype (data/vau.json "shots"),
// replaying the same scripted band policy as tools/export-vau.mjs, with the HUD hidden and the 13 % view offset removed so
// both engines show the same frame. Also measures frame time, draw calls, triangles and JS heap per shot.
// Usage: node tools/capture-three.mjs <out-dir> [--bench]
import fs from 'node:fs';
import path from 'node:path';
import { execSync } from 'node:child_process';
import { startBrowser } from '../../../tools/e2e-lib.mjs';

const OUT = process.argv[2]; const bench = process.argv.includes('--bench');
fs.mkdirSync(OUT, { recursive: true });
const shots = JSON.parse(fs.readFileSync(new URL('../data/vau.json', import.meta.url))).shots;
const { url, browser, close } = await startBrowser({ entry: 'tactical-proto.html' });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
const errors = []; page.on('pageerror', e => errors.push(String(e)));
await page.goto(`${url.replace('index.html?manual=1', 'tactical-proto.html')}?map=vau&seed=1&q=media`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1500);
await page.click('#start');
await page.evaluate(() => { window.__proto.ui.paused = true; });   // the page's own frame loop must not advance the battle between steps
// the band policy of export-vau.mjs, step for step
await page.evaluate(() => {
  const p = window.__proto; let signalled = false, step = 0;
  window.__advance = target => {
    const s = p.ui.session, b = s.battle;
    while (b.t < target - 1e-6 && !b.over) {
      p.run(0.1); step++;
      const vis = s.visibleIds();
      if (!signalled && vis.includes('vanguarda')) { s.order({ type: 'sinal' }); signalled = true; }
      if (signalled && step % 20 === 0) for (const g of b.groups) if (g.side === 'lusitanos' && g.left === null && g.state === 'ativo') {
        const foes = b.groups.filter(o => o.side === 'romanos' && o.left === null && o.state === 'ativo' && vis.includes(o.id));
        const t = foes.sort((a, c) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(c.x - g.x, c.y - g.y))[0];
        if (t) s.order({ group: g.id, type: 'atacar', target: t.id });
      }
    }
    p.ui.paused = true;
    return b.t;
  };
});
const settle = async n => { for (let i = 0; i < n; i++) await page.evaluate(() => new Promise(r => requestAnimationFrame(r))); };
const results = {};
for (const s of shots) {
  const t = await page.evaluate(t => window.__advance(t), s.t);
  await page.evaluate(({ cam }) => {
    const v = window.__proto.view; v.threeCamera.clearViewOffset(); v.rig.view.shift = 0; Object.assign(v.camera, cam); v.rig.goal.dist = cam.dist;
    for (const e of document.body.querySelectorAll('*')) { if (e.id === 'view' || e.contains(document.getElementById('view')) || document.getElementById('view').contains(e) || e.tagName === 'SCRIPT') continue; e.style.visibility = 'hidden'; }
  }, s);
  await settle(8);
  await page.screenshot({ path: path.join(OUT, `three-${s.name}.png`), timeout: 240000 });
  const info = await page.evaluate(() => ({ ...window.__proto.view.info(), heapMB: performance.memory ? Math.round(performance.memory.usedJSHeapSize / 1e5) / 10 : null }));
  let ft = null;
  if (bench) {
    ft = await page.evaluate(async () => { const a = []; let last = performance.now(); for (let i = 0; i < 24; i++) { await new Promise(r => requestAnimationFrame(r)); const n = performance.now(); a.push(n - last); last = n; } a.sort((x, y) => x - y); return { mean: a.reduce((x, y) => x + y, 0) / a.length, p50: a[a.length >> 1], p95: a[Math.floor(a.length * 0.95)], max: a[a.length - 1] }; });
  }
  let rss = null; try { rss = Math.round(Number(execSync("ps -eo rss,comm | grep -iE 'chrom|headless_shell' | awk '{s+=$1} END {print s}'").toString().trim()) / 1024); } catch {}
  results[s.name] = { t, ...info, frame_ms: ft, browser_rss_mb: rss };
  console.log(s.name, JSON.stringify(results[s.name]));
}
fs.writeFileSync(path.join(OUT, 'three-measure.json'), JSON.stringify({ results, errors }, null, 1));
console.log('errors', errors.length);
await close();
