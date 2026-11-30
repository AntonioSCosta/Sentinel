// Smoke test of the Godot web export in the repo's Chromium (software WebGL): serves build/web, waits for the canvas,
// records console errors and a screenshot, and measures the browser's frame time for a few seconds.
// Usage: node experiments/godot-vau/tools/web-smoke.mjs [out.png]
import path from 'node:path';
import { startBrowser, ROOT } from '../../../tools/e2e-lib.mjs';
const out = process.argv[2] || '/tmp/web-smoke.png';
const { url, browser, close } = await startBrowser({ root: path.join(ROOT, 'experiments/godot-vau/build/web'), entry: 'index.html' });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const logs = []; page.on('console', m => logs.push(m.type() + ': ' + m.text().slice(0, 160))); page.on('pageerror', e => logs.push('pageerror ' + String(e).slice(0, 200)));
const t0 = Date.now();
await page.goto(url);
await page.waitForFunction(() => document.querySelector('canvas') && document.querySelector('canvas').width > 0, null, { timeout: 150000 });
const tCanvas = (Date.now() - t0) / 1000;
await page.waitForTimeout(30000);
const ft = await page.evaluate(async () => { const a = []; let last = performance.now(); for (let i = 0; i < 20; i++) { await new Promise(r => requestAnimationFrame(r)); const n = performance.now(); a.push(n - last); last = n; } a.sort((x, y) => x - y); return { mean: a.reduce((x, y) => x + y, 0) / a.length, p50: a[a.length >> 1], max: a[a.length - 1] }; });
await page.screenshot({ path: out });
console.log(JSON.stringify({ secondsToCanvas: tCanvas, frame_ms: ft, errors: logs.filter(l => l.startsWith('error') || l.startsWith('pageerror')).length }));
console.log(logs.filter(l => !l.startsWith('log')).slice(0, 8).join('\n'));
await close();
