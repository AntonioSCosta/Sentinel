import { TUNING } from '../../src/tactical/data.js';
import { ROAD, WOODS, ROCKS, EXITS } from '../../src/tactical/proto/field.js';
import { symbols } from './symbols.js';
import { find, active } from './scenario.js';
import { t } from './text.js';

const emblems = Object.fromEntries(Object.entries(symbols).map(([k,v])=>[k,new Path2D(v)]));
const tau = Math.PI*2;
const limit = (x,lo,hi) => Math.max(lo,Math.min(x,hi));
const dist = (a,b) => Math.hypot(a.u-b.u,a.v-b.v);
const cover = [...WOODS,...ROCKS];
// Horizontal centre of the trail in valley.jpg, in 1024 x 1536 art coordinates.
const trail = [[0,548],[140,542],[250,555],[360,580],[425,574],[510,541],[610,482],
  [690,433],[770,402],[832,401],[910,426],[1020,489],[1100,525],[1180,538],[1320,532],[1536,567]];
function along(points,x) {
  let i=1;
  while (i<points.length-1 && points[i][0]<x) i++;
  const [a,b]=points[i-1],[u,v]=points[i];
  return b+(v-b)*(x-a)/(u-a);
}
const route = ROAD.map(p=>[p.x,p.y]);
const reduce = matchMedia('(prefers-reduced-motion: reduce)');
const ink='#160f08', gold='#ffdc84';
const own = g => g.side==='lusitanos';
const point = p => ({x:p.x,y:p.y});

