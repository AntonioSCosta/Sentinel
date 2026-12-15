// Oxthraca, editable pixel studies. Rows of 64px cells, origin (32,54).
const {PNG}=require('pngjs'), fs=require('node:fs')
const sheet = new PNG({width:512,height:256})
const palette=('191a1b 252327 333032 433e39 5a5146 716555 8e795b b29466 d9b982 f2d599 '+ // char and oak
 '292c30 393e40 505453 696a61 868376 a49f89 c3b99e e0d5b9 '+ // granite
 '242b21 343d27 4b552f 68713d 899047 abb060 c8bc70 '+ // moss
 '48352b 644830 8f623b b88447 d7aa62 e5bd7c 9a6f69 714953 493c43').split(' ')
let index=0,seed=1
const R=(n)=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return Math.floor(seed*n/4294967296)}
function dot(x,y,c,a=255){
 x=Math.round(x)+32;y=Math.round(y)+54
 if(x<0||x>=64||y<0||y>=64)return
 let n=4*((index%8)*64+x+(Math.floor(index/8)*64+y)*512)
 sheet.data.writeUInt32BE(parseInt(palette[c],16)*256+a,n)
}
function line(x,y,X,Y,c,a){
 const l=Math.max(1,Math.ceil(Math.max(Math.abs(x-X),Math.abs(y-Y))))
 for(let t=0;t<=l;t++)dot(x+(X-x)*t/l,y+(Y-y)*t/l,c,a)
}
function oval(x,y,w,h,c,a){
 for(let dy=-h;dy<=h;dy++){
  let d=Math.round(w*Math.sqrt(1-dy*dy/(h*h)))
  line(x-d,y+dy,x+d,y+dy,c,a)
 }
}
function timber(x,y,X,Y,burnt=false){
 for(let u=-1;u<=1;u++)for(let v=0;v<=2;v++)line(x+u,y+v,X+u,Y+v,1)
 line(x,y+1,X,Y+1,burnt?2:25);line(x,y,X,Y,burnt?4:6)
 line(x,y,(2*x+X)/3,(2*y+Y)/3,burnt?11:7);dot(x,y,8)
}
function stone(x,y,w=6,h=4,base=13){
 x=Math.round(x);y=Math.round(y)
 let a=x-Math.floor(w/2),b=a+w-1,k=Math.min(15,base+R(3)-1)
 for(let i=0;i<h;i++){
  const l=a+(i==0||i==h-1?1:0),r=b-(i==h-1?1:0)
  line(l,y-i,r,y-i,i==0?10:i==h-1?k+2:k)
  if(i>0&&i<h-1){dot(l,y-i,k+1);dot(r,y-i,k-2)}
 }
 dot(b-1,y-1,k-1)
 if(w>=5){dot(a+2,y-h+1,Math.min(17,k+3));dot(a+2+R(w-3),y-2,k-1)}
 if(!R(4))line(a,y-1,a+R(3),y-1,20)
}
function tuft(x,y,h=5){
 for(let i=0;i<8;i++){
  let u=x+R(4)-2,v=u+R(7)-3,z=y-1-R(h)
  line(u,y,v,z,18+R(3));dot(v,z,21+R(3))
 }
}
function ruin(id,fn){index=id;seed=1231+id*173;fn()}
function chips(x,y,count,rx,ry){
 for(let i=0;i<count;i++){
  let u=x+R(2*rx+1)-rx,v=y+R(2*ry+1)-ry
  if(i%3==0)stone(u,v,3+R(3),3,12)
  else {line(u,v,u+1,v,3,200);dot(u,v-1,13+R(3))}
 }
}
function house(style){
 let rad=18
 oval(0,-1,22,9,1,136);oval(0,-3,20,10,3);oval(0,-3,17,8,5)
 for(let j=0;j<68;j++)dot(R(25)-12,R(10)-9,4+R(3))
 // Heights of the rear and front courses. The break in the near wall is the entrance.
 const skyline=[
 [4,5,5,4,4,5,4,4,5,5,4,5,4,5,4,0,0,5,5,5,4,4],
 [2,3,3,2,2,3,4,3,2,1,0,1,2,1,0,0,0,1,2,1,2,1],
 [3,4,3,4,4,4,3,4,3,2,3,2,2,1,0,0,0,3,4,3,3,3],
 [2,3,3,3,1,2,3,2,2,0,1,1,2,2,1,0,0,1,1,2,3,2],
 [1,2,1,0,0,2,1,2,2,1,2,2,1,0,0,0,1,2,1,2,0,1],
 [2,1,2,1,2,2,0,1,1,0,2,1,2,1,2,0,0,1,0,1,2,1]][style]
 for(let side of [0,1]){
  if(side){
   if(style===0){oval(1,-2,7,5,1);timber(-4,4,-5,-11);timber(6,4,7,-10)}
   if(style===2||style===3){timber(-15,-12,9,0,true);timber(-7,1,16,-14);timber(-11,-15,6,-5);timber(13,1,4,-3,true)}
   if(style>=4)chips(-6,-3,7,5,3)
  }
  for(let floor=0;floor<5;floor++)for(let j of [0,10,1,9,2,8,3,7,4,6,5]){
   let i=11*side+j
   if(skyline[i]<=floor)continue
   let angle=Math.PI*(i+.48+(floor%2)*.24)/11
   const x=-rad*Math.cos(angle),y=-3-9*Math.sin(angle)-floor*3
   stone(x,y,5+Math.round(Math.abs(Math.sin(angle))*2),5,side?13:12)
   if(skyline[i]==floor+1&&R(4)==0)tuft(x,y-3,3)
  }
 }
 if(style===0||style===2){
  // Broken, layered thatch. Exposed rafters on the east wall.
  const tip=style? -7:0
  for(let i=-19;i<=19;i+=6)timber(tip,-41,i,-18+Math.round(4*Math.cos(i/11)),i>5)
  for(let rank=0;rank<3;rank++){
   let r=22-6*rank
   for(let dx=-r;dx<=r;dx++){
    let x=dx+tip*rank*.32
    if(style==2&&x>4-rank*2+R(3))continue
    if(style===0&&rank==0&&dx>6&&dx<15)continue
    let y=-19-rank*8+Math.round((6-rank)*Math.sqrt(1-dx*dx/r/r))+R(3)
    let X=x+(tip-x)*.47,Y=y-11
    line(x,y+2,X,Y,1);line(x,y+1,X,Y,25)
    line(x,y,X,Y,[5,6,26,27,7][R(5)])
    line(x,y,X*.34+x*.66,y-3,R(4)?7:8)
    if(R(4)==0)dot(x,y+1,6)
   }
  }
  timber(tip-4,-39,tip+3,-40,true)
 }
 chips(12,4,11,7,3);chips(-14,3,8,6,4)
 tuft(-18,3);tuft(17,5);tuft(-9,6,3)
}
for(let i=0;i<6;i++)ruin(i,()=>house(i))
ruin(6,()=>{
 for(let z=0;z<7;z++){
  for(let i=0;i<17;i++){
   let a=i*Math.PI*2/17+.16*(z%2)
   if(z===2&&i===0)oval(0,-9,10,6,1)
   if((i>8&&i<14&&z>2)||(i>=14&&z>=5)||(i===3&&z>=5))continue
   stone(-12*Math.cos(a),-2-6*Math.sin(a)-3*z,6,5,z>3?14:12)
  }
 }
 for(let x of [-10,-6,5,9])stone(x,5,6,4)
 tuft(-10,6);tuft(11,5);tuft(-6,-23,3)
})
ruin(7,()=>{
 oval(0,-1,13,6,2);oval(0,-2,9,4,11)
 for(let i=0;i<30;i++)dot(R(14)-7,R(6)-5,10+R(5))
 timber(-5,-4,4,0,true);timber(-1,0,5,-4,true)
 for(let i=0;i<14;i++){let a=Math.PI*i/7;stone(11*Math.cos(a),6*Math.sin(a),5,4,12)}
})
for(const [i,rot] of [.9,-.9,.2,-.2,-.4,.4].entries())ruin(i+8,()=>{
 const height=[[1,2,3,3,2,2,2],[3,3,3,2,2,1,0],[2,2,1,0,0,2,3],[2,1,1,2,3,3,2],[2,3,2,1,2,1,2],[1,1,2,2,3,3,3]][i]
 for(let rank=0;rank<3;rank++)for(let j=0;j<7;j++){
  const k=rot<0?6-j:j, u=k*4.8-14+rank%2
  if(rank>=height[k]) continue
  const x=u*Math.cos(rot),y=u*Math.sin(rot)*.8-3-rank*3
  stone(x,y,6,5);if(!R(3))tuft(x,y-3,3)
 }
 if(i===3||i===5)for(let k=0;k<3;k++)stone(14-k,3*k-3,5,5)
 chips(-7,2,6,6,4);chips(7,3,5,6,3);tuft(-9,4)
})
for(let i=0;i<2;i++)ruin(i+14,()=>{
 if(!i){timber(-9,-3,10,1,true);stone(3,5,9,3)}
 else {timber(-2,-21,2,-3,true);stone(3,-9,7,4)}
 for(let side of [-1,1]){
  const x=i?0:15*side,y=i?side*12-9:1
  for(let j=0;j<(side<0?5:3);j++){
   stone(x-3,y-3*j,6,5);stone(x+3,y-3*j,6,5,12)
   if(j===0)chips(x,y+1,6,4,2)
  }
  timber(x-3,y-5,x-3,y-(side<0?21:15))
  tuft(x+3,y+1)
 }
})
ruin(16,()=>{for(let x of [-9,7])stone(x,3,7,6)
 for(let i=0;i<6;i++)timber(-11+i%2,-12+2*i,9+R(4),-12+2*i)
 for(let i=0;i<15;i++)dot(R(14)-6,R(8)-10,9)
 tuft(10,4)})
