// E2E da câmara do Vau (G1.5a.1) em Chrome real: roda do rato com zoom ao cursor, arrastar o chão, teclas (também em pausa),
// limites, e que nada disto mostra romanos que o bando não vê. Uso: node tools/e2e-tactical-camera.mjs
import { startE2E } from './e2e-lib.mjs';

const { url, browser, check, finish } = await startE2E();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const errors = [];
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
page.on('pageerror', e => errors.push(String(e)));
const proto = url.replace('index.html?manual=1', 'tactical-proto.html');
await page.goto(`${proto}?map=vau&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1200);
const cam = () => page.evaluate(() => { const c = window.__proto.view.camera; return { tx: c.tx, ty: c.ty, dist: c.dist, pitch: c.pitch, yaw: c.yaw }; });
const under = (x, y) => page.evaluate(([x, y]) => window.__proto.view.pick(x, y), [x, y]);
await page.evaluate(() => Object.assign(window.__proto.view.camera, { tx: 100, ty: 90, dist: 120, yaw: 0.4, pitch: 0.8 }));
await page.waitForTimeout(400);

const tp = await page.evaluate(() => { const c = window.__proto.view.camera, p = window.__proto.view.project(c.tx, c.ty, 0.8); return p; });
check('o alvo da câmara fica na parte livre do ecrã, acima da barra de grupos', tp.y < 450 - 40 && tp.y > 250, `y ${tp.y.toFixed(0)} de 900`);
const at = { x: 1000, y: 320 };
const g0 = await under(at.x, at.y);
await page.mouse.move(at.x, at.y);
for (let i = 0; i < 5; i++) { await page.mouse.wheel(0, -120); await page.waitForTimeout(60); }
await page.waitForTimeout(700);
const c1 = await cam(), g1 = await under(at.x, at.y);
check('a roda aproxima', c1.dist < 80, `dist ${c1.dist.toFixed(1)}`);
check('o zoom vai para o cursor (o ponto sob o rato fica sob o rato)', Math.hypot(g1.x - g0.x, g1.y - g0.y) < 1.2, `${g0.x.toFixed(1)},${g0.y.toFixed(1)} → ${g1.x.toFixed(1)},${g1.y.toFixed(1)}`);
check('de perto a câmara fica mais rasante', c1.pitch < 0.8, `pitch ${c1.pitch.toFixed(2)}`);

for (let i = 0; i < 8; i++) { await page.mouse.wheel(0, 240); await page.waitForTimeout(40); }
await page.waitForTimeout(900);
const c2 = await cam();
check('a roda afasta, com limite máximo', c2.dist > c1.dist && c2.dist <= 240.001, `dist ${c2.dist.toFixed(1)}`);

// arrastar o chão com o botão esquerdo num sítio vazio
await page.evaluate(() => Object.assign(window.__proto.view.camera, { tx: 100, ty: 90, dist: 100 }));
await page.waitForTimeout(300);
const d0 = await under(700, 500);
await page.mouse.move(700, 500); await page.mouse.down(); await page.mouse.move(640, 470, { steps: 6 }); await page.mouse.up();
const d1 = await under(640, 470);
check('arrastar o chão: o ponto agarrado acompanha o cursor', Math.hypot(d1.x - d0.x, d1.y - d0.y) < 1.2, `${Math.hypot(d1.x - d0.x, d1.y - d0.y).toFixed(2)} m`);

// teclas, também em pausa: a câmara é independente da simulação
await page.keyboard.press('KeyP');
check('em pausa', await page.evaluate(() => window.__proto.ui.paused));
const p0 = await cam(); await page.keyboard.down('KeyW'); await page.waitForTimeout(500); await page.keyboard.up('KeyW'); await page.waitForTimeout(400);
const p1 = await cam();
check('com a simulação em pausa as teclas movem a câmara', Math.hypot(p1.tx - p0.tx, p1.ty - p0.ty) > 5, `${Math.hypot(p1.tx - p0.tx, p1.ty - p0.ty).toFixed(1)} m`);
const s0 = await cam(); await page.waitForTimeout(600); const s1 = await cam();
check('sem teclas a câmara fica quieta (sem deriva)', Math.hypot(s1.tx - s0.tx, s1.ty - s0.ty) < 0.01);
await page.keyboard.down('KeyQ'); await page.waitForTimeout(1200); await page.keyboard.up('KeyQ'); await page.waitForTimeout(500);   // Chrome sem GPU: poucas imagens por segundo
check('Q roda a câmara', Math.abs((await cam()).yaw - p1.yaw) > 0.1);
await page.keyboard.press('KeyP');

// limites: nunca sai muito do campo
await page.keyboard.down('KeyD'); await page.keyboard.down('ShiftLeft'); await page.waitForTimeout(3500); await page.keyboard.up('KeyD'); await page.keyboard.up('ShiftLeft');
const c3 = await cam();
check('o alvo da câmara fica dentro do campo (com margem)', c3.tx >= -20.001 && c3.tx <= 260.001 && c3.ty >= -20.001 && c3.ty <= 200.001, `${c3.tx.toFixed(0)},${c3.ty.toFixed(0)}`);

// a câmara não revela romanos escondidos
await page.click('#start');
await page.evaluate(() => window.__proto.run(8));
await page.mouse.move(700, 450);
const leak = await page.evaluate(async () => {
  const p = window.__proto; let leaks = 0;
  const BAND = ['lobos', 'javalis', 'corvos', 'ursos', 'linces', 'fundeiros', 'aguias'];
  for (const [d, y] of [[9, 0.3], [240, 1.4], [30, 0.5], [120, 0.8]]) {
    p.view.camera.dist = d; p.view.camera.pitch = y;
    p.view.zoomAt(-300, 700, 450); p.view.cameraUpdate(0.5); p.view.cameraUpdate(0.5);
    await new Promise(r => setTimeout(r, 250));
    const vis = p.ui.session.visibleIds();
    if (Object.keys(p.view.visibleMen()).some(id => !vis.includes(id) && !BAND.includes(id))) leaks++;
  }
  return leaks;
});
check('zoom, inclinação e distância nada revelam do que o bando não vê', leak === 0);
check('sem erros na consola', errors.length === 0, errors.slice(0, 3).join(' | '));
await finish();
