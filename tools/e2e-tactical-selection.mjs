// E2E da seleção de vários grupos no Vau (G1.5a.1): Shift + clique, Shift + arrastar (caixa), mover em conjunto com a disposição
// mantida, comandos de teclado para todos e o clique simples a voltar a um só grupo. Uso: node tools/e2e-tactical-selection.mjs
import { startE2E } from './e2e-lib.mjs';

const { url, browser, check, finish } = await startE2E();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const errors = [];
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
page.on('pageerror', e => errors.push(String(e)));
await page.goto(`${url.replace('index.html?manual=1', 'tactical-proto.html')}?map=vau&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1000);
await page.click('#start');
const sel = () => page.evaluate(() => window.__proto.selectedIds());
const scr = id => page.evaluate(id => { const p = window.__proto, g = p.ui.session.battle.groups.find(x => x.id === id), s = p.view.project(g.x, g.y, 1); return { x: s.x, y: s.y }; }, id);
const orders = () => page.evaluate(() => Object.fromEntries(window.__proto.ui.session.battle.groups.filter(g => g.side === 'lusitanos').map(g => [g.id, g.order])));
// câmara sobre o grupo de quatro (javalis, corvos, ursos, linces), de cima, tudo na parte livre do ecrã
const CL = ['javalis', 'corvos', 'ursos', 'linces'];
await page.evaluate(() => Object.assign(window.__proto.view.camera, { tx: 76, ty: 122, dist: 80, yaw: 0.2, pitch: 1.2 }));
await page.waitForTimeout(500);

await page.mouse.click(...Object.values(await scr('javalis')));
check('clique simples escolhe um só grupo', JSON.stringify(await sel()) === '["javalis"]', JSON.stringify(await sel()));
await page.keyboard.down('Shift');
await page.mouse.click(...Object.values(await scr('corvos')));
await page.mouse.click(...Object.values(await scr('ursos')));
await page.keyboard.up('Shift');
check('Shift + clique acrescenta grupos', (await sel()).length === 3 && (await sel())[0] === 'ursos', JSON.stringify(await sel()));
await page.keyboard.down('Shift');
await page.mouse.click(...Object.values(await scr('corvos')));
await page.keyboard.up('Shift');
check('Shift + clique num grupo escolhido tira-o da seleção', JSON.stringify((await sel()).sort()) === '["javalis","ursos"]', JSON.stringify(await sel()));
check('os cartões mostram a seleção', await page.$$eval('#cards .card.sel', e => e.length) === 2);

await page.mouse.click(...Object.values(await scr('linces')));
check('clique simples desfaz a seleção múltipla', JSON.stringify(await sel()) === '["linces"]', JSON.stringify(await sel()));

// caixa: Shift + arrastar sobre os quatro grupos
const pts = await Promise.all(CL.map(scr));
const x0 = Math.min(...pts.map(p => p.x)) - 22, x1 = Math.max(...pts.map(p => p.x)) + 22, y0 = Math.min(...pts.map(p => p.y)) - 22, y1 = Math.max(...pts.map(p => p.y)) + 22;
check('o ecrã mostra os quatro grupos fora da barra de baixo', y1 < 640 && y0 > 70 && x0 > 0 && x1 < 1440, `${x0 | 0},${y0 | 0} – ${x1 | 0},${y1 | 0}`);
await page.keyboard.down('Shift');
await page.mouse.move(x0, y0); await page.mouse.down(); await page.mouse.move((x0 + x1) / 2, (y0 + y1) / 2, { steps: 4 }); await page.mouse.move(x1, y1, { steps: 4 });
check('durante o arrasto vê-se o retângulo', await page.evaluate(() => [...document.body.children].some(e => e.style.display === 'block' && e.style.border.includes('dashed'))));
await page.mouse.up(); await page.keyboard.up('Shift');
check('a caixa escolhe os quatro grupos (e só esses)', JSON.stringify((await sel()).sort()) === JSON.stringify([...CL].sort()), JSON.stringify(await sel()));

// mover em conjunto: cada um para o seu lugar, mantendo a disposição
const before = await page.evaluate(() => Object.fromEntries(window.__proto.ui.session.battle.groups.filter(g => g.side === 'lusitanos').map(g => [g.id, { x: g.x, y: g.y }])));
const dest = { x: 100, y: 110 };
await page.evaluate(d => { const c = window.__proto.view.camera; c.tx = d.x; c.ty = d.y; }, dest);
await page.waitForTimeout(500);
const click = await page.evaluate(d => window.__proto.view.project(d.x, d.y, 0), dest);
await page.mouse.click(click.x, click.y, { button: 'right' });
const ord = await orders();
const moving = Object.keys(ord).filter(i => ord[i].type === 'mover');
check('o botão direito dá ordem de mover só aos grupos escolhidos', JSON.stringify(moving.sort()) === JSON.stringify([...CL].sort()), JSON.stringify(Object.entries(ord).map(([k, v]) => [k, v.type])));
const tg = Object.fromEntries(moving.map(i => [i, ord[i].path.at(-1)]));
const cen = a => ({ x: a.reduce((s, p) => s + p.x, 0) / a.length, y: a.reduce((s, p) => s + p.y, 0) / a.length });
const c1 = cen(Object.values(tg));
check('os destinos mantêm a disposição (centro perto do ponto clicado)', Math.hypot(c1.x - dest.x, c1.y - dest.y) < 12, `${Math.hypot(c1.x - dest.x, c1.y - dest.y).toFixed(1)} m`);
const rel = (a, b) => ({ x: a.x - b.x, y: a.y - b.y });
const cb = cen(CL.map(i => before[i])), drift = CL.map(i => { const r0 = rel(before[i], cb), r1 = rel(tg[i], c1); return Math.hypot(r1.x - r0.x, r1.y - r0.y); });
check('a posição relativa de cada grupo mantém-se (desvio médio < 6 m)', drift.reduce((a, b) => a + b, 0) / drift.length < 6, drift.map(d => d.toFixed(1)).join(' '));
let minD = 1e9; for (let i = 0; i < moving.length; i++) for (let j = i + 1; j < moving.length; j++) minD = Math.min(minD, Math.hypot(tg[moving[i]].x - tg[moving[j]].x, tg[moving[i]].y - tg[moving[j]].y));
check('nenhum par de destinos fica sobreposto', minD >= 3, `${minD.toFixed(1)} m`);
check('cada grupo escondido avança em silêncio', moving.every(i => ord[i].pace === 'furtivo' || ord[i].pace === 'marcha'));

// teclas para todos
await page.keyboard.press('KeyH');
const held = await orders();
check('H aplica-se a todos os grupos escolhidos (antes estavam a mover)', CL.every(i => held[i].type === 'manter'), JSON.stringify(Object.entries(held).map(([k, v]) => [k, v.type])));
check('sem erros na consola', errors.length === 0, errors.slice(0, 3).join(' | '));
await finish();
