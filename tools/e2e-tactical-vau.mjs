// E2E de «O Vau» (tactical-proto.html?map=vau) em Chrome real: preparação com sete grupos, a visão decidida pela simulação (nada
// de romanos por rodar ou aproximar a câmara), pausa sem pose em T, deslocação furtiva com o botão direito, sinal e combate,
// resultado em EN e PT, «mesma batalha» e a patrulha M1.2 intacta sem parâmetro. Capturas em production/qa/evidence/guerrilla-g15a/.
// Uso: node tools/e2e-tactical-vau.mjs
import fs from 'node:fs';
import path from 'node:path';
import { startE2E, ROOT } from './e2e-lib.mjs';

const OUT = path.join(ROOT, 'production/qa/evidence/guerrilla-g15a');
fs.mkdirSync(OUT, { recursive: true });
const { url, browser, check, finish } = await startE2E();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const errors = [];
page.on('console', m => { if (m.type() === 'error' || (m.type() === 'warning' && !/GL Driver|GPU stall/.test(m.text()))) errors.push(m.text()); });
page.on('pageerror', e => errors.push(String(e)));
const shot = name => page.screenshot({ path: path.join(OUT, `${name}.jpg`), type: 'jpeg', quality: 82, timeout: 240000 });
const proto = url.replace('index.html?manual=1', 'tactical-proto.html');
const state = () => page.evaluate(() => { const p = window.__proto, s = p.ui.session; return { t: s?.battle.t ?? 0, visible: s?.visibleIds() ?? [], shown: Object.keys(p.view.visibleMen()), tpose: p.view.poseStats() }; });
const BAND = ['lobos', 'javalis', 'corvos', 'ursos', 'linces', 'fundeiros', 'aguias'];
const run = sec => page.evaluate(sec => window.__proto.run(sec), sec);

