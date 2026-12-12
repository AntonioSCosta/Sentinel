import { ledger } from '../prototypes/tribola-mobile/recap.js';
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

test('Recap credits real actions and accounts for everyone when the band returns',()=>{
  const s=approach(), book=ledger();
  const turn=()=>s.tick().forEach(book.record);
  signal(s);
  while(!s.battle.over&&!score(s).broken)turn();
  assert.ok(s.order({type:'retirar-bando'}).ok);
  while(!s.battle.over)turn();
  const before=structuredClone(s.report().data);
  const r=book.recap(s);
  assert.equal(r.title,'win');
  assert.equal(r.detail,'unscathed');
  assert.equal(r.held+r.scattered+r.us.dead,15);
  assert.equal(r.groups.find(g=>g.id==='fundeiros').n,s.stats.volleys);
  assert.equal(r.groups.find(g=>g.id==='fundeiros').action,'volley');
  assert.deepEqual(s.report().data,before);
});

test('Dispersed bands still on the field are counted, without fictitious action credit',()=>{
  const s=create(147), book=ledger();
  const a=find(s,'lobos');
  a.state='debandada';a.men=3;a.dead=2;
  const r=book.recap(s);
  assert.equal(r.scattered,3);
  assert.equal(r.held+r.scattered+r.us.dead,15);
  assert.equal(r.groups[0].action,'routed');
  book.record({type:'carga',group:'javalis'});
  book.record({type:'flanco',group:'javalis'});
  assert.equal(book.recap(s).groups[1].action,'flank');
});

test('The debrief separates a missed objective from losses and checks both locales',()=>{
  const s=create(147);
  s.order({type:'retirar-bando'});
  while(!s.battle.over)s.tick();
  const r=ledger().recap(s);
  assert.equal(r.title,'incomplete');
  assert.equal(r.detail,'noSignal');
  assert.ok(r.safe && !r.broken && r.held===15);
  for(const locale of ['en','pt-PT']){
    i18n.setLocale(locale);
    for(const key of [r.detail,r.title,'leaderLost','short','flank','charge','volley','returned','routed'])
      assert.doesNotMatch(t(key,{n:1}),/lab\.|\{/);
  }
});