ruin(17,()=>{oval(0,-2,12,6,1);for(let i=0;i<3;i++){stone(-7,-3*i,7,5,11);stone(0,-4-3*i,8,5,11)}
 chips(6,1,6,4,2);timber(-2,1,7,-6,true);stone(7,-4,5,5,11);tuft(-9,3)})
ruin(18,()=>{for(let i=0;i<4;i++)timber(-11,-6-i*2,8,-4-i*2)
 timber(4,-2,13,3);timber(3,-5,9,-14,true)
 for(let c of [2,6,1])oval(-5,-3,8-c%2,c===1?5:6,c)
 for(let i=0;i<6;i++)line(-5,-3,-5+6*Math.cos(i*1.05),-3+5*Math.sin(i*1.05),7)
 stone(-5,-2,4,4);tuft(6,0)})
ruin(19,()=>{for(let i=0;i<4;i++)for(let j=0;j<4-i;j++)stone(-5+i*2+j*3,2-i*3,5,4)})
ruin(20,()=>{for(let t of [[-2,1,3,-16],[2,-14,-13,-26],[1,-10,15,-18],[-3,1,3,-19],[1,-19,8,-28],[-8,-22,-9,-31]])timber(...t)
 for(let [x,y] of [[-13,-28],[7,-30],[-5,-34],[13,-21],[-13,-22]]){
  oval(x,y,9,6,18)
  for(let i=0;i<45;i++){let u=x+R(15)-7,v=y+R(10)-6;oval(u,v,2,1,19+R(4));if(!R(9))dot(u,v,28)}
 }tuft(-4,3);tuft(5,2)})
