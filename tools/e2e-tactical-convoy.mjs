// E2E da operação «A Coluna do Vau» (tactical-proto.html?op=comboio) em Chrome real: preparação com a composição do comboio,
// sinal, tomar um carro com o botão direito, queimar outro com X, retirar o bando com Shift+R, resultado por graus em EN e PT,
// «mesma batalha» e a patrulha M1.2 intacta sem parâmetro. Capturas em production/qa/evidence/guerrilla-g1/.
// Uso: node tools/e2e-tactical-convoy.mjs
import fs from 'node:fs';
import path from 'node:path';
import { startE2E, ROOT } from './e2e-lib.mjs';

const OUT = path.join(ROOT, 'production/qa/evidence/guerrilla-g1');
fs.mkdirSync(OUT, { recursive: true });
const { url, browser, check, finish } = await startE2E();
const page = await browser.newPage({ viewport: { width: 1440, height: 860 } });
const errors = [];
page.on('console', m => { if (m.type() === 'error' || (m.type() === 'warning' && !/GL Driver|GPU stall/.test(m.text()))) errors.push(m.text()); });
page.on('pageerror', e => errors.push(String(e)));
const shot = name => page.screenshot({ path: path.join(OUT, `${name}.jpg`), type: 'jpeg', quality: 82 });
const proto = url.replace('index.html?manual=1', 'tactical-proto.html');
const lead = () => page.evaluate(() => Math.max(-99, ...window.__proto.carts().filter(c => c.state === 'romano').map(c => c.x)));
/** Clique (botão `button`) no ecrã por cima de um carro, com a partida em pausa para o carro não fugir ao ponteiro. */
async function clickCart(id, button) {
  const at = await page.evaluate(id => {
    const p = window.__proto, c = p.carts().find(x => x.id === id), s = p.view.project(c.x, c.y, 0.6), r = document.getElementById('view').getBoundingClientRect();
    return { x: r.left + s.x, y: r.top + s.y };
  }, id);
  await page.mouse.click(at.x, at.y, { button });
}

