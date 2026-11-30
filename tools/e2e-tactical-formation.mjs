// E2E do movimento das formações do Vau (G1.5a.1): só vista. A simulação não muda (os fingerprints estão em tests/); aqui
// verifica-se, em Chrome real, que a animação acompanha a velocidade real dos homens, que há andaduras diferentes
// e que a formação se comprime no vau e se refaz depois. Uso: node tools/e2e-tactical-formation.mjs
import { startE2E } from './e2e-lib.mjs';

const { url, browser, check, finish } = await startE2E();
const page = await browser.newPage({ viewport: { width: 1000, height: 650 } });
const errors = [];
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
page.on('pageerror', e => errors.push(String(e)));
await page.goto(`${url.replace('index.html?manual=1', 'tactical-proto.html')}?map=vau&seed=1`);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 180000 });
await page.waitForTimeout(1000);
await page.click('#start');
await page.evaluate(() => { const p = window.__proto; p.ui.fixedDt = 0.1; p.ui.speed = 4; });   // 0,4 s de simulação por imagem, como no jogo (nunca saltos)
const frames = async n => { for (let i = 0; i < n; i++) await page.evaluate(() => new Promise(r => requestAnimationFrame(r))); };
const stat = () => page.evaluate(() => ({ ...window.__proto.view.gaitStats(), sq: window.__proto.view.squeezeOf(), t: window.__proto.ui.session.battle.t }));
// a coluna desce a garganta e atravessa o vau: amostras ao longo da marcha
const samples = [];
for (let i = 0; i < 150; i++) { await frames(3); samples.push(await stat()); if (samples.at(-1).t > 170) break; }
const walking = samples.filter(s => s.moving >= 6);
const med = a => a.sort((x, y) => x - y)[a.length >> 1];
check('os romanos em marcha andam a passo (há amostras com homens a andar)', walking.length >= 5, `${walking.length} amostras`);
check('a animação acompanha a velocidade real (erro mediano < 25 %)', walking.length > 0 && med(walking.map(s => s.rateErr)) < 0.25, med(walking.map(s => s.rateErr)).toFixed(2));
check('não há homens a correr a toda a velocidade quando a coluna só marcha', Math.max(...walking.map(s => s.sprint)) <= 6, `máx ${Math.max(...walking.map(s => s.sprint))}`);
// a compressão: um grupo num passo apertado fica mais estreito e volta a abrir-se na clareira
const place = (x, y) => page.evaluate(([x, y]) => { const b = window.__proto.ui.session.battle, g = b.groups.find(q => q.id === 'lobos'); g.x = x; g.y = y; g.order = { type: 'manter' }; }, [x, y]);
await place(46, 76); await frames(40);
const tight = await page.evaluate(() => ({ sq: window.__proto.view.squeezeOf('lobos'), w: window.__proto.view.formationWidth('lobos') }));
await place(60, 120); await frames(60);
const open = await page.evaluate(() => ({ sq: window.__proto.view.squeezeOf('lobos'), w: window.__proto.view.formationWidth('lobos') }));
check('num passo apertado a formação comprime-se (aperto > 0,5)', tight.sq > 0.5, JSON.stringify(tight));
check('na clareira o aperto desaparece e a formação abre-se', open.sq < 0.1 && open.w > tight.w, JSON.stringify(open));
check('sem erros na consola', errors.length === 0, errors.slice(0, 3).join(' | '));
await finish();
