// Triângulos e chamadas por imagem em «O Vau», nas mesmas três câmaras de tools/capture-vau-views.mjs (batalha 1, a 58 s), por qualidade.
// O tempo de imagem em Chromium sem GPU não é representativo: o que se compara entre revisões são os triângulos. Uso: node tools/measure-vau-views.mjs [baixa|media|alta ...]
import { startBrowser } from './e2e-lib.mjs';

const qs = process.argv.slice(2).length ? process.argv.slice(2) : ['media'];
const { url, browser, close } = await startBrowser({ entry: 'tactical-proto.html' });
const out = {};
for (const q of qs) {
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
  await page.goto(`${url.replace('index.html?manual=1', 'tactical-proto.html')}?map=vau&seed=1&q=${q}`);
  await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
  await page.waitForTimeout(1500);
  await page.click('#start');
  await page.evaluate(() => { window.__proto.run(58); window.__proto.ui.paused = true; });
  const views = { distante: { tx: 120, ty: 92, dist: 225, yaw: 0.4, pitch: 1.0 }, intermedia: { tx: 82, ty: 94, dist: 100, yaw: 0.4, pitch: 0.8 }, proxima: { tx: 66, ty: 112, dist: 22, yaw: 0.8, pitch: 0.5 } };
  out[q] = {};
  for (const [name, cam] of Object.entries(views)) {
    await page.evaluate(c => Object.assign(window.__proto.view.camera, c), cam);
    for (let i = 0; i < 6; i++) await page.evaluate(() => new Promise(r => requestAnimationFrame(r)));
    out[q][name] = await page.evaluate(() => window.__proto.view.info());
  }
  await page.close();
}
console.log(JSON.stringify(out, null, 1));
await close();
