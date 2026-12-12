import test from 'node:test';
import assert from 'node:assert/strict';
import { create, deploy, place, signal, score, find, plans, fallback } from '../prototypes/tribola-mobile/scenario.js';
import { i18n, t } from '../prototypes/tribola-mobile/text.js';

function approach(seed=147){
  const s=create(seed);
  while (!s.battle.over && find(s,'velites').x<76) s.tick();
  return s;
}

test('Tribola keeps the head count and seed while splitting out Viriato',()=>{
  for (const name of Object.keys(plans)){
    const band=deploy(name), initial=structuredClone(band), s=create(147,band);
    assert.deepEqual(band,initial);
    assert.equal(find(s,'viriato').men,1);
    assert.equal(score(s).us.start,15);
    assert.equal(score(s).them.start,13);
    assert.equal(s.variant,2);
    assert.equal(place(band,'lobos',60,49),false);
    assert.equal(place(band,'lobos',band[2].x,band[2].y),false);
    assert.deepEqual(band,initial);
    assert.equal(place(band,'lobos',132,83),true);
    assert.ok(find(create(147,band),'lobos').hidden);
  }
});
test('Opening uses ordinary orders, leaves the leader available and cannot fire twice',()=>{
  const s=approach();
  assert.ok(signal(s));
  assert.equal(signal(s),false);
  assert.equal(s.stats.orders,3);
  assert.equal(find(s,'viriato').order.type,'manter');
  assert.equal(s.stats.signalSurprised,3);
  assert.ok(s.order({group:'viriato',type:'atacar',target:'velites'}).ok);
  const x=find(s,'viriato').x;
  s.tick();
  assert.notEqual(find(s,'viriato').x,x);
  assert.ok(fallback(s,find(s,'viriato')).ok);
});
test('Identical inputs reproduce events, losses and the objective independently of the patrol verdict',()=>{
  function run(){
    const s=approach();
    signal(s);
    while (!s.battle.over && !score(s).broken) s.tick();
    assert.ok(s.order({type:'retirar-bando'}).ok);
    while (!s.battle.over) s.tick();
    const r=score(s);
    assert.equal(r.success,true);
    assert.equal(r.outcome,'retirada');
    assert.equal(r.us.withdrawn,15);
    assert.equal(r.extra,false);
    return [s.report().data,s.battle.log];
  }
  assert.deepEqual(run(),run());
});
test('Leaving before the signal preserves lives but cannot win',()=>{
  const s=create(1);
  s.order({type:'retirar-bando'});
  while(!s.battle.over)s.tick();
  assert.equal(score(s).held,15);
  assert.equal(score(s).success,false);
});
test('Trial uses the existing locale service with English and European Portuguese',()=>{
  for(const [language,label] of [['en','Give signal'],['pt-PT','Dar sinal']]){
    i18n.setLocale(language);
    assert.equal(t('signal'),label);
    assert.match(t('position',{unit:'Viriato',pos:'A'}),/Viriato/);
  }
});
