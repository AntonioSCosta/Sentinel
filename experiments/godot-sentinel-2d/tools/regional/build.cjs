// Run with Node 24 + sharp 0.35.5. Original sheet in reading order, four columns.
const sharp = require('sharp'), path = require('node:path')
const out = path.resolve(__dirname, '../../assets/region')
const names = ['peak','ridge','hill','cave','castro','camp','fort','market','farm','wheat','vine','shelter']
const widths = [92,96,66,62,90,82,86,62,68,54,49,66]
const xs = [[0,362,724,1084,1448],[0,365,717,1079,1448],[0,364,716,1075,1448]]
async function build(){
 for (const [i,name] of names.entries()){
  const row = i>>2, col = i%4, x = xs[row], y = [0,372,712,1086]
  const crop = sharp(path.join(__dirname,'sheet.png')).extract({left:x[col],top:y[row],width:x[col+1]-x[col],height:y[row+1]-y[row]})
  const {data,info} = await crop.resize({width:widths[i],kernel:'lanczos3'}).sharpen({sigma:0.65}).raw().toBuffer({resolveWithObject:true})
  for (let j=3;j<data.length;j+=4) data[j] = data[j]<130?0:255
  await sharp(data,{raw:info}).trim({threshold:3}).png({palette:true,colours:112,dither:0}).toFile(path.join(out,name+'.png'))
 }
}
build().catch(e=>{console.error(e);process.exitCode=1})