ruin(21,()=>{for(let i=0;i<4;i++){let x=i*7-11,h=[12,21,5,17][i]
 for(let j=0;j<h;j++){line(x-4,-j,x+3,-j,11);line(x-3,-j,x,-j,13);dot(x+1,-j,14);if(!R(4))dot(x-3,-j,15)}
 stone(x,-h+2,8,4,14);tuft(x,1)
}})
ruin(22,()=>{for(let i=0;i<7;i++)stone(-13+i*4,R(4),5,4,12)})
ruin(23,()=>{chips(-2,1,20,14,4);tuft(8,3);tuft(-12,1)})
for(let i=0;i<8;i++)ruin(24+i,()=>{
 for(let j=0;j<320;j++){
  let x=R(48)-24, y=R(16)-8
  if(x*x+6*y*y>510)continue
  line(x,y,x+R(6),y,[3,4,5,6,18,19,20][R(7)],50+R(72))
 }
 for(let j=0;j<5;j++){let x=R(40)-20,y=R(10)-5
  if(i%3===0)stone(x,y,4,3,12)
  else if(i%3===1)tuft(x,y,2+R(4))
  else line(x,y,x+R(5),y-1,R(2)?7:20,180)
 }
})
fs.writeFileSync(__dirname+'/../../assets/oxthraca/courses.png',PNG.sync.write(sheet))
