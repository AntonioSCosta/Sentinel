import { makeRng } from '../../src/campaign/rng.js';
import { ROAD, WOODS, ROCKS, STREAM, EXITS } from '../../src/tactical/proto/field.js';
import { find } from './scenario.js';

const symbols = {
  lobos:'M2 3L8 6L12 4L16 6L22 3L20 12L17 18L12 22L7 18L4 12ZM6 10L10 12L8 13ZM18 10L14 12L16 13ZM10 17L14 17L12 20Z',
  javalis:'M1 15L4 10L3 6L9 8L12 5L19 6L23 10L22 16L17 14L15 17L10 17L4 20ZM2 19L7 17L8 13L10 19L6 21ZM7 11L10 11L8 13Z',
  viriato:'M12 1L15 8L22 8L17 13L19 21L12 17L5 21L7 13L2 8L9 8Z',
  fundeiros:'M3 2L5 2L10 14L14 14L19 2L21 2L16 17L12 22L8 17ZM9 10A3 3 0 1 1 15 10A3 3 0 1 1 9 10Z',
  velites:'M2 12L12 2L22 12L12 22ZM7 12L12 17L17 12L12 7Z',
  vanguarda:'M3 2L21 2L20 16L12 22L4 16ZM11 4L11 18L13 18L13 4Z',
  retaguarda:'M3 2L21 2L20 16L12 22L4 16ZM6 8H18V10H6Z',
};
export const icon = id => '<svg viewBox="0 0 24 24" fill="currentColor" fill-rule="evenodd" aria-hidden="true"><path d="'+symbols[id]+'"/></svg>';
const emblems = Object.fromEntries(Object.entries(symbols).map(([k,v])=>[k,new Path2D(v)]));
const tau = Math.PI*2;
function dot(c,x,y,r,color) {
  c.fillStyle=color; c.beginPath(); c.arc(x,y,r,0,tau); c.fill();
}
function line(c,a,b,color,width=1) {
  c.lineWidth=width; c.strokeStyle=color; c.beginPath(); c.moveTo(...a); c.lineTo(...b); c.stroke();
}
function path(c,pts,color,width) {
  c.beginPath(); for(const p of pts) c.lineTo(...p);
  c.lineWidth=width; c.strokeStyle=color; c.stroke();
}

