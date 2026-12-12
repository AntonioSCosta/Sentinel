import { chart } from './map.js';
import { icon } from './symbols.js';
import { t, i18n } from './text.js';
import { ledger } from './recap.js';
import { soundscape } from './sound.js';
import { create, deploy, place, signal, score, allies, foes, find, active, fallback, plans, objective } from './scenario.js';
import { seedOf, clockText, ROLES } from '../../src/tactical/proto/session.js';
import { DT } from '../../src/tactical/data.js';

const $ = id=>document.getElementById(id);
const main=document.querySelector('main'), map=$('map'), view=chart(map), audio=soundscape();
const params=new URLSearchParams(location.search);
if(params.get('lang')==='en')i18n.setLocale('en');
let seed=seedOf(location.search)||147, band=deploy(), plan='pincer', s, phase, selected, focus, historyOf;
let notice, previous=0, debt=0, pointer, ghost, paused=false, speed=0, beat=0, alert=false;
let moment=0, pressed=false, dirty=true, lastPaint=0;
const menuOpen=()=>!$('settings').hidden;
const activePhase=()=>phase!=='plan' && phase!=='end';
const button=(key,title,style='',label='')=>'<button data-key="'+key+'" class="'+style+'" '+
  (label?'aria-label="'+label+'"':'')+'>'+title+'</button>';
