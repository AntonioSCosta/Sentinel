// Offline indexed-pixel compositor. Reuses Vau's original parts and four looks.
const { PNG }=require('pngjs'), fs=require('node:fs'), crypto=require('node:crypto')
const {draw}=require('../vau_art/figures'), looks=require('../vau_art/looks.json')
const clips=require('./keys.cjs')
const out=__dirname+'/../../assets/motion/'
clips.fallen=clips.death
const exchanges=require('../identity/exchanges.cjs')
clips.defence=[960,true,-1,[...exchanges.cover,...exchanges.recoil]]
clips.recovery=[1200,true,-1,[...exchanges.breath,...exchanges.regroup]]
const rows=Object.keys(clips)
const metadata={cell:[72,56],pivot:[36,53],columns:12,roles:['viriato','lanceiro','legionario','velite'],banks:{cover:['defence',0,6],recoil:['defence',6,6],breath:['recovery',0,6],regroup:['recovery',6,6]},looks:4,clips:{}}
for(let row=0; row<rows.length; row++){
 const key=rows[row], [duration,loop,contact,keys]=clips[key]
 metadata.clips[key]={row,ms:duration,loop,contact,count:keys.length}
}
function paint(name,i,k,ink,b,variant,light,bare=false){
 const disarmed=name==='fallen'
 if(disarmed)name='death'
 const {p,pat,oval,poly,l,pose}=ink
 const {vi,le,sp,head,body,scutum,caetra}=b
 const color=le?'r':b.mid
 const shield=le?scutum:(x,y)=>caetra(x,y,light)
 const isPole=light||sp||name==='thrust'||(vi&&variant===1)
 // Three grounded, foreshortened collapse drawings. Torso, lower limbs,
 // cloak, profile and equipment settle separately.
 if(!k){
   const [hx,hy,shoulder,knee,ankle]=[[-15,14,19,16,10],[-21,20,23,20,13],[-22,22,25,24,16]][i-4]
   if(vi){
     poly('D',hx+3,hy+4,hx-7,27,-3,29,1,26)
     l('Y',hx+2,hy+6,hx-5,26,hx-1,26)
   }
   for(const a of [-3,1]){
     l('k',-3,24+a,5+a,knee+a,ankle+a,27+a,ankle+a+1,24+a)
     l('b',-3,25+a,5+a,knee+1+a,ankle+a,28+a)
     l('n',-1,24+a,5+a,knee+a,9+a,knee+a+2)
     pat(ankle+a-1,24+a,'ddk bbw dbd kdk')
   }
   poly('k',hx+3,hy+3,-2,20,2,27,-10,29,hx+3,hy+7)
   poly(le?'u':color,hx+4,hy+3,-5,21,-1,26,-9,27,hx+4,hy+6)
   l(le?'l':b.hi,hx+5,hy+3,-7,22,-4,23)
   l('O',-6,21,-4,27)
   pose((x,y)=>light&&y>7?[x+hx+y-7,hy+7]:[x+hx,y+hy],()=>head(true))
   l('d',hx+6,shoulder,hx+11,27,0,28)
   l('s',hx+7,shoulder,hx+10,26,-3,28)
   if(!disarmed){
   oval('i',-10,27,le?10:7,3)
   oval((le||light)?'r':'g',-10,26,le?9:6,2)
   l('Y',-15,26,-10,24,-5,25)
   pat(-11,24,'FYD ODb')
   }
   l(isPole?'o':'m',1,28,isPole?30:14,28)
   l('j',isPole?27:4,27,isPole?31:14,27)
   return
 }
 const [x,y,tilt,rx,ry,fx,fy,ex,ey,hx,hy,tx,ty,sx,sy,tail]=k
 const shoulder=x+tilt
 const lunging=['cut','heavy','thrust','throw'].includes(name)
 const loose=bare||disarmed||(name==='recovery'&&i>=6)||name==='flee'||(name==='drop'&&i>=2)
 if(vi){
   const hem=x-(tail<14?22:17)
   poly('D',shoulder-3,y+8,hem,tail-3,hem+2,tail,hem-1,tail+2,x-6,21+y,x-2,16+y)
   poly('O',shoulder-3,y+8,hem+1,tail-3,hem+4,tail,hem+1,tail+1,x-5,18+y)
   poly('Y',shoulder-3,9+y,hem+1,tail-3,hem+5,tail-1,x-8,14+y)
   l('F',shoulder-5,9+y,hem+8,tail-3,hem+2,tail-3)
   l('b',x-6,17+y,hem+6,tail+1)
 }
 function leg(boot,lift,near){
   const hip=x+(near?3:-3), sole=29-lift
   const knee=Math.round((hip+boot)/2)+1+Math.ceil((lift+y)/2)
   const ky=Math.min(27,24+Math.floor(y/2)-Math.ceil(lift*.74))
   poly('k',hip-2,18+y,hip+2,18+y,knee+2,ky,boot+1,sole,boot-2,sole,knee-2,ky+1)
   l(near?'s':'t',hip,19+y,knee,ky,boot,sole-2)
   l(near?'n':'s',hip+1,20+y,knee+1,ky)
   pat(boot-2,sole-4,'hwb dbk wdk dbbd kkdd')
 }
 leg(rx,ry,false)
 leg(fx,fy,true)
 pose((u,v)=>[u+x+Math.round(tilt*Math.max(0,20-v)/12),v+y],body)
 const headX=shoulder+(tilt>=2?1:0)
 pose((u,v)=>[u+headX,v+y],head)
 if(loose){
   const ax=x-10,ay=19+y
   l('t',shoulder-4,10+y,ax,13+y,ax-3,ay)
   l('n',ax,14+y,ax-2,ay)
 }else{
   l('d',shoulder-4,10+y,shoulder-6,16+y,sx,sy)
   l('s',shoulder-4,11+y,shoulder-5,15+y,sx,sy-1)
 }
 const showArm=() => {
   const ax=shoulder+4,ay=10+y
   for(const off of [-1,0,1]){
     l(off===-1?color:'d',ax+off,ay,ex+off,ey)
     l(off===1?'t':'d',ex,ey+off,hx,hy+off)
   }
   l(le?'c':'w',ax,ay,ex,ey)
   l('n',ex,ey-1,hx,hy-1)
   l('s',ex,ey,hx,hy)
   pat(hx-1,hy-1,'fns nts .d.')
 }
 const pole=name==='throw'?(i<4||(i===9&&isPole)):isPole
 if(pole){
   const [a,b]=name==='throw'&&i<4 ? [[19,-7],[21,-4],[20,-2],[21,-3]][i] :
     name==='thrust'&&i>0&&i<8?[tx,ty]:
     (name==='flee'||name==='death'?[16,2]:[10+Math.round((hy-10)/2),-19])
   const X=hx+a,Y=hy+b, back=Math.min(1.02,(30-hy)/Math.max(1,-b))
   const A=hx-Math.round(a*back),B=hy-Math.round(b*back)
   l('d',A,B,X,Y)
   l('h',A,B-1,X,Y-1)
   const neckX=X-Math.round(a*.24),neckY=Y-Math.round(b*.24)
   l('m',neckX-1,neckY-1,X,Y,neckX+1,neckY+1)
   l('W',neckX,neckY-1,X,Y)
 }else if(name!=='throw'||i===9){
   const X=hx+tx,Y=Math.min(29,hy+ty),dx=Math.sign(ty),dy=-Math.sign(tx)
   const ax=hx+Math.round(tx*.62),ay=hy+Math.round((Y-hy)*.62)
   const curve=vi?2:0
   poly('u',hx,hy,ax+dx*curve,ay+dy*curve,X,Y,ax-dx,ay-dy,hx-dx,hy-dy)
   l('l',hx,hy,ax,ay,X,Y)
   l('j',hx+dx,hy+dy,ax+dx*curve,ay+dy*curve,X,Y)
   l('O',hx-dx*2,hy-dy*2,hx+dx*2,hy+dy*2)
   p('F',hx+dx*2,hy+dy*2)
 }
 showArm()
 if(!loose || name==='drop'){
   if((name==='drop'&&i>=3)||(name==='death'&&i>=2)){
     const h=Math.max(1,29-sy)
     oval('k',sx,sy,le?9:6,h)
     oval((le||light)?'r':'g',sx,sy,le?8:5,h-1)
     l('Y',sx-4,sy-1,sx,sy-h,sx+3,sy-1)
     p('F',sx,sy-1)
   }else{
     let ox=sx,oy=sy
     if(le&&!lunging&&['ready','walk','run'].includes(name)){ox+=4;oy=17+y}
     shield(ox,Math.min(oy,le?19:23))
   }
 }
}
// A rallied fighter can move and attack again but never recovers the shield.
// Keep this sparse bank under 4096 px, using the same frame and pivot.
metadata.unshielded=['walk','cut','thrust','throw','hit','stagger']
const bare=new PNG({width:12*72,height:metadata.unshielded.length*3*4*56})
for(const who of metadata.roles){
 const sheet=new PNG({width:12*72,height:rows.length*4*56})
 for(let v=0;v<4;v++)for(const [r,key] of rows.entries()){
   const set=new Set()
   const opts=who==='viriato'?{...looks[0],beard:1,veteran:true}:looks[v]
   clips[key][3].forEach((k,i)=>{
     const frame=draw(who,32,{...opts,paintPose:(...args)=>paint(key,i,k,...args,v,who==='velite')},8)
     if(who!=='viriato' && metadata.unshielded.includes(key)){
       const row=metadata.unshielded.indexOf(key)+((metadata.roles.indexOf(who)-1)*4+v)*metadata.unshielded.length
       const alt=draw(who,32,{...opts,paintPose:(...args)=>paint(key,i,k,...args,v,who==='velite',true)},8)
       PNG.bitblt(alt,bare,0,0,72,56,i*72,row*56)
     }
     const pixels=frame.data
     for(let j=3;j<pixels.length;j+=4){
       if(!pixels[j])continue
       const n=(j-3)/4
       if(n%72===0||n%72===71||n<72||n>=55*72) throw Error([who,key,i,'edge',n])
     }
     set.add(crypto.createHash('sha1').update(pixels).digest('hex'))
     PNG.bitblt(frame,sheet,0,0,72,56,i*72,(v*rows.length+r)*56)
   })
   if(set.size<3)throw Error('Insufficient variation '+key)
 }
 fs.writeFileSync(out+who+'.png',PNG.sync.write(sheet))
}
fs.writeFileSync(out+'unshielded.png',PNG.sync.write(bare))
fs.writeFileSync(out+'motion.json',JSON.stringify(metadata,null,2)+'\n')
fs.writeFileSync(__dirname+'/../../scripts/hybrid/pose_table.gd','# Generated by tools/quality/bake.cjs\nextends RefCounted\nconst DATA = '+JSON.stringify(metadata,null,'\t')+'\n')
console.log(rows.length,'clips per look;',Object.values(metadata.clips).reduce((a,c)=>a+c.count,0),'keys')
