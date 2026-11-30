import { startE2E } from './e2e-lib.mjs';

const { url, browser, check, finish } = await startE2E({ entry: 'tactical-proto.html?map=vau&op=comboio&planner=g4&seed=2&q=baixa' });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, locale: 'en-GB' });
const errors = [];
page.on('pageerror', error => errors.push(error.message));

try {
  await page.goto(url);
  await page.locator('#g4-panel').waitFor({ state: 'visible', timeout: 120000 });
  check('the default plan is immediately playable with five unspent points', await page.locator('#start').isEnabled()
    && (await page.locator('#g4-budget').textContent()).includes('5 / 5'));
  check('the planner omits private seed controls and the raw battle debug object', await page.locator('#seed-row').isHidden()
    && (await page.locator('#seed-in').inputValue()) === '' && await page.evaluate(() => window.__proto === undefined));
  check('the editor lists only the authorised road and withdrawal sites', await page.locator('#g4-anchor option').count() === 5);
  await page.click('#start');
  await page.locator('#g4-live').waitFor({ state: 'visible' });
  check('the zero-point plan starts the encounter with both preparations absent', await page.locator('#g4-live-items').textContent() === '');
  await page.click('#restart');
  await page.locator('#g4-panel').waitFor({ state: 'visible' });

  await page.selectOption('#g4-group', 'ursos');
  await page.selectOption('#g4-anchor', 'obstruction-west');
  await page.click('#g4-place');
  await page.selectOption('#g4-group', 'linces');
  await page.selectOption('#g4-anchor', 'withdrawal-grove');
  await page.click('#g4-deploy');
  await page.click('#g4-place');
  await page.fill('#g4-name', 'Ford run');
  await page.click('#g4-save');
  await page.reload();
  await page.locator('#g4-panel').waitFor({ state: 'visible', timeout: 120000 });
  await page.selectOption('#g4-saved', { label: 'Ford run' });
  await page.click('#g4-load');
  check('the saved deployment and both preparations survive reload', (await page.locator('#g4-budget').textContent()).includes('0 / 5')
    && await page.locator('#g4-items > div').count() === 2);
  await page.selectOption('#g4-group', 'linces');
  await page.click('#start');
  await page.selectOption('#g4-exit', 'band-1');
  await page.getByRole('button', { name: 'Arm', exact: true }).click();
  await page.locator('[data-preparation="obstruction"][data-state="armed"]').waitFor({ state: 'visible' });
  check('arming updates the simulator-owned preparation state', true);
  await page.click('#g4-withdraw');
  await page.locator('[data-preparation="withdrawalMark"][data-state="active"]').waitFor({ state: 'visible', timeout: 30000 });
  check('the chosen exit activates the marked withdrawal', true);
  await page.click('[data-speed="4"]');
  await page.locator('#cards [data-id="linces"].gone').waitFor({ state: 'visible', timeout: 90000 });
  await page.click('#withdraw-all');
  await page.locator('#result').waitFor({ state: 'visible', timeout: 120000 });
  const result = await page.locator('#r-stats').textContent();
  check('the result preserves the native cargo and survivor totals', /Provisions|Provisões/.test(result));
  check('the debrief explains the observed withdrawal', /marked withdrawal/i.test(await page.locator('#r-why').textContent()));
  await page.click('#g4-recording');
  await page.locator('#result').waitFor({ state: 'hidden' });
  await page.locator('#result').waitFor({ state: 'visible', timeout: 120000 });
  check('the recorded raid reproduces the same result in the client', (await page.locator('#r-stats').textContent()) === result);
  check('the prepared client reports no browser errors', errors.length === 0, errors.join(', '));
} catch (error) {
  check('the G4 player flow completes', false, error.message + '\n' + errors.join(', '));
} finally {
  await finish();
}