await page.goto(`${proto}?map=vau&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1500);
check('?map=vau abre O Vau', await page.textContent('h1') === 'The Ford' && await page.evaluate(() => window.__proto.vau === true));
check('a preparação tem sete grupos e as teclas 1–7', (await page.$$('#cards .card')).length === 7);
check('na preparação não há nenhum romano à vista', (await state()).shown.every(id => BAND.includes(id)));
await shot('01-preparacao');

// colocação: não se pode pôr um grupo na estrada
const road = await page.evaluate(() => { const f = window.__proto.field, p = f.roadAt(120); window.__proto.place('lobos', p.x, p.y); return window.__proto.ui.placement.find(g => g.id === 'lobos'); });
check('a colocação recusa a estrada (o grupo vai para o ponto válido mais perto)', await page.evaluate(r => window.__proto.field.canPlace(r.x, r.y), road));
await page.click('#reset');
await page.evaluate(() => { const p = window.__proto; for (const g of p.field.defaultBand()) p.place(g.id, g.x, g.y); });
await page.keyboard.press('Digit7');
check('a tecla 7 escolhe o sétimo grupo', await page.evaluate(() => window.__proto.ui.selected === 'aguias'));
await page.keyboard.press('Tab');
check('Tab passa ao grupo seguinte', await page.evaluate(() => window.__proto.ui.selected === 'lobos'));
await page.click('#start');
check('a batalha começa em espera', await page.evaluate(() => window.__proto.ui.phase === 'waiting'));

// visão: durante a aproximação só se mostra o que a simulação deixa ver, aconteça o que acontecer à câmara
let leaks = 0, samples = 0;
const cams = [{ dist: 240, yaw: 0, pitch: 1.4 }, { dist: 9, yaw: 2.2, pitch: 0.3 }, { dist: 120, yaw: 4, pitch: 0.6 }, { dist: 60, yaw: 1, pitch: 0.9 }];
for (let i = 0; i < 12; i++) {
  await run(6);
  await page.evaluate(c => Object.assign(window.__proto.view.camera, c), cams[i % cams.length]);
  await page.waitForTimeout(350);
  const s = await state(); samples++;
  if (s.shown.some(id => !s.visible.includes(id) && !BAND.includes(id))) leaks++;
}
check('a câmara (zoom, rotação, inclinação) nunca mostra romanos que o bando não vê', leaks === 0, `${samples} amostras`);
await page.evaluate(() => Object.assign(window.__proto.view.camera, { dist: 118, yaw: 0.4, pitch: 0.82, tx: 86, ty: 91 }));
await page.waitForTimeout(600);
await shot('02-aproximacao');

// pausa: a pose fica, ninguém volta à pose em T
await page.keyboard.press('KeyP');
const before = await page.evaluate(() => window.__proto.view.poseStats());
await page.waitForTimeout(700);
const after = await state();
check('em pausa não há ninguém na pose em T', after.tpose.tpose === 0 && after.tpose.total > 0, JSON.stringify(after.tpose));
await shot('03-pausa');
await page.keyboard.press('KeyP');
check('sem a pausa a simulação continua', await page.evaluate(() => !window.__proto.ui.paused));

// deslocação furtiva com o botão direito (antes do sinal)
await page.evaluate(() => { const p = window.__proto, g = p.ui.session.battle.groups.find(x => x.id === 'ursos'); p.ui.selected = 'ursos'; const spot = p.field.coverSpot(g.x + 6, g.y - 5, 0.9); Object.assign(p.view.camera, { tx: spot.x, ty: spot.y, dist: 60, yaw: 0.3, pitch: 0.9 }); });
await page.waitForTimeout(500);
const target = await page.evaluate(() => { const p = window.__proto, g = p.ui.session.battle.groups.find(x => x.id === 'ursos'), f = p.field, spot = f.coverSpot(g.x + 6, g.y - 5, 0.9); const s = p.view.project(spot.x, spot.y, 0.5); return { sx: s.x, sy: s.y, hidden: g.hidden }; });
await page.mouse.click(target.sx, target.sy, { button: 'right' });
const ord = await page.evaluate(() => window.__proto.ui.session.battle.groups.find(x => x.id === 'ursos').order);
check('botão direito antes do sinal: um grupo escondido desloca-se em silêncio', ord.type === 'mover' && ord.pace === 'furtivo' && target.hidden, JSON.stringify(ord));
await shot('04-furtivo');

// sinal e combate contra o que se vê
await page.evaluate(() => { const p = window.__proto; let n = 0; while (!p.ui.session.visibleIds().includes('vanguarda') && n++ < 2500) p.run(0.1); });
check('a vanguarda aparece quando chega ao alcance e à vista do bando', await page.evaluate(() => window.__proto.ui.session.visibleIds().includes('vanguarda')));
await page.keyboard.press('Space');
check('o sinal pela tecla Espaço', await page.evaluate(() => window.__proto.ui.session.battle.signals.includes('lusitanos')));
const foe = await page.evaluate(() => { const g = window.__proto.ui.session.battle.groups.find(x => x.id === 'vanguarda'), s = window.__proto.view.project(g.x, g.y, 1); window.__proto.ui.selected = 'lobos'; return { sx: s.x, sy: s.y, visible: s.visible }; });
await page.evaluate(() => { const c = window.__proto.view.camera, g = window.__proto.ui.session.battle.groups.find(x => x.id === 'vanguarda'); Object.assign(c, { tx: g.x, ty: g.y, dist: 50, yaw: 0.6, pitch: 0.7 }); });
await page.waitForTimeout(700);
const foe2 = await page.evaluate(() => { const g = window.__proto.ui.session.battle.groups.find(x => x.id === 'vanguarda'), s = window.__proto.view.project(g.x, g.y, 1); return { sx: s.x, sy: s.y }; });
await page.mouse.click(foe2.sx, foe2.sy, { button: 'right' });
check('botão direito num romano visível: atacar', await page.evaluate(() => { const o = window.__proto.ui.session.battle.groups.find(x => x.id === 'lobos').order; return o.type === 'atacar' && o.target === 'vanguarda'; }));
void foe;
await page.evaluate(() => { const p = window.__proto; for (const id of ['javalis', 'corvos', 'ursos', 'linces', 'fundeiros', 'aguias']) p.order(id, { type: 'atacar', target: 'vanguarda' }); });
await run(14); await page.waitForTimeout(800);
await shot('05-combate');
const mid = await state();
check('no combate só há figuras do que o bando vê', mid.shown.every(id => mid.visible.includes(id) || BAND.includes(id)));
check('no combate ninguém fica na pose em T', mid.tpose.tpose === 0, JSON.stringify(mid.tpose));
await run(700);
await page.waitForSelector('#result:not([hidden])', { timeout: 20000 });
check('a batalha acaba e mostra o resultado', ['Victory', 'Defeat', 'Withdrawal', 'The column got away', 'Time ran out'].includes(await page.textContent('#r-title')), await page.textContent('#r-title'));
check('o resultado explica porquê', (await page.$$eval('#r-why li', e => e.length)) >= 2);
await shot('06-resultado');
await page.evaluate(() => window.__proto.i18n.setLocale('pt-PT'));
await page.waitForTimeout(300);
check('português de Portugal', await page.textContent('h1') === 'O Vau' && (await page.textContent('#cards')).includes('Lobos'));
await shot('07-resultado-pt');
await page.evaluate(() => window.__proto.i18n.setLocale('en'));
await page.click('#same');
check('«Mesma batalha, novo plano» volta à preparação com a mesma semente', await page.isVisible('#prep') && await page.evaluate(() => window.__proto.ui.seed === 1));
await page.fill('#seed-in', '4'); await page.press('#seed-in', 'Enter'); await page.locator('#seed-in').blur();
check('escolher o número da batalha muda a semente', await page.evaluate(() => window.__proto.ui.seed === 4));
check('sem erros na consola (Vau)', errors.length === 0, errors.slice(0, 3).join(' | '));

await page.goto(proto);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 60000 });
await page.waitForTimeout(600);
check('sem parâmetro continua a patrulha M1.2', await page.textContent('h1') === 'The Ambush' && await page.evaluate(() => window.__proto.vau === false && window.__proto.op === 'patrulha'));
check('sem erros na consola', errors.length === 0, errors.slice(0, 3).join(' | '));
await finish();
