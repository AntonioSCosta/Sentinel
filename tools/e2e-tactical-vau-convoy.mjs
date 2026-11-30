import { startE2E } from './e2e-lib.mjs';

const { url, browser, check, finish } = await startE2E({ entry: 'tactical-proto.html?map=vau&op=comboio&seed=2' });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, locale: 'en-GB' });
const errors = [], assets = [];
page.on('pageerror', error => errors.push(error.message));
page.on('response', response => {
  if (response.url().includes('/assets/roman-logistics/')) assets.push(response.status());
});
await page.goto(url);
await page.waitForFunction(() => !!window.__proto, null, { timeout: 120000 });
check('the opt-in scenario opens with seven groups', (await page.$$('#cards .card')).length === 7);
check('the approved manifest and visible model parts load', assets.length === 6 && assets.every(status => status === 200));
await page.click('#start');
await page.click('#pause');
const first = await page.evaluate(() => window.__proto.ui.session.convoyFrame());
check('the renderer receives no unseen carts at the beginning', first.carts.length === 0);

await page.evaluate(() => {
  const p = window.__proto, s = p.ui.session;
  while (s.battle.tick < 1150) s.tick();
  const c = s.carts().find(cart => cart.id === 'centre');
  const enemies = s.battle.groups.filter(g => s.visibleIds().includes(g.id))
    .sort((a, b) => Math.hypot(a.x - c.x, a.y - c.y) - Math.hypot(b.x - c.x, b.y - c.y));
  p.signal();
  for (const [i, id] of ['lobos', 'javalis', 'corvos', 'linces'].entries()) {
    p.order(id, { type: 'atacar', target: enemies[i % Math.min(2, enemies.length)].id });
  }
  p.ui.selected = 'ursos';
  Object.assign(p.view.camera, { tx: c.x, ty: c.y, dist: 42, yaw: 0.2, pitch: 0.95 });
});
await page.waitForTimeout(450);
const point = await page.evaluate(() => {
  const p = window.__proto, c = p.ui.session.carts().find(cart => cart.id === 'centre');
  return p.view.project(c.x, c.y);
});
await page.mouse.click(point.x, point.y, { button: 'right' });
await page.locator('[data-cargo-action=immobilise]').click();
const stopped = await page.evaluate(() => {
  const p = window.__proto;
  for (let i = 0; i < 220 && !p.ui.session.cartOf('centre')?.immobilised; i++) p.run(0.1);
  return p.ui.session.cartOf('centre')?.immobilised;
});
check('the cart action stops the team', stopped);
await page.locator('[data-cargo-action=pickup][data-cargo-id=centre-1]').click();
const carried = await page.evaluate(() => {
  const p = window.__proto;
  for (let i = 0; i < 100 && !p.ui.session.convoyFrame().carriedCargo.length; i++) p.run(0.1);
  return p.ui.session.convoyFrame().carriedCargo;
});
check('pickup grants a provisional load to the selected group', carried[0]?.groupId === 'ursos');
await page.click('#withdraw-all');
await page.evaluate(() => window.__proto.run(160));
await page.locator('#result').waitFor({ state: 'visible', timeout: 15000 });
const result = await page.evaluate(() => window.__proto.ui.session.convoyResult());
check('one bundle is secured through an exit', result.cargo.filter(c => c.state.kind === 'secured').length === 1);
check('the report preserves surviving Roman soldiers', result.groups.some(g => g.side === 'romanos' && g.survivors > 0));
check('the after-action screen shows cargo and survivors', /Provisions|Provisões/.test(await page.locator('#r-stats').textContent()));
check('no browser errors', !errors.length, errors.join('; '));
await finish();
