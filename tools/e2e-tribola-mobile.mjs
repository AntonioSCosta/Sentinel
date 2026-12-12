import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { startBrowser } from './e2e-lib.mjs';

const root=process.env.TRIBOLA_EXPORT;
const entry=(root?'':'prototypes/tribola-mobile/')+'index.html?seed=147';
const { browser, url, close } = await startBrowser({entry,root});
const out = process.env.SHOTS;
if (out) await mkdir(out,{recursive:true});
try {
  const page = await browser.newPage({isMobile:true,hasTouch:true,viewport:{width:390,height:844},deviceScaleFactor:2});
  const errors=[];
  page.on('pageerror', e=>errors.push(e.message));
  page.on('response', r=>{if(r.status()>=400)errors.push(r.url())});
  page.setDefaultTimeout(7500);
  const tap=key=>page.locator('[data-key="'+key+'"]:visible').first().tap();
  const shot=async n=>{if(out)await page.screenshot({path:out+'/'+n+'.png'})};
  await page.goto(url);
  await page.waitForSelector('[data-key=march]');
  await page.evaluate(()=>document.fonts.ready);
  const sizes=[[320,568],[360,640],[844,390],[412,915],[390,844]];
  async function fit(stage){
    for(const [width,height] of sizes){
      await page.setViewportSize({width,height});
      await page.waitForTimeout(260);
      const dims=await page.evaluate(()=>{
        const screen=document.querySelector('#result');
        return [document.body.scrollWidth,document.body.scrollHeight,document.querySelector('canvas').height,screen.scrollHeight];
      });
      console.log(stage,width,height,dims);
      await shot(stage+'-'+width);
      assert.ok(dims[0]<=width && dims[1]<=height && dims[2]>0 && dims[3]<=height);
    }
  }
  await fit('plan');
  await page.tap('#sound');
  assert.equal(await page.getAttribute('#sound','aria-label'),'Ligar som');
  await page.tap('#sound');
  await page.tap('#menu');await tap('lang');await tap('close');
  assert.match(await page.textContent('#bar'),/Start march/);
  await page.tap('#menu');await tap('lang');await tap('close');
  await tap('prior');assert.match(await page.innerText('#feedback'),/À vista/);
  await tap('after');
  await page.waitForTimeout(550);
  // Drag the Wolves to the upper-right shelter using touch events.
  const touch=await page.context().newCDPSession(page);
  const point=async(type,x,y)=>touch.send('Input.dispatchTouchEvent',{type,touchPoints:x?[{x,y}]:[]});
  await point('touchStart',105,375);
  await point('touchMove',210,310);
  await page.waitForTimeout(100);
  await shot('drag');
  await point('touchMove',287,220);
  await point('touchEnd');
  await page.waitForFunction(()=>document.querySelector('.preset').textContent.includes('livre'));
  await tap('after');
  await tap('march');await page.tap('#menu');
  const time=await page.innerText('#clock');
  await page.waitForTimeout(250);assert.equal(await page.innerText('#clock'),time);
  await tap('resume');
  await page.waitForFunction(()=>document.querySelector('#clock').innerText>='0:55',null,{timeout:24000});
  assert.match(await page.innerText('#orders'),/curva/i);
  await shot('signal');await tap('signal');
  await page.waitForTimeout(620);await shot('surprise');
  await page.tap('#menu');await tap('hold');
  await tap('resume');
  await page.waitForSelector('#orders .press',{timeout:24000});
  await page.waitForTimeout(480);await shot('choice');
  assert.equal(await page.locator('dialog').count(),0);
  await tap('withdraw');
  await page.waitForTimeout(1300);await shot('exit');
  await page.waitForSelector('#result.won button',{timeout:17000});
  await page.waitForTimeout(1350);
  assert.match(await page.innerText('#result h2'),/Vitória/i);
  assert.match(await page.innerText('.deeds'),/Salvas/);
  await fit('won');
  await tap('again');
  assert.match(page.url(),/seed=147/);
  await page.emulateMedia({reducedMotion:'reduce'});
  await tap('march');await page.tap('#menu');await tap('withdraw');
  await page.waitForSelector('#result.loss button',{timeout:17000});
  await shot('loss');
  assert.match(await page.innerText('.outcome'),/Sem sinal/i);
  await tap('next');assert.doesNotMatch(page.url(),/seed=147/);
  assert.deepEqual(errors,[]);
  console.log('Touch playthrough OK');
} finally {await close()}