await page.goto(`${proto}?op=comboio&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 60000 });
await page.waitForTimeout(1200);
check('?op=comboio abre a operação do comboio', await page.textContent('h1') === 'The Ford Column' && await page.evaluate(() => window.__proto.op === 'comboio'));
check('?seed=1 fixa a batalha', await page.evaluate(() => window.__proto.ui.seed === 1));
const info = await page.textContent('#convoy');
check('a preparação mostra a escolta e os carros com a carga', /Escort:/.test(info) && /Cart 1 — (food|arms)/.test(info) && (info.match(/Cart \d/g) || []).length === 3, info);
await page.evaluate(() => { const p = window.__proto; p.place('lobos', 82, 35); p.place('javalis', 70, 73); p.place('corvos', 100, 79); p.place('fundeiros', 110, 42); });
await shot('01-preparation');

await page.click('#start');
check('os botões do comboio aparecem na partida', await page.isVisible('#burn') && await page.isVisible('#withdraw-all'));
await page.evaluate(() => { const p = window.__proto; p.order('lobos', { type: 'atacar', target: 'velites' }); p.order('fundeiros', { type: 'atacar', target: 'vanguarda' }); });
while (await lead() < 72) await page.evaluate(() => window.__proto.run(0.5));
await page.evaluate(() => Object.assign(window.__proto.view.camera, { dist: 70, tx: 70, ty: 56 }));
await page.waitForTimeout(900);
await shot('02-convoy-approaches');
await page.keyboard.press('Space');
check('o sinal pela tecla Espaço', await page.evaluate(() => window.__proto.ui.session.battle.signals.includes('lusitanos')));

await page.keyboard.press('KeyP');
await page.evaluate(() => { window.__proto.ui.selected = 'javalis'; });
const nearest = await page.evaluate(() => {
  const p = window.__proto, g = p.ui.session.battle.groups.find(x => x.id === 'javalis');
  return p.carts().filter(c => c.state === 'romano').sort((a, b) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(b.x - g.x, b.y - g.y))[0].id;
});
await clickCart(nearest, 'right');
check('botão direito num carro: tomar', await page.evaluate(id => { const g = window.__proto.ui.session.battle.groups.find(x => x.id === 'javalis'); return g.order.type === 'tomar' && g.order.cart === id; }, nearest), nearest);
await page.keyboard.press('Digit3');
await page.keyboard.press('KeyX');
const burning = await page.evaluate(() => window.__proto.ui.session.battle.groups.find(x => x.id === 'corvos').order);
check('X: o grupo selecionado vai queimar o carro mais perto', burning.type === 'queimar' && !!burning.cart, JSON.stringify(burning));
await page.keyboard.press('KeyP');

let taken = false;
for (let i = 0; i < 80 && !taken; i++) taken = await page.evaluate(() => { window.__proto.run(0.5); return window.__proto.carts().some(c => c.state === 'nosso' || c.state === 'queimado'); });
check('um carro foi tomado ou queimado', taken);
await page.evaluate(() => { const c = window.__proto.carts().find(x => x.state === 'nosso' || x.state === 'queimado'); Object.assign(window.__proto.view.camera, { dist: 48, tx: c.x, ty: c.y }); });
await page.waitForTimeout(1200);
const labels = await page.textContent('#labels');
check('as etiquetas dos carros dizem o estado', /Towed by|Burnt|Burning|Being taken|Abandoned/.test(labels), labels.slice(0, 160));
await shot('03-cart-taken');

await page.keyboard.press('Shift+KeyR');
check('Shift+R: retirar o bando', await page.evaluate(() => window.__proto.ui.session.stats.withdrewAt !== null));
check('com o bando a retirar, o botão fica desligado', await page.isDisabled('#withdraw-all'));
await page.evaluate(() => window.__proto.run(3));
await page.waitForTimeout(900);
await shot('04-withdrawal');
await page.evaluate(() => window.__proto.run(600));
await page.waitForSelector('#result:not([hidden])', { timeout: 15000 });
const raid = await page.evaluate(() => window.__proto.ui.session.report().data.raid);
const title = await page.textContent('#r-title');
check('o resultado mostra o grau do raide', ['Triumph', 'Plunder', 'Denied', 'Failure'].includes(title), `${title} ${JSON.stringify(raid)}`);
const stats = await page.textContent('#r-stats');
check('o resultado conta os carros e o espólio', /Carts/.test(stats) && /Loot/.test(stats) && /food/.test(stats), stats.slice(0, 120));
check('o «Porquê» fala dos carros e da retirada', /Cart \d|whole band/.test(await page.textContent('#r-why')));
await shot('05-result');
await page.evaluate(() => window.__proto.i18n.setLocale('pt-PT'));
await page.waitForTimeout(300);
check('resultado em português de Portugal', ['Triunfo', 'Saque', 'Negado', 'Fracasso'].includes(await page.textContent('#r-title')) && /Carros/.test(await page.textContent('#r-stats')) && await page.textContent('h1') === 'A Coluna do Vau');
await shot('06-result-pt');
await page.click('#same');
check('«Mesma batalha, novo plano» volta à preparação com a mesma semente', await page.isVisible('#prep') && await page.evaluate(() => window.__proto.ui.seed === 1));
await page.evaluate(() => window.__proto.i18n.setLocale('en'));
await page.fill('#seed-in', '5'); await page.press('#seed-in', 'Enter'); await page.locator('#seed-in').blur();
check('o número da batalha escolhe a semente na preparação', await page.evaluate(() => window.__proto.ui.seed === 5) && ((await page.textContent('#convoy')).match(/Cart \d/g) || []).length === 2);
await page.click('#seed-new');
check('«Nova batalha» passa à semente seguinte', await page.evaluate(() => window.__proto.ui.seed === 6) && await page.inputValue('#seed-in') === '6');
await page.click('#start');
await page.evaluate(() => window.__proto.run(20));
check('«Recomeçar» aparece durante a partida', await page.isVisible('#restart'));
await page.click('#restart');
check('«Recomeçar» volta à preparação com a mesma semente e as mesmas posições', await page.isVisible('#prep') && await page.evaluate(() => window.__proto.ui.seed === 6 && window.__proto.ui.placement.find(p => p.id === 'lobos').x === 82));
check('sem erros na consola (comboio)', errors.length === 0, errors.slice(0, 3).join(' | '));

await page.goto(proto);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 60000 });
await page.waitForTimeout(600);
check('sem parâmetro continua a patrulha M1.2', await page.textContent('h1') === 'The Ambush' && await page.isHidden('#convoy') && await page.evaluate(() => window.__proto.op === 'patrulha' && window.__proto.carts().length === 0));
await page.click('#start');
check('na patrulha não há botões do comboio', await page.isHidden('#burn') && await page.isHidden('#withdraw-all') && await page.isHidden('#restart') && await page.isHidden('#seed-row'));
check('sem erros na consola', errors.length === 0, errors.slice(0, 3).join(' | '));
await finish();
