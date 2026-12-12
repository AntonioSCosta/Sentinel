import { chart, icon } from './map.js';
import { t, i18n } from './text.js';
import { create, deploy, place, signal, score, allies, foes, find, active, fallback } from './scenario.js';
import { seedOf, clockText, ROLES } from '../../src/tactical/proto/session.js';
import { DT } from '../../src/tactical/data.js';

const $ = id=>document.getElementById(id);
const modal=$('modal'), map=$('map'), view=chart(map);
const params=new URLSearchParams(location.search);
if(params.get('lang')==='en')i18n.setLocale('en');
let seed=seedOf(location.search)||147, band=deploy(), plan='pincer', s, phase, paused, rate, selected, focus;
let eventText='', until=0, fx=[], choice, bonus, near, previous=0, debt=0, pointer=null;
const button=(key,title,style='',disabled=false)=>'<button data-key="'+key+'" class="'+style+'" '+(disabled?'disabled':'')+'>'+title+'</button>';
const update=(id,html)=>{if($(id).dataset.last!==html){$(id).innerHTML=html;$(id).dataset.last=html}};
const message=(text,ms=2000)=>{eventText=text;until=performance.now()+ms;lastTick=-1};
const choose=id=>{selected=id;until=0};
const targetName=()=>t(focus);
function reset(fresh=false){
  if(fresh){
    const variant=s.variant;
    do {seed=seed>=2147483647?1:seed+1} while(create(seed).variant===variant);
    band=deploy();plan='pincer';
  }
  s=create(seed,band);phase='plan';focus='velites';choose('lobos');
  paused=choice=bonus=near=false;rate=6;debt=0;fx=[];
  const url=new URL(location.href);url.searchParams.set('seed',seed);url.searchParams.set('lang',i18n.locale);
  history.replaceState(null,'',url);
}
function display(title,body,actions,label=t('year')){
  modal.querySelector('article').innerHTML='<small>'+label+'</small><h2>'+title+'</h2>'+body+actions;
  modal.showModal();
}
function help(){
  display(t('help'),[1,2,3,4].map(n=>'<p>'+t('guide'+n)+'</p>').join(''),
    button('close',t('close'),'primary')+'<a href="https://github.com/AntonioSCosta/Sentinel/blob/codex/tribola-mobile-lab/docs/tribola-mobile/README.md" target="_blank" rel="noopener">'+t('read')+'</a>');
}
function report(){
  const r=score(s),stat=(n,k)=>'<div><strong>'+n+'</strong>'+t(k)+'</div>';
  const why=[r.safe?t('survived'):t('fell'),r.broken?t('met'):t('unmet'),r.extra?t('double'):'',
    r.held<11?t('due'):'',r.outcome==='escapou'?t('defeat'):r.outcome==='tempo'?t('timeout'):''].join(' ');
  const info=s.stats.signalAt===null?t('noSignal'):t('fact',{time:clockText(s.stats.signalAt),n:s.stats.signalSurprised,out:r.us.withdrawn});
  display(t(r.success?(r.extra?'great':'win'):'miss'),
    '<div class="stats">'+stat(r.held,'held')+stat(r.us.dead,'dead')+stat(r.us.fled,'fled')+'</div><hr><p>'+why+'</p><p>'+info+'</p>',
    button('again',t('again'),'primary')+'<div class="row">'+button('next',t('next'))+button('copy',t('data'))+'</div>',
    'Tribola · #'+seed+' · '+clockText(s.battle.t));
}
function withdraw(){
  if(!s.order({type:'retirar-bando'}).ok)return;
  phase='exit';paused=false;rate=5;until=0;
}
function decide(r){
  render();
  const options=foes(s).map(g=>button('press-'+g.id,t('focus',{unit:t(g.id)}))).join('');
  display(t(r.extra?'extra':'choose'),'<p>'+t(r.extra?'earned':'choice',{n:r.held})+'</p>',
    button('withdraw',t('retreat'),'primary')+(r.extra?'':options)+button('close',t('stay')),t('fight')+' · '+clockText(s.battle.t));
}
function tick(){
  for(const e of s.tick()){
    const g=e.group && find(s,e.group);
    if(['baixas','salva','carga'].includes(e.type) && g) {
      const pos=o=>({x:o.x,y:o.y});
      fx.push({at:performance.now(),from:pos(g),to:e.type==='salva'?pos(find(s,e.target)):null});
    }
    if(['apoio','segura','cerra','persegue','quebrou','destruido'].includes(e.type))
      message(t(e.type,{unit:t(e.group)}),1450);
  }
  if(s.battle.over){phase='end';render();report();return}
  if(phase==='wait'){
    if(!near && (find(s,'velites').x>=63 || s.columnAlerted())){
      near=true;rate=1;message(t(s.columnAlerted()?'alert':'ready'),3500);
    }
    return;
  }
  if(phase!=='fight')return;
  if(!active(find(s,selected)) && allies(s).length)choose(allies(s)[0].id);
  if(!active(find(s,focus)) && foes(s).length)focus=foes(s)[0].id;
  const r=score(s);
  if(r.broken && (!choice || (r.extra && !bonus))){
    choice=true;bonus=r.extra;decide(r);
  }
}
function tip(r,g){
  if(performance.now()<until)return eventText;
  if(phase==='plan'){
    const n=allies(s).filter(a=>!a.hidden).length;
    return n?t('unsafe',{n}):t('position',{unit:t(selected),pos:t('at'+s.variant)});
  }
  if(phase==='wait')return t(s.columnAlerted()?'alert':Math.abs(find(s,'velites').x-76)<10?'ready':'timing');
  if(phase==='exit')return r.us.withdrawn?t('arrived',{n:r.us.withdrawn}):t('exitTip');
  if(selected==='viriato')return t('heroTip',{hp:Math.max(0,Math.ceil(100*(g.men-g.wounds/ROLES[g.role].hp)))});
  const order=g.engaged?t('melee'):g.order.type==='atacar'?t('focus',{unit:t(g.order.target)}):t(({manter:'halt',retirar:'withdraw',mover:'move'})[g.order.type]||'halt');
  return t('fightTip',{unit:t(selected),order});
}
function render(){
  const r=score(s), planning=phase==='plan', marching=phase==='wait', fighting=phase==='fight';
  const g=find(s,selected), buttons=band.map(p=>{
    const a=find(s,p.id);
    return button(p.id,'<b>'+icon(p.id)+a.men+'</b>'+t(p.id),(p.id===selected?'selected ':'')+
      ((planning && !a.hidden) || (a.start>1 && s.dangerOf(a.id)?.nearBreak)?'danger':''),!active(a)||phase==='exit');
  }).join('');
  update('band',buttons);
  update('lang',i18n.locale==='en'?'PT':'EN');update('year',t('year'));update('restart','#'+seed+' ↻');
  update('phase',t(phase)+(paused?' · '+t('paused'):''));
  update('clock',clockText(s.battle.t));
  update('goal',t(!r.safe?'lost':r.broken?(r.extra || phase==='exit'||phase==='end'?'secure':'bonus'):'goal'));
  update('tip',tip(r,g));
  update('counts','<span>'+r.held+'</span><span>'+foes(s).reduce((n,a)=>n+a.men,0)+'</span>');
  const pauseBtn=button('pause',t(paused?'resume':'pause'));
  const speed=button('speed',rate+'×','compact');
  const target=button('target',(fighting?'':'◎ ')+targetName());
  update('orders',planning?['pincer','ridge','open'].map(id=>button(id,t(id),plan===id?'selected':'')).join(''):
    fighting?button('attack',t('attack'))+button('hold',t('hold'))+button('back',t('back'))+target:
    marching?target+button('withdraw',t('retreat'),'retreat'):'');
  update('bar',planning?button('target',targetName())+button('march',t('march'),'primary'):
    pauseBtn+speed+(marching?button('signal',t('signal'),'primary'):fighting?button('withdraw',t('retreat'),'retreat'):button('restart',t('again'))));
  map.setAttribute('aria-label',t('board'));$('counts').setAttribute('aria-label',t('count'));
  $('help').setAttribute('aria-label',t('help'));$('restart').setAttribute('aria-label',t('reset'));
  $('lang').setAttribute('aria-label',i18n.locale==='en'?'Português':'English');
}
let lastTick=-1;
function frame(now){
  const dt=Math.max(0,Math.min(200,now-previous));previous=now;
  const running=()=>!modal.open && !paused && !['plan','end'].includes(phase);
  if(running()){
    debt+=dt*rate/1000;
    while(debt+1e-8>=DT && running()){debt-=DT;tick()}
  }else debt=0;
  if(!modal.open && (s.battle.tick!==lastTick || (eventText && now>=until))){
    if(now>=until)eventText='';
    render();lastTick=s.battle.tick;
  }
  fx=fx.filter(e=>now-e.at<500);
  view.draw(s,selected,focus,phase,now,fx);
  requestAnimationFrame(frame);
}
function act(key){
  if(key==='copy'){
    const text=JSON.stringify({...s.report().data,trial:'tribola-v1',score:score(s),ordersLog:s.battle.log.filter(e=>e.side==='lusitanos')});
    const show=()=>{const area=document.createElement('textarea');area.value=text;modal.querySelector('article').append(area);area.select()};
    if(!navigator.clipboard)return show();
    navigator.clipboard.writeText(text).then(()=>{const b=modal.querySelector('[data-key=copy]');if(b)b.textContent=t('copied')}).catch(show);
    return;
  }
  if(modal.open)modal.close();
  until=0;
  if(key==='help')help();
  else if(key==='restart')display(t('reset'),'<p>'+t('resetBody')+'</p>',button('again',t('again'),'primary')+button('next',t('next'))+button('close',t('close')));
  else if(key==='lang'){i18n.setLocale(i18n.locale==='en'?'pt-PT':'en');document.documentElement.lang=i18n.locale;
    const url=new URL(location.href);url.searchParams.set('lang',i18n.locale);history.replaceState(null,'',url)}
  else if(key==='again'||key==='next')reset(key==='next');
  else if(key==='march'){phase='wait';rate=6}
  else if(key==='pause')paused=!paused;
  else if(key==='speed')rate=rate===1?2:rate===2?5:1;
  else if(key==='signal'){
    if(signal(s,focus)){
      phase='fight';choose(active(find(s,'viriato'))?'viriato':allies(s)[0]?.id||selected);rate=1;paused=false;
      message(s.stats.signalSurprised?t('surprise',{n:s.stats.signalSurprised}):t('noticed'));
    }
  }else if(key==='withdraw')withdraw();
  else if(key.startsWith('press-')){
    focus=key.slice(6);
    for(const g of allies(s))if(g.id!=='viriato')s.order({type:'atacar',group:g.id,target:focus});
    if(active(find(s,'viriato')))choose('viriato');
    rate=1;paused=false;
  }else if(key==='target'){
    const ids=foes(s).map(g=>g.id);
    if(ids.length)focus=ids[(ids.indexOf(focus)+1)%ids.length];
    message(t('target')+' · '+targetName());
  }else if(['pincer','ridge','open'].includes(key)){
    plan=key;band=deploy(key);s=create(seed,band);
  }else if(band.some(g=>g.id===key))choose(key);
  else if(key==='attack'||key==='hold'||key==='back'){
    if(key==='back')fallback(s,find(s,selected));
    if(key==='hold')s.order({group:selected,type:'manter'});
    if(key==='attack')s.order({group:selected,type:'atacar',target:focus});
    message(key==='attack'?t('focus',{unit:targetName()}):t(key),1050);
  }
  render();
}
document.addEventListener('click',e=>{
  const b=e.target.closest('button');
  if(b&&!b.disabled)act(b.dataset.key||b.id);
});
modal.addEventListener('cancel',e=>{if(phase==='end')e.preventDefault()});
document.addEventListener('visibilitychange',()=>{if(document.hidden && phase!=='plan')paused=true});
map.addEventListener('pointerdown',e=>{
  if(!e.isPrimary || phase==='end'||phase==='exit')return;
  map.setPointerCapture(e.pointerId);
  const a=view.hit(e.offsetX,e.offsetY);
  if(a.g?.side==='lusitanos' && active(a.g)){choose(a.g.id);render()}
  pointer={id:e.pointerId,x:e.offsetX,y:e.offsetY,phase};
});
map.addEventListener('pointercancel',()=>pointer=null);
map.addEventListener('pointerup',e=>{
  if(!pointer||pointer.id!==e.pointerId||phase!==pointer.phase||modal.open)return;
  const drag=Math.hypot(e.offsetX-pointer.x,e.offsetY-pointer.y)>10;
  pointer=null;
  const {x,y,g}=view.hit(e.offsetX,e.offsetY);
  if(!drag && g && active(g)){
    if(g.side==='lusitanos'){choose(g.id);render();return}
    focus=g.id;
    if(phase==='fight')return act('attack');
    return message(t('target')+' · '+targetName());
  }
  if(phase==='plan'){
    if(!place(band,selected,x,y))return message(t('invalid'));
    plan='custom';s=create(seed,band);until=0;render();
  }else if(phase==='fight'){
    const p={x:Math.min(160,Math.max(0,x)),y:Math.min(110,Math.max(0,y))};
    s.order(drag?{group:selected,type:'retirar',...p}:{group:selected,type:'mover',path:[p]});
    message(t(drag?'withdraw':'move'),800);
  }
});
reset();
document.documentElement.lang=i18n.locale;
render();
requestAnimationFrame(frame);