// The road runs east (up). Decoration is drawn once with its own random stream.
// Map annotations, scrub, exits and badges all use the same metre transform.
function landscape(c,w,h,project) {
  const {range:r,pick} = makeRng(1207);
  const k = Math.min(w/110,h/160);
  c.lineJoin='round'; c.lineCap='round';
  c.fillStyle='#96905d'; c.fillRect(0,0,w,h);
  function wash(x,y,size,color) {
    const grad=c.createRadialGradient(x,y,0,x,y,size);
    grad.addColorStop(0,color); grad.addColorStop(1,'transparent');
    c.fillStyle=grad;c.fillRect(x-size,y-size,size*2,size*2);
  }
  for(let i=0;i<175;i++) wash(r(0,w),r(0,h),r(8,38)*k,pick(['#e4b97455','#56664466','#384e4166','#b29b5660']));
  for(let i=0;i<33;i++) {
    const x=i%2?r(-.05,.20)*w:r(.77,1.08)*w,y=r(0,h);
    wash(x,y,k*r(10,26),'#182d28bd');
    for(let j=1;j<=6;j++) {
      const curve=[];
      for(let a=0;a<tau+.1;a+=.08) {
        const d=(j*2+Math.cos(a*4+i)*.76+Math.sin(a*7+j*.4)*.36)*k;
        curve.push([x+d*Math.cos(a),y+1.35*d*Math.sin(a)]);
      }
      path(c,curve,'#dfce921b',.8);
    }
  }
  for(let i=0;i<Math.floor(w*h/6);i++){
    const x=r(0,w),y=r(0,h);
    line(c,[x,y],[x+r(-1,1),y-r(.2,2)],pick(['#fdda9231','#192c243d','#fbebbe21','#1b211a21']),r(.3,1.5));
  }
  const route=ROAD.map(project), water=STREAM.map(project);
  for(const [color,width] of [['#172d2980',8],['#cab075',5.7],['#3e5b54',5],['#53938c',3.3],['#85bab0',1.8]])
    path(c,water,color,k*width);
  for(const [color,width] of [['#463d2366',10],['#695837',6.6],['#b28e56',6],['#d7b681',4.6],['#c09e68',2.2]])
    path(c,route,color,k*width);
  for(let i=0;i<850;i++) {
    const n=1+Math.floor(r(0,route.length-1)),p=route[n-1],q=route[n],t=r(0,1);
    dot(c,p[0]+(q[0]-p[0])*t+k*r(-3,3),p[1]+(q[1]-p[1])*t,k*r(.1,.45),pick(['#62533272','#f8dfaa90']));
  }
  // Individually shaded tree crowns and granite ridges.
  function tree(x,y,s){
    dot(c,x+s*.42,y+s*.72,s*1.14,'#10231d83');
    dot(c,x,y,s,'#172d23');
    const light=pick(['#6e803c','#748d4a','#526d38','#8e934c']);
    for(let a=0;a<tau;a+=1.2) {
      const u=x+Math.sin(a)*s*.54,v=y+Math.cos(a)*s*.54;
      dot(c,u,v,s*.56,'#243f29'); dot(c,u-s*.09,v-s*.17,s*.42,light);
      dot(c,u-s*.17,v-s*.32,s*.18,'#c7bf7088');
    }
    dot(c,x,y,s*.64,'#3b5c2e');dot(c,x-s*.18,y-s*.28,s*.43,light);
  }
  for(let i=0;i<260;i++){
    const x=i%2?r(-.02,.16):r(.82,1.04);
    tree(x*w,r(0,h),k*r(.6,2.1));
  }
  for(const grove of WOODS) {
    const [x,y]=project(grove);
    wash(x,y,k*grove.r*1.55,'#163523');
    const trees=Array.from({length:Math.round(grove.r*5.7)},()=>{
      const a=r(0,tau), d=Math.sqrt(r(0,1))*grove.r*.97;
      const [u,v]=project({x:grove.x+Math.cos(a)*d,y:grove.y+Math.sin(a)*d});
      return [u,v,r(1.35,2.55)*k];
    });
    for(const args of trees.sort((a,b)=>a[1]-b[1])) tree(...args);
  }
  for(const rock of [...ROCKS,...[20,48,70,126,150].map((x,i)=>({x,y:[10,85,5,21,79][i]}))]){
    const [x,y]=project(rock);
    for(let j=0;j<20;j++){
      const u=x+r(-5,5)*k,v=y+r(-7,7)*k,d=r(.7,3.8)*k;
      for(const [color,pts] of [
        ['#35382caa',[[0,0],[1,.1],[1.3,1.3],[.2,1.6],[-.9,.9]]],
        ['#716e55',[[-1,.6],[-.3,-1],[.85,-.5],[1,.6],[.1,1]]],
        ['#b2aa87',[[-1,.6],[-.3,-1],[.85,-.5],[.2,-.1]]],
        ['#d3c7a6',[[-.3,-1],[.85,-.5],[0,-.52]]]]){
        c.beginPath();for(const [a,b] of pts)c.lineTo(u+a*d,v+b*d);
        c.fillStyle=color;c.fill();
      }
    }
  }
  const shade=c.createRadialGradient(w/2,h/2,.18*Math.min(w,h),w/2,h/2,.62*Math.max(w,h));
  shade.addColorStop(0,'#00000000');shade.addColorStop(1,'#041714bb');c.fillStyle=shade;c.fillRect(0,0,w,h);
  c.setLineDash([6,7]);path(c,route,'#8e3f2aaf',1.6);c.setLineDash([]);
  for(const p of EXITS.lusitanos){
    const [x,y]=project(p), a=p.y?1:-1;
    for(const dx of [0,5])path(c,[[x-a*(10+dx),y-6],[x-a*(4+dx),y],[x-a*(10+dx),y+6]],'#fbe5ae',2);
  }
  c.save();
  c.translate(30,h*.51);c.fillStyle='#ead4a1';c.textAlign='center';c.font='bold 12px Georgia';c.fillText('N',-17,4);
  for(let i=0;i<4;i++){c.rotate(Math.PI/2);path(c,[[0,-12],[3,0],[0,12]],'#e4d39b',1);c.fill()}
  c.restore();
}