const update=(id,html)=>{
  if($(id).dataset.last!==html){$(id).innerHTML=html;$(id).dataset.last=html}
};
const message=(key,kind='',ms=1550,args={})=>{
  notice={key,kind,args,until:performance.now()+ms}; dirty=true;
};
const choose=id=>{selected=id;notice=null;dirty=true};
const distance=()=>Math.round(76-find(s,focus).x);
const ready=()=>phase==='wait' && !s.columnAlerted() && Math.abs(distance())<=5;
const health=()=>{
  const v=find(s,'viriato');
  return Math.max(0,v.men-v.wounds/ROLES[v.role].hp);
};
function urlState() {
  const url=new URL(location.href);
  url.searchParams.set('seed',seed);url.searchParams.set('lang',i18n.locale);
  history.replaceState(null,'',url);
  document.documentElement.lang=i18n.locale;
}
function reset(fresh=false){
  if(fresh){
    const variant=s.variant;
    do {seed=seed>=2147483647?1:seed+1} while(create(seed).variant===variant);
    band=deploy();plan='pincer';
  }
  s=create(seed,band);historyOf=ledger();phase='plan';focus='velites';choose(null);
  paused=alert=pressed=false;speed=debt=beat=moment=0;
  pointer=ghost=null;view.clear();
  $('settings').hidden=$('result').hidden=true;
  $('settings').replaceChildren();$('result').replaceChildren();
  urlState();
}
function menu() {
  const guidance=[['cover','guide1'],['velites','guide2'],['back','guide3'],['viriato','guide4']];
  const links=phase==='end'?button('copy',t('data')):
    button('again',t('again'))+button('next',t('next'));
  $('settings').innerHTML='<h2>Sentinel</h2><div class="kicker">Eagles’ Road · '+t('year')+'</div>'+
    guidance.map(([id,key])=>'<div class="line">'+icon(id)+t(key)+'</div>').join('')+
    '<div class="actions">'+button('close',t(activePhase()?'resume':'close'),'primary')+
    links+
    button('lang',i18n.locale==='en'?'Português':'English')+'</div><div class="kicker">Tribola · '+seed+'</div>';
  $('settings').hidden=false;
}
function toggleMenu(show) {
  pointer=ghost=null;
  if(show)menu();
  else $('settings').hidden=true;
  dirty=true;
}
function report(){
  const r=historyOf.recap(s);
  const stat=(n,k)=>'<div class="'+(k==='dead'&&n?'casualty':'')+'"><strong>'+n+'</strong>'+t(k)+'</div>';
  const objective=(id,met,key)=>'<div class="line">'+icon(id)+t(id)+'<span class="'+(met?'good':'bad')+'">'+
    t(key)+icon(met?'check':'close')+'</span></div>';
  const contribution=({id,action,n})=>'<div class="line">'+icon(id)+t(id)+'<span>'+t(action,{n})+'</span></div>';
  const result=$('result');
  result.className=r.success?'won':'loss';
  result.innerHTML='<div class="scene"></div><div class="summary">'+
    '<div class="outcome"><div class="kicker">Tribola · '+clockText(s.battle.t)+'</div>'+
    '<h2>'+t(r.title)+'</h2>'+t(r.detail)+'</div>'+
    '<div class="stats">'+stat(r.held,'held')+stat(r.us.dead,'dead')+stat(r.scattered,'fled')+'</div>'+
    '<div>'+objective('viriato',r.safe,r.safe?'survived':'fell')+objective('velites',r.broken,r.broken?'met':'unmet')+'</div>'+
    '<div class="deeds">'+r.groups.map(contribution).join('')+'</div>'+
    '<div>'+button('again',icon('again')+t('again'),'primary')+button('next',t('next')+icon('march'),'secondary')+'</div></div>';
  result.hidden=false;result.scrollTop=0;
}
function copyReport(){
  const text=JSON.stringify({...s.report().data,trial:'tribola-v2',score:historyOf.recap(s),ordersLog:s.battle.log.filter(e=>e.side==='lusitanos')});
  const show=()=>{
    if(!menuOpen()||phase!=='end')return;
    const area=$('settings').querySelector('textarea')||document.createElement('textarea');
    area.value=text;$('settings').append(area);area.select();
  };
  if(!navigator.clipboard)return show();
  navigator.clipboard.writeText(text).then(()=>{
    const b=$('settings').querySelector('[data-key=copy]');if(b)b.textContent=t('copied');
  }).catch(show);
}
function withdraw(){
  if(!s.order({type:'retirar-bando'}).ok)return;
  phase='exit';paused=false;speed=0;moment=0;choose(null);
  pointer=ghost=null;audio.play('exit');
}
function giveSignal(){
  if(!signal(s,focus))return;
  phase='fight';choose(active(find(s,'viriato'))?'viriato':allies(s)[0]?.id);
  speed=0;paused=false;
  const surprise=s.stats.signalSurprised>0;
  for(const g of foes(s))view.send(g.disorderT>0?'signal':'alert',g);
  for(const g of allies(s))if(g.id!=='viriato')view.send('move',g);
  audio.play(surprise?'signal':'alert');
  message(surprise?'surprise':'noticed',surprise?'good':'bad',2100);
}
function handleEvent(e) {
  historyOf.record(e);
  if(!e.group)return;
  const g=find(s,e.group);
  if(!g)return;
  const ours=g.side==='lusitanos';
  if(e.type==='salva'){
    view.send('salva',g,find(s,e.target));audio.play('salva');
  }else if(e.type==='baixas'||e.type==='carga'){
    view.send('hit',g);audio.play('hit');
  }else if(e.type==='saiu'&&g.left==='retirou'){
    view.send('move',g);audio.play('select');
  }else if(['quebrou','destruido'].includes(e.type)){
    view.send(ours?'alert':'break',g);
    if(ours){
      audio.play('alert');
      message(g.id==='viriato'?'leaderLost':e.type,'bad',2400,{unit:t(g.id)});
    }else{
      audio.play('break');
      if(phase==='fight'){
        if(g.id==='velites')pressed=false;
        // A short, playable breath. The player can still issue every command.
        moment=6;speed=0;debt=0;
        message(g.id==='velites'?'ambushed':'secondary','good',2200);
      }
    }
  }else if(['apoio','segura','cerra','persegue'].includes(e.type) && !notice && !moment){
    message(e.type,'',1300);
  }
}
function tick(){
  const wasReady=ready();
  for(const e of s.tick())handleEvent(e);
  dirty=true;
  if(s.battle.over){
    phase='end';pointer=ghost=null;paused=false;
    report();audio.play(score(s).success?'win':'loss');return;
  }
  if(!active(find(s,focus)) && foes(s).length){
    const targets=foes(s);
    focus=(targets.find(g=>g.id==='retaguarda')||targets[0]).id;
  }
  if(phase==='wait'){
    if(!alert && s.columnAlerted()){
      alert=true;audio.play('alert');
      for(const g of foes(s))view.send('alert',g);
    }
    if(!wasReady && ready()){audio.play('bend');view.send('move',find(s,focus))}
    return;
  }
  if(phase==='fight' && selected && !active(find(s,selected)) && allies(s).length){
    selected=allies(s)[0].id;
  }
}
function pace() {
  if(speed)return speed;
  if(phase==='wait'){
    const d=distance();
    if(alert)return 1;
    return d>16?7:d>6?3:d>=-6?1:4;
  }
  if(phase==='exit')return 4;
  return moment>0?.16:1;
}
function feedback(r) {
  if(paused)return ['paused'];
  if(notice)return [notice.key,notice.kind,notice.args];
  if(phase==='plan'){
    const n=allies(s).filter(a=>!a.hidden).length;
    if(n)return ['unsafe','bad',{n},'alert'];
    if(selected)return ['position','good',{unit:t(selected)},'cover'];
    return ['drag'];
  }
  if(phase==='wait')return alert?['alert','bad',{},'alert']:['wait'];
  if(phase==='exit')return ['exitTip'];
  if(!r.safe)return ['leaderLost','bad'];
  if(r.broken)return [r.extra?'secondary':'ambushed','good',{},'check'];
  return [selected==='viriato'?'moveHint':'choose'];
}
function combatOrders(g) {
  const action=g.engaged?'melee':({retirar:'withdraw',atacar:'attack',mover:'move',manter:'halt'})[g.order.type]||'halt';
  const status=t(action)+(g.id==='viriato'?' · '+Math.ceil(health()*100)+'%':'');
  return '<div class="group">'+icon(g.id)+'<div>'+t(g.id)+'<span>'+status+'</span></div></div>'+
    button('hold',icon('hold')+t('hold'),'minor')+button('back',icon('back')+t('back'),'minor');
}
function render(){
  dirty=false;
  if(main.dataset.phase!==phase){
    main.dataset.phase=phase;
    if(!matchMedia('(prefers-reduced-motion: reduce)').matches)
      $('orders').animate([{opacity:0,transform:'translateY(4px)'},{opacity:1,transform:'translateY(0)'}],{duration:270});
  }
  $('controls').inert=$('field').inert=phase==='end'||menuOpen();
  $('result').inert=menuOpen();
  const menuKey=menuOpen()?'close':activePhase()&&!paused?'pause':'menu';
  update('menu',icon(menuKey));$('menu').setAttribute('aria-label',t(menuKey));
  update('sound',icon(audio.enabled?'sound':'mute'));$('sound').setAttribute('aria-label',t(audio.enabled?'soundOff':'soundOn'));
  if(phase==='end')return;
  const r=score(s), planning=phase==='plan', fighting=phase==='fight', exit=phase==='exit';
  const [key,kind='',args,symbol]=feedback(r);
  update('feedback','<span class="'+kind+'">'+(symbol?icon(symbol):'')+t(key,args)+'</span>');
  for(const [id,n,mark] of [['us',r.held,'viriato'],['them',foes(s).reduce((n,a)=>n+a.men,0),'hold']]){
    const before=Number($(id).textContent);
    update(id,icon(mark)+n);
    if(before>n && !matchMedia('(prefers-reduced-motion: reduce)').matches){
      const color=id==='us'?'#ff7850':'#ffdc84';
      $(id).animate([{color,transform:'scale(1.22)'},{transform:'scale(1)'}],{duration:560,easing:'ease-out'});
    }
  }
  $('location').setAttribute('aria-label','Tribola · '+t('count')+' · '+$('us').textContent+' / '+$('them').textContent);
  map.setAttribute('aria-label',t('board'));
  const goal=!r.safe?'leaderLost':r.held<objective?'short':r.broken?'need':'goal';
  update('goal',t(goal));$('goal').className=r.broken && r.safe?'accent':'';
  if(planning)update('time','');
  else {
    if(!$('clock'))update('time',button('speed','<span id="clock"></span><span id="rate"></span>','',t('speed')));
    update('clock',clockText(s.battle.t));update('rate',moment>0?'':pace()+'×');
  }
  let orders='', bar='';
  if(paused){
    orders=fighting?combatOrders(find(s,selected)):exit?'<div class="context">'+t('exit')+'</div>':
      button('withdraw',icon('retreat')+t('retreat'),'press');
    bar=button('resume',t('resume'),'primary');
  }else if(planning){
    orders=button('prior',icon('prior'),'chevron',t('prior'))+
      button('after',icon(plan)+t(plan),'preset')+button('after',icon('after'),'chevron',t('after'));
    bar=button('march',t('march')+icon('march'),'primary');
  }else if(fighting){
    const g=find(s,selected);
    const press=foes(s).find(g=>g.id===focus);
    if(r.broken && !r.extra && !pressed && press)
      orders=button('press-'+press.id,icon('advance')+t('focus',{unit:t(press.id)}),'press');
    else if(g && active(g))orders=combatOrders(g);
    bar=button('withdraw',icon('retreat')+t('retreat'),r.broken?'primary':'primary subdued');
  }else if(exit){
    orders='<div class="context">'+t('arrived',{n:r.us.withdrawn})+'</div>';
    bar='<div class="context">'+icon('retreat')+t('exit')+'</div>';
  }else{
    const live=ready();
    const label=alert?t(focus):live?t('ready',{unit:t(focus)}):distance()<-5?t('late'):t('timing',{unit:t(focus),d:Math.max(0,distance())});
    orders=button('target',icon(focus)+label,'context '+(live?'good':alert?'bad':''));
    bar=button('signal',icon('signal')+t('signal'),'primary'+(live?' ready':''));
  }
  update('orders',orders);update('bar',bar);
}
function frame(now){
  const dt=Math.max(0,Math.min(.15,(now-previous)/1000));previous=now;
  const running=()=>activePhase() && !menuOpen() && !paused && !document.hidden;
  if(running()){
    moment=Math.max(0,moment-dt);
    if(phase==='wait'&&!alert && (beat-=dt)<=0){
      beat=ready()?.62:.88;audio.play('step');
    }
    debt+=dt*pace();
    while(debt+1e-8>=DT && running()){debt-=DT;tick()}
  }else debt=0;
  if(notice && now>=notice.until){notice=null;dirty=true}
  if(dirty)render();
  // Save battery on the static planning view. Keep motion fluid during play and touch.
  if(phase!=='end' && !menuOpen() && (activePhase() || pointer || now-lastPaint>=32)){
    view.draw(s,{selected,focus,phase,ghost,ready:ready(),hp:health()},now);
    lastPaint=now;
  }
  requestAnimationFrame(frame);
}
function act(key){
  audio.unlock();
  if(key==='menu'){
    if(activePhase() && !paused && !menuOpen()){
      paused=true;pointer=ghost=null;render();
    }else toggleMenu(!menuOpen());
    return;
  }
  if(key==='sound')audio.toggle();
  else if(key==='copy')return copyReport();
  else if(key==='lang'){
    i18n.setLocale(i18n.locale==='en'?'pt-PT':'en');urlState();notice=null;
    menu();if(phase==='end')report();
  }else{
    toggleMenu(false);
    if(key==='again'||key==='next')reset(key==='next');
    else if(key==='march'){phase='wait';choose(null);audio.play('step');beat=.85}
    else if(key==='resume'||key==='close')paused=false;
    else if(key==='speed'){speed=speed===1?2:speed===2?5:speed===5?0:1;moment=0}
    else if(key==='signal')giveSignal();
    else if(key==='withdraw')withdraw();
    else if(key.startsWith('press-')){
      focus=key.slice(6);pressed=true;moment=0;
      for(const g of allies(s))if(g.id!=='viriato')s.order({type:'atacar',group:g.id,target:focus});
      if(active(find(s,'viriato')))choose('viriato');
      view.send('move',find(s,focus));audio.play('signal');
    }else if(key==='target'){
      const ids=foes(s).map(g=>g.id);
      if(ids.length)focus=ids[(ids.indexOf(focus)+1)%ids.length];
      audio.play('select');
    }else if(key==='prior'||key==='after'){
      const ids=Object.keys(plans);
      const n=plan==='custom'?(key==='prior'?0:-1):ids.indexOf(plan);
      plan=ids[(n+(key==='prior'?-1:1)+ids.length)%ids.length];
      band=deploy(plan);s=create(seed,band);choose(null);audio.play('select');
    }else if(key==='hold'||key==='back'){
      const g=find(s,selected);
      if(key==='back')fallback(s,g);
      if(key==='hold')s.order({group:selected,type:'manter'});
      view.send('move',g);audio.play('select');
    }
  }
  render();
}
document.addEventListener('click',e=>{
  const b=e.target.closest('button');
  if(b&&!b.disabled)act(b.dataset.key||b.id);
});
document.addEventListener('visibilitychange',()=>{
  if(document.hidden && activePhase()){paused=true;pointer=ghost=null;dirty=true}
  previous=performance.now();
});
map.addEventListener('pointerdown',e=>{
  if(!e.isPrimary || phase==='end'||phase==='exit')return;
  audio.unlock();map.setPointerCapture(e.pointerId);
  const {g}=view.hit(e.offsetX,e.offsetY);
  if(g?.side==='lusitanos' && active(g) && phase!=='wait'){
    choose(g.id);audio.play('select');if(phase==='fight' && score(s).broken)pressed=true;
  }
  pointer={id:e.pointerId,x:e.offsetX,y:e.offsetY,phase};
});
map.addEventListener('pointermove',e=>{
  if(!pointer || e.pointerId!==pointer.id||!selected||phase!==pointer.phase)return;
  if(Math.hypot(e.offsetX-pointer.x,e.offsetY-pointer.y)>9)
    ghost={u:e.offsetX,v:e.offsetY,id:selected,plan:phase==='plan'};
});
map.addEventListener('pointercancel',()=>pointer=ghost=null);
map.addEventListener('pointerup',e=>{
  if(!pointer||pointer.id!==e.pointerId||phase!==pointer.phase)return;
  const drag=Math.hypot(e.offsetX-pointer.x,e.offsetY-pointer.y)>9;
  pointer=ghost=null;
  const {x,y,g}=view.hit(e.offsetX,e.offsetY);
  if(!drag && g && active(g)){
    if(g.side==='lusitanos')return;
    focus=g.id;audio.play('select');dirty=true;
    if(phase==='fight'){
      s.order({group:selected,type:'atacar',target:focus});pressed=true;
      view.send('move',g);message('focus','good',1200,{unit:t(focus)});
    }else message('target','good',1100,{unit:t(focus)});
    return;
  }
  if(!selected)return;
  if(phase==='plan'){
    if(!place(band,selected,x,y))return message('invalid','bad');
    plan='custom';s=create(seed,band);audio.play('select');
    const moved=find(s,selected);
    view.send(moved.hidden?'move':'alert',moved);
    choose(null);
  }else if(phase==='fight'){
    const p={x:Math.min(160,Math.max(0,x)),y:Math.min(110,Math.max(0,y))};
    const cmd=drag?{group:selected,type:'retirar',...p}:{group:selected,type:'mover',path:[p]};
    if(s.order(cmd).ok){view.send('move',p);audio.play('select');pressed=true;dirty=true}
  }
});
$('result').setAttribute('aria-live','polite');
document.querySelector(".seal").innerHTML=icon("eagle");
reset();render();requestAnimationFrame(frame);
