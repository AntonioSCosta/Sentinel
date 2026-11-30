// Headless runner for three-bench.html (smoke test or CI). On real hardware open the page in Chrome instead
// (docs/godot/vau-live.md). Usage: node experiments/godot-vau/bench/run-three-bench.mjs [frames] [out.json]
import fs from 'node:fs';
import { startBrowser } from '../../../tools/e2e-lib.mjs';
const frames = Number(process.argv[2] || 60), outFile = process.argv[3];
const { url, browser, close } = await startBrowser({ entry: 'experiments/godot-vau/bench/three-bench.html' });
const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1, acceptDownloads: true });
await page.goto(url.replace('index.html?manual=1', `experiments/godot-vau/bench/three-bench.html?frames=${frames}&warm=10`));
await page.waitForFunction(() => !!window.__benchResult, null, { timeout: 1800000, polling: 2000 });
const r = await page.evaluate(() => window.__benchResult);
if (outFile) fs.writeFileSync(outFile, JSON.stringify(r, null, 1));
for (const [k, v] of Object.entries(r.results)) console.log(k, `avg ${v.avg_fps.toFixed(2)} fps`, `p95 ${v.frame_ms.p95.toFixed(0)} ms`, `calls ${v.calls}`);
await close();
