import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { startBrowser } from './e2e-lib.mjs';

const { browser, url, close } = await startBrowser({entry:'prototypes/tribola-mobile/index.html?seed=147'});
const out = process.env.SHOTS;
if (out) await mkdir(out,{recursive:true});
try {
  const page = await browser.newPage({isMobile:true,hasTouch:true,viewport:{width:390,height:844}});
  const errors=[];
  page.on('pageerror', e=>errors.push(e.message));
  page.on('response', r=>{if(r.status()>=400)errors.push(r.url())});
  page.setDefaultTimeout(5000);
  const tap=key=>page.locator('[data-key="'+key+'"]').tap();
  const shot=async n=>{if(out)await page.screenshot({path:out+'/'+n+'.png'})};
  await page.goto(url);
  await page.waitForSelector('[data-key=march]');
  for(const [width,height] of [[320,568],[360,640],[844,390],[412,915],[390,844]]){
    await page.setViewportSize({width,height});
    await page.waitForTimeout(120);
    const dims=await page.evaluate(()=>[document.body.scrollWidth,document.body.scrollHeight,document.querySelector('canvas').height]);
    console.log(width,height,dims);
    await shot('plan-'+width);
    assert.ok(dims[0]<=width && dims[1]<=height && dims[2]>0);
  }
  await page.tap('#lang');
  assert.equal(await page.locator('[data-key=march]').innerText(),'Start march');
  await page.tap('#lang');
  await page.tap('#help');await tap('close');
  await tap('open');assert.match(await page.innerText('#tip'),/à vista/);
  await tap('pincer');await tap('javalis');
  const box=await page.locator('#map').boundingBox();
  await page.touchscreen.tap(box.x+box.width*.72,box.y+box.height*.38);
  await page.waitForSelector('#orders button.selected',{state:'detached'});
  await tap('pincer');await tap('march');await tap('pause');
  const time=await page.innerText('#clock');
  await page.waitForTimeout(250);assert.equal(await page.innerText('#clock'),time);
  await tap('pause');
  await page.waitForFunction(()=>document.querySelector('#clock').innerText>='0:54',null,{timeout:24000});
  await shot('signal');await tap('signal');
  await page.waitForSelector('dialog[open]',{timeout:17000});
  await shot('choice');
  await page.locator('dialog [data-key=withdraw]').tap();
  await page.waitForSelector('[data-key=again]',{timeout:12000});
  await page.waitForSelector('[data-key=copy]',{timeout:12000});
  await shot('result');
  assert.match(await page.innerText('h2'),/conseguida/);
  await tap('next');assert.doesNotMatch(await page.innerText('#restart'),/#147/);
  assert.deepEqual(errors,[]);
  console.log('Touch playthrough OK');
} finally {await close()}