export function chart(canvas) {
  const c=canvas.getContext('2d');
  let w=0,h=0,top,bottom,unit,r,small,shadow,markers=[],last=0;
  let fx=[];
  const smooth=new Map();
  function resize() {
    w=canvas.clientWidth;h=canvas.clientHeight;
    const dpr=Math.min(2.5,devicePixelRatio || 1);
    canvas.width=w*dpr;canvas.height=h*dpr;
    c.scale(dpr,dpr);
    small=h<405 || w<330;
    const heading=document.getElementById('heading');
    top=heading.offsetTop+heading.offsetHeight+(small?5:12);
    bottom=h-(small?50:68);
    unit=(bottom-top)/160;
    r=limit(Math.min(w/18,(bottom-top)/22),small?13:15,22);
    shadow=c.createLinearGradient(0,0,0,h);
    for(const [p,color] of [[0,'#0b0907f7'],[.11,'#0d0a07db'],[.25,'#0e0a0733'],[.48,'#0f090218'],[.81,'#140c063f'],[.925,'#100d0b80'],[1,'#130f0a']])
      shadow.addColorStop(p,color);
    smooth.clear();
  }
  // Piecewise linear either side of the road. Invert the very same transform for touch.
  function row(x) {
    const v=bottom-x*unit, mid=w*along(trail,1536*v/h)/1024;
    return {v,mid,road:along(route,x)};
  }
  function project(p) {
    const {v,mid,road}=row(p.x);
    return [p.y<road ? mid*p.y/road : mid+(w-mid)*(p.y-road)/(110-road),v];
  }
  function hit(u,v) {
    const x=(bottom-v)/unit,{road,mid}=row(x);
    const y=u<mid ? u*road/mid : road+(u-mid)*(110-road)/(w-mid);
    const target=markers.filter(m=>active(m.g)).sort((a,b)=>dist(a,{u,v})-dist(b,{u,v}))[0];
    return {x:Math.round(x),y:Math.round(y),g:target && dist(target,{u,v})<Math.max(24,r+5)?target.g:null};
  }
  function ring(x,y,r,color,width=1,fill=false,a=0,b=tau) {
    c.beginPath();c.arc(x,y,r,a,b);
    if(fill){c.fillStyle=color;c.fill()}
    else {c.strokeStyle=color;c.lineWidth=width;c.stroke()}
  }
  function line(points,color,width=1) {
    c.beginPath();for(const p of points)c.lineTo(...p);
    c.strokeStyle=color;c.lineWidth=width;c.stroke();
  }
  function glow(x,y,r,color) {
    const light=c.createRadialGradient(x,y,0,x,y,r);
    light.addColorStop(0,color);light.addColorStop(1,'#bb6f0000');
    c.fillStyle=light;c.fillRect(x-r,y-r,2*r,2*r);
  }
  function label(name,x,y,color,align='center') {
    c.save();c.textAlign=align;c.lineJoin='round';
    c.font='600 '+(small?14:17)+'px EB,Georgia,serif';
    const width=c.measureText(name).width;
    x=align==='center'?limit(x,width/2+4,w-width/2-4):x;
    c.shadowBlur=6;c.shadowColor='#080400';c.lineWidth=3.5;c.strokeStyle='#130b06cb';
    c.strokeText(name,x,y);c.fillStyle=color;c.fillText(name,x,y);
    c.restore();
  }
  function ambient(time) {
    c.fillStyle=shadow;c.fillRect(0,0,w,h);
    if(reduce.matches)return;
    for(let i=0;i<34;i++){
      const n=(time*.000085+i*.419)%1;
      const x=w*((i*.618)%1)+Math.sin(n*4+i)*13,y=h*((i*.323)%1)-n*55;
      c.globalAlpha=Math.sin(n*Math.PI)*.52;
      ring(x,y,i%3*.4+.45,'#ffd680',1,true);
    }
    c.globalAlpha=1;
  }
  function coverHints(time) {
    for(const p of cover){
      const [x,y]=project(p);
      const points=[];
      for(let a=0;a<tau+.1;a+=.08)points.push(project({x:p.x+Math.sin(a)*p.r,y:p.y+Math.cos(a)*p.r}));
      glow(x,y,r*1.7,'#f7c23d66');
      c.setLineDash([2,5]);line(points,'#ffecadb0',1.3);c.setLineDash([]);
      ring(x,y,4+Math.sin(time*.004),'#ffdf95',1.2);
    }
  }
  function guides(s,focus,phase,time,ready) {
    const aim=find(s,focus);
    const [x,y]=project({x:76,y:along(route,76)});
    if(phase==='plan' || phase==='wait'){
      const path=[];
      for(let d=Math.max(aim.x,23);d<76;d+=2)path.push(project({x:d,y:along(route,d)}));
      c.setLineDash([2,7]);c.lineDashOffset=-time*.013;
      line(path,'#ffe9b998',1.6);c.setLineDash([]);c.lineDashOffset=0;
      const k=ready?1.4:1;
      glow(x,y,32*k,ready?'#ffc333c0':'#ffb30066');
      c.save();c.translate(x,y);
      const wave=(1+Math.sin(time*.004))*2;
      for(const sign of [-1,1]){
        const a=sign*(12+wave+(ready?16:0));
        if(markers.some(m=>own(m.g) && Math.hypot(m.u-x-a-sign*5,m.v-y)<r+11))continue;
        line([[a+sign*7,-7],[a,0],[a+sign*7,7]],'#301700cd',4.4);
        line([[a+sign*7,-7],[a,0],[a+sign*7,7]],'#ffe698',2.4);
      }
      c.rotate(Math.PI/4);c.fillStyle=gold;c.fillRect(-4,-4,8,8);
      c.strokeStyle='#fff0bbbd';c.lineWidth=1;c.strokeRect(-7,-7,14,14);c.restore();
    }
    if(phase==='exit')for(const p of EXITS.lusitanos){
      const [u,v]=project(p),a=p.y?1:-1;
      glow(u,v,40,'#ffcc6c80');
      for(const d of [6,13])line([[u-a*(d+6),v-6],[u-a*d,v],[u-a*(d+6),v+6]],gold,2);
    }
  }
  function send(key,g,target=null) {
    if(!g || reduce.matches)return;
    fx.push({key,origin:point(g),to:target && point(target),at:performance.now(),
      life:key==='salva'?380:key==='hit'?440:key==='break'?1190:820});
  }
  function animate(now,front) {
    for(const e of fx){
      const age=limit((now-e.at)/e.life,0,1);
      const [x,y]=project(e.origin);
      if(front !== ['salva','hit','break'].includes(e.key))continue;
      c.save();c.globalAlpha=1-age;
      if(e.key==='salva' && e.to){
        const [u,v]=project(e.to);
        const pos=a=>[x+(u-x)*a,y+(v-y)*a-Math.sin(a*Math.PI)*16];
        c.globalAlpha=Math.sin(age*Math.PI);
        for(let j=0;j<3;j++){
          c.translate(2,2);
          line([pos(Math.max(0,age-.16)),pos(age)],'#fff0b5',1.7);
        }
      } else if(e.key==='hit'||e.key==='break'){
        const good=e.key==='break',size=good?66:34;
        if(good){ring(x,y,10+age*size,gold,1.5);glow(x,y,size,'#efa03c8c')}
        for(let j=0;j<(good?22:9);j++) {
          const a=j*2.4,d=12+size*age*(1-(j%4)/7);
          const pos=m=>[x+Math.cos(a)*m,y+Math.sin(a)*m+age*age*10];
          line([pos(d),pos(d+6-age*4)],j%2?'#ffcd70':'#fff1c8',1.6);
        }
      } else {
        const color=e.key==='alert'?'#ff865c':gold;
        const radius=e.key==='signal'?105:44;
        ring(x,y,12+radius*Math.sqrt(age),color,1.7);
        glow(x,y,55,e.key==='alert'?'#e3533399':'#ffd3508a');
      }
      c.restore();
    }
  }
  function layout(s,dt,ghost,lock) {
    const next=s.battle.groups.filter(g=>g.left===null).map(g=>{
      const [x,y]=project(g),prev=g.id===lock?null:smooth.get(g.id);
      // Keep formation order as groups approach each other.
      const u=prev && Math.hypot(x-prev.x,y-prev.y)<42?x+(prev.u-prev.x)*.91:x;
      const v=prev && Math.hypot(x-prev.x,y-prev.y)<42?y+(prev.v-prev.y)*.91:y;
      return {x,y,u,v,g};
    });
    for(let pass=0;pass<14;pass++) {
      for(let i=0;i<next.length;i++){
        const a=next[i];
        for(let j=i+1;j<next.length;j++){
          const b=next[j],d=dist(a,b)||.01,gap=Math.max(42,2*r+11);
          if(d>=gap)continue;
          const dx=(a.u-b.u||.01)/d*(gap-d)*.5,dy=(a.v-b.v)/d*(gap-d)*.5;
          // The marked shield must cross the bend at its true simulation position.
          const k=a.g.id===lock?0:b.g.id===lock?2:1;
          a.u+=dx*k;a.v+=dy*k;b.u-=dx*(2-k);b.v-=dy*(2-k);
        }
        a.u=limit(a.u,r+8,w-r-10);a.v=limit(a.v,top-5,h-r-28);
      }
    }
    for(const m of next){
      const prev=smooth.get(m.g.id);
      if(prev && !reduce.matches){
        const k=1-Math.exp(-dt/(s.battle.tick===0?78:39));
        m.u=prev.u+(m.u-prev.u)*k;m.v=prev.v+(m.v-prev.v)*k;
      }
      smooth.set(m.g.id,{u:m.u,v:m.v,x:m.x,y:m.y});
      if(ghost?.id===m.g.id && ghost.plan){m.u=ghost.u;m.v=ghost.v-24}
    }
    markers=next;
  }
  function badge(m,sel,focus,time,phase) {
    const {g,u,v}=m, ours=own(g),hero=g.id==='viriato',aim=phase!=='exit' && focus===g.id;
    const routed=g.state==='debandada',selected=g.id===sel && phase!=='exit';
    const danger=ours && !g.hidden && phase==='plan';
    const stunned=g.disorderT>0, pulse=Math.sin(time*.004);
    c.save();c.translate(u,v);
    if(routed){c.globalAlpha=.54;c.rotate(.48)}
    if(stunned && !ours && !reduce.matches)c.rotate(-.16+Math.sin(time*.025)*.046);
    if(g.chargeT>0 && ours){
      glow(0,0,r*2.4,'#ffd331b3');
      if(!reduce.matches){
        const kick=1+.1*Math.pow(g.chargeT/TUNING.charge.time,4);
        c.scale(kick,kick);
      }
    }
    if(selected || aim){
      const halo=selected?gold:'#ffb58b';
      glow(0,0,r*2,selected?'#f4af428c':'#ff6c4955');
      for(let i=0;i<4;i++){
        const angle=i*tau/4;
        ring(0,0,r+5+pulse,halo,1.65,false,angle+.26,angle+1.31);
      }
    }
    const edge=c.createLinearGradient(0,-r,0,r);
    edge.addColorStop(0,ours?'#fff1ad':'#ffcb9c');edge.addColorStop(.52,ours?'#be8e46':'#d56942');edge.addColorStop(1,ours?'#f7c979':'#fcc090');
    const base=c.createLinearGradient(0,-r,0,r);
    base.addColorStop(0,ours?(hero?'#896223':'#413422'):'#a43b25');base.addColorStop(1,ours?'#130f0a':'#45130c');
    c.beginPath();
    if(ours)c.arc(0,0,r,0,tau);
    else {
      c.moveTo(-r*.8,-r*.87);c.lineTo(0,-r);c.lineTo(r*.8,-r*.87);
      c.lineTo(r*.78,r*.28);c.quadraticCurveTo(r*.67,r*.66,0,r*1.06);
      c.quadraticCurveTo(-r*.67,r*.66,-r*.78,r*.28);c.closePath();
    }
    c.fillStyle=base;c.shadowColor='#030100';c.shadowBlur=9;c.shadowOffsetY=3;c.fill();
    c.shadowBlur=0;c.shadowOffsetY=0;c.lineWidth=4;c.strokeStyle=ink;c.stroke();c.lineWidth=1.8;c.strokeStyle=edge;c.stroke();
    if(ours)ring(0,0,r-3,'#e1b45c80',.8);
    if(hero && phase==='fight')ring(0,0,r,'#f5cb6b',2.7,false,-Math.PI/2,-Math.PI/2+tau*m.hp);
    c.save();c.scale(r/18,r/18);c.translate(-12,-12);
    c.fillStyle=ours?'#ffe098':'#ffdfb4';c.fill(emblems[g.id],'evenodd');c.restore();
    if(!hero){
      const x=r*.86,y=r*.72;
      ring(x,y,9.1,'#150f09',1,true);ring(x,y,8.85,ours?'#ba8c4c':'#b6654a',1);
      c.textAlign='center';c.font='600 13px system-ui';c.fillStyle='#ffedcd';c.fillText(routed?'!':g.men,x,y+4.4);
    }
    if(stunned && !ours) {
      // The broken rim drains as the simulation recovers its formation.
      const duration = Math.min(1,g.disorderT/TUNING.surprise);
      for(let i=0;i<3;i++)ring(0,0,r+2,'#ffcc6f',2,false,Math.PI+i*1.07,Math.PI+i*1.07+.9*duration);
    }
    if(danger) {
      ring(-r*.76,-r*.74,8,'#e77043',1,true);
      c.fillStyle=ink;c.font='bold 13px system-ui';c.textAlign='center';c.fillText('!',-r*.76,-r*.74+4);
    }
    c.restore();
  }
  function contact(time) {
    // Animate the actual engagements. A glint travels from each attacker
    // towards the gap between the two displaced emblems.
    for(const a of markers){
      if(!a.g.engaged)continue;
      const b=markers.find(m=>m.g.id===a.g.target);
      if(!b)continue;
      const d=dist(a,b)||1,dx=(b.u-a.u)/d,dy=(b.v-a.v)/d;
      const x=a.u+dx*r,y=a.v+dy*r,len=Math.max(2,d-2*r);
      const f=reduce.matches?.5:(time*.0013+a.g.id.length*.21)%1;
      const color=own(a.g)?'#ffe798':'#f77d4e';
      line([[x,y],[x+dx*len,y+dy*len]],'#ffac475f',3);
      if(f<.6){
        const p=f/.6*len/2;
        line([[x,y],[x+dx*p,y+dy*p]],color,2);
      }else{
        const p=(f-.6)/.4,u=x+dx*len/2,v=y+dy*len/2;
        c.globalAlpha=1-p;
        glow(u,v,22,'#ff9e22db');
        for(const sign of [-1,1])line([[u,v],[u-dy*p*14*sign,v+dx*p*14*sign]],color,1.8);
        c.globalAlpha=1;
      }
    }
  }
  function draw(s,{selected,focus,phase,ghost,ready,hp},now) {
    if(canvas.clientWidth!==w || canvas.clientHeight!==h)resize();
    const dt=Math.max(1,Math.min(100,now-last));last=now;
    const time=reduce.matches?0:now, planning=phase==='plan', pre=planning||phase==='wait';
    c.clearRect(0,0,w,h);c.lineCap='round';c.lineJoin='round';
    ambient(time);
    layout(s,dt,ghost,phase==='wait' && Math.abs(find(s,focus).x-76)<25 ? focus:null);
    guides(s,focus,phase,time,ready);
    if(planning && selected)coverHints(time);
    fx=fx.filter(e=>now-e.at<e.life);
    animate(now,false);
    for(const {g,x,y,u,v} of markers) {
      if(phase==='fight' && own(g) && active(g) && !g.engaged){
        const dest=g.order.target ? find(s,g.order.target) : g.order.path?.[0] ?? (g.order.x!=null?g.order:null);
        if(dest && dest.left==null){
          const end=project(dest);
          c.setLineDash([6,6]);c.lineDashOffset=-time*.029;
          line([[x,y],end],'#ffda88b8',1.5);c.setLineDash([]);c.lineDashOffset=0;
          ring(...end,3,gold,1,true);
        }
      }
      if(!planning && Math.hypot(x-u,y-v)>r){
        line([[x,y],[u,v]],'#100901',2.8);line([[x,y],[u,v]],own(g)?gold:'#ed8e66',1);
        ring(x,y,2,own(g)?gold:'#f9885b',1,true);
      }
      if(g.engaged)glow(x,y,26,'#e67628bb');
    }
    for(const m of markers) {
      m.hp=hp;
      badge(m,selected,focus,time,phase);
      const {g,u,v}=m;
      if(!pre || ghost?.id===g.id)continue;
      const tag=own(g)?'#ffefc8':'#ffd6b5';
      if(own(g)){
        const width=small?25:34;
        const clash=markers.some(a=>a!==m && Math.abs(a.u-u)<width+r && Math.abs(a.v-v-r-15)<r+10);
        if(!clash && v+r+21<h)label(t(g.id),u,v+r+(small?16:21),tag);
      }else if(g.id===focus && (planning || g.x<42)){
        for(const dir of [1,-1]){
          const busy=markers.some(a=>a!==m && Math.abs(a.u-u-dir*(r+46))<r+40 &&
            (Math.abs(a.v-v)<r+12 || (own(a.g) && Math.abs(a.v+r+15-v)<18)));
          const edge=u+dir*(r+14+t(g.id).length*(small?7:8));
          if(busy || edge<2 || edge>w-2)continue;
          label(t(g.id),u+dir*(r+14),v+5,tag,dir<0?'right':'left');
          break;
        }
      }
    }
    if(ghost){
      const m=markers.find(m=>m.g.id===ghost.id);
      if(m)line([[m.x,m.y],[ghost.u,ghost.v]],gold,1.6);
      ring(ghost.u,ghost.v,8,gold,1.5);
    }
    if(!pre)contact(time);
    animate(now,true);
  }
  return {draw,hit,send,clear(){smooth.clear();fx=[]}};
}
