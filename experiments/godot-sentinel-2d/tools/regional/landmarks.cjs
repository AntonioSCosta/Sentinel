// Run with Node 24 + sharp 0.35.5. Original sheet in reading order, four columns.
const sharp = require('sharp'), path = require('node:path')
const out = path.resolve(__dirname, '../../assets/region')
const names = ['oxthraca','sanctuary','dolmen','abandoned','high_refuge','grotto','sacred_grove','hillfort','marching_camp','garrison','burned','granary']
const widths = [88,75,58,77,70,62,81,91,82,86,68,51]
const xs = Array(3).fill([0,362,718,1076,1448])
async function build(){
 for (const [i,name] of names.entries()){
  const row = i>>2, col = i%4, x = xs[row], y = [0,365,728,1086]
  const crop = sharp(path.join(__dirname,'ancient.png')).extract({left:x[col],top:y[row],width:x[col+1]-x[col],height:y[row+1]-y[row]})
  const {data,info} = await crop.resize({width:widths[i],kernel:'lanczos3'}).sharpen({sigma:0.65}).raw().toBuffer({resolveWithObject:true})
  // Pixel cutouts use binary alpha. Drop stray islands left by atlas bleed.
  const seen=new Set(), components=[]
  for(let n=0;n<data.length/4;n++){
    if(seen.has(n)||data[4*n+3]<130) continue
    const queue=[n]
    seen.add(n)
    for(const k of queue) for(const j of [k-1,k+1,k-info.width,k+info.width]){
      if(Math.abs(j%info.width-k%info.width)>1||seen.has(j)||!(data[4*j+3]>=130)) continue
      queue.push(j);seen.add(j)
    }
    components.push(queue)
  }
  const main=new Set(components.sort((a,b)=>b.length-a.length)[0])
  if(main.size<500) throw Error(name)
  for(let j=3;j<data.length;j+=4) data[j]=main.has((j-3)/4)?255:0
  await sharp(data,{raw:info}).trim({threshold:3}).png({palette:true,colours:112,dither:0}).toFile(path.join(out,name+'.png'))
 }
}
build().catch(e=>{console.error(e);process.exitCode=1})
