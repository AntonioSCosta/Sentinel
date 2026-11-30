// Capturas comparáveis do Vau: as mesmas câmaras e a mesma batalha (semente 1, passo de imagem fixo) para o antes e o depois de uma
// alteração visual, e uma tira de imagens de uma formação romana a marchar e de um grupo lusitano a mudar de direção.
// Uso: node tools/capture-vau-views.mjs <pasta-de-saída> [etiqueta]   (gera <etiqueta>-*.jpg e <etiqueta>-tira-*.jpg)
import fs from 'node:fs';
import path from 'node:path';
import { startBrowser } from './e2e-lib.mjs';

const [out, tag = 'antes'] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const { url, browser, close } = await startBrowser({ entry: 'tactical-proto.html' });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
const errors = [];
page.on('pageerror', e => errors.push(String(e)));
await page.goto(`${url.replace('index.html?manual=1', 'tactical-proto.html')}?map=vau&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1500);
const shot = name => page.screenshot({ path: path.join(out, `${tag}-${name}.jpg`), type: 'jpeg', quality: 86, timeout: 240000 });
const cam = c => page.evaluate(c => { const v = window.__proto.view; if (v.setCamera) v.setCamera(c); else Object.assign(v.camera, c); }, c);
const settle = async (frames = 8) => { for (let i = 0; i < frames; i++) await page.evaluate(() => new Promise(r => requestAnimationFrame(r))); };

// 1. preparação (as mesmas câmaras)
await cam({ tx: 90, ty: 90, dist: 225, yaw: 0.4, pitch: 1.0 }); await settle(); await shot('prep-distante');
await page.click('#start');
await page.evaluate(() => { window.__proto.run(58); window.__proto.ui.paused = true; });
// 2. a coluna a aproximar-se: distante, intermédia e próxima
await cam({ tx: 120, ty: 92, dist: 225, yaw: 0.4, pitch: 1.0 }); await settle(); await shot('distante');
await cam({ tx: 82, ty: 94, dist: 100, yaw: 0.4, pitch: 0.8 }); await settle(); await shot('intermedia');
const focus = await page.evaluate(() => { const p = window.__proto, s = p.ui.session, b = s.battle, vis = s.visibleIds(); const id = ['vanguarda', 'hastados', 'exploradores'].find(i => vis.includes(i)) ?? vis[0]; const g = b.groups.find(x => x.id === id); return { id, x: g.x, y: g.y }; });
await cam({ tx: focus.x, ty: focus.y, dist: 16, yaw: 1.4, pitch: 0.4 }); await settle(); await shot('proxima');
await cam({ tx: 66, ty: 112, dist: 22, yaw: 0.8, pitch: 0.5 }); await settle(); await shot('proxima-bando');
// 3. tira de formação: a coluna a marchar (passo fixo de 0,1 s por imagem) e um grupo lusitano a virar
await page.evaluate(() => { const p = window.__proto; p.ui.paused = false; p.ui.fixedDt = 0.1; });
const strip = async (name, follow, frames, every) => {
  for (let i = 0; i < frames; i++) {
    const f = await page.evaluate(follow => { const g = window.__proto.ui.session.battle.groups.find(x => x.id === follow); return { x: g.x, y: g.y }; }, follow);
    await cam({ tx: f.x, ty: f.y, dist: 15, yaw: 1.0, pitch: 0.45 });
    await settle(2); await shot(`tira-${name}-${i}`);
    await settle(every);
  }
};
await strip('romanos', await page.evaluate(() => { const vis = window.__proto.ui.session.visibleIds(); return ['vanguarda', 'hastados', 'velites'].find(i => vis.includes(i)) ?? vis[0]; }), 6, 4);
await page.evaluate(() => { const p = window.__proto, g = p.ui.session.battle.groups.find(x => x.id === 'ursos'); p.order('ursos', { type: 'mover', pace: 'furtivo', path: [{ x: g.x + 8, y: g.y - 12 }] }); });
await strip('lusitanos', 'ursos', 6, 4);
console.log('erros', errors.length, errors.slice(0, 3).join(' | '));
await close();