export function chart(canvas) {
  const c=canvas.getContext('2d'), paper=document.createElement('canvas');
  let w,h,scale,markers=[],sx,sy,py;
  const project = p => [8+p.y*sy,h-py-p.x*sx];
  function resize(){
    w=canvas.clientWidth;h=canvas.clientHeight;scale=Math.min(2,window.devicePixelRatio || 1);
    py=Math.min(42,h*.13);sx=(h-2*py)/160;sy=(w-16)/110;
    paper.width=canvas.width=w*scale;paper.height=canvas.height=h*scale;
    c.scale(scale,scale);
    const bg=paper.getContext('2d');bg.scale(scale,scale);landscape(bg,w,h,project);
  }
  function draw(s,selected,focus,phase,t,fx) {
    if(w!==canvas.clientWidth || h!==canvas.clientHeight) resize();
    c.drawImage(paper,0,0,w,h);
    const size=Math.max(12,Math.min(w/23,h/25,21)), placing=phase==='plan', combat=phase==='fight';
    if(placing){
      for(const grove of [...WOODS,...ROCKS]){
        const [x,y]=project(grove);
        c.setLineDash([3,4]);c.beginPath();c.ellipse(x,y,sy*grove.r,sx*grove.r,0,0,tau);
        c.strokeStyle='#e3f6b6b0';c.lineWidth=1.2;c.stroke();c.setLineDash([]);
      }
    }
    const a=project({x:76,y:51});
    if(!combat && phase!=='exit') {
      c.setLineDash([3,3]);line(c,[a[0]-23,a[1]],[a[0]+23,a[1]],'#fff4c2',2);c.setLineDash([]);
      for(const i of [-1,1])path(c,[[a[0]+i*22,a[1]-6],[a[0]+i*16,a[1]],[a[0]+i*22,a[1]+6]],'#fff2ad',2.4);
    }
    const groups=s.battle.groups.filter(g=>g.left===null);
    markers=groups.map(g=>{
      const [x,y]=project(g);
      return {g,x,y,u:x,v:y};
    });
    // Push overlapping badges apart, never the units. Keep a leader line to their exact centre.
    for(let pass=0;pass<15;pass++) for(const m of markers){
      for(const n of markers){
        if(m===n)continue;
        const x=m.u-n.u||.01,y=m.v-n.v||.01,d=Math.hypot(x,y),gap=2*size+9;
        if(d<gap){m.u+=x/d*(gap-d)*.5;m.v+=y/d*(gap-d)*.5}
      }
      m.u=Math.max(size+5,Math.min(w-size-9,m.u));m.v=Math.max(size+29,Math.min(h-size-37,m.v));
    }
    for(const {g,x,y,u,v} of markers) {
      const own=g.side==='lusitanos', color=own?'#b9ebc6':'#ffc0a1';
      const target = g.order.target ? find(s,g.order.target) : g.order.path?.[0] ?? (g.order.x!=null?g.order:null);
      if(own && combat && target && target.left==null && !g.engaged){
        c.setLineDash([5,4]);line(c,[x,y],project(target),'#ffedabcc',1.5);c.setLineDash([]);
        dot(c,...project(target),3,'#ffec99');
      }
      line(c,[x,y],[u,v],'#152421',3);line(c,[x,y],[u,v],color,1.3);
      dot(c,x,y,3,'#152421');dot(c,x,y,1.9,color);
    }
    for(const {g,x,y,u,v} of markers) {
      const own=g.side==='lusitanos', r=size, sel=own && selected===g.id;
      const ink=own?'#bdf2d6':'#ffd5ad', base=own?'#144d44':'#8c3027';
      c.save();c.translate(u,v);
      if(sel || (!own && g.id===focus)){
        c.strokeStyle=sel?'#ffe694':'#ffaf84';c.lineWidth=2.3;
        c.beginPath();c.arc(0,0,r+4+Math.sin(t*.004),0,tau);c.stroke();
      }
      c.beginPath();
      if(own)c.arc(0,0,r,0,tau);else c.roundRect(-r*.89,-r*.95,1.78*r,1.9*r,3);
      c.fillStyle=base;c.shadowColor='#080c09';c.shadowBlur=6;c.shadowOffsetY=3;c.fill();
      c.shadowBlur=0;c.shadowOffsetY=0;c.strokeStyle=ink;c.lineWidth=1.4;c.stroke();
      c.save();c.scale(r/16,r/16);c.translate(-12,-12);c.fillStyle=g.id==='viriato'?'#ffdb8a':ink;
      c.fill(emblems[g.id],'evenodd');c.restore();
      dot(c,r*.8,r*.77,8.5,'#12201d');c.fillStyle='#fff5d8';c.font='bold 12px system-ui';c.textAlign='center';
      c.fillText(g.state==='debandada'?'!':g.men,r*.8,r*.77+4);
      if((placing && own && !g.hidden)||g.disorderT>0||g.engaged) {
        dot(c,-r*.75,-r*.8,7.5,g.engaged?'#aa3e25':'#eacd89');c.fillStyle=g.engaged?'#fff':'#3c2914';
        c.fillText(g.engaged?'×':'!',-r*.75,-r*.8+4);
      }
      c.restore();
    }
    for(const e of fx){
      const f=(t-e.at)/500;
      if(f<0||f>1)continue;
      c.save();c.globalAlpha=1-f;
      if(e.to)line(c,project(e.from),project(e.to),'#fff7c0',2);
      else{const [x,y]=project(e.from);dot(c,x,y,6+f*22,'#ff974e99')}
      c.restore();
    }
  }
  return {draw, hit(x,y) {
    const closest=markers.slice().sort((a,b)=>Math.hypot(a.u-x,a.v-y)-Math.hypot(b.u-x,b.v-y))[0];
    return {x:Math.round((h-py-y)/sx),y:Math.round((x-8)/sy),g:closest && Math.hypot(closest.u-x,closest.v-y)<=24 ? closest.g:null};
  }};
}
