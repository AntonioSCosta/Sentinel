// Traveller with a shoulder bundle. Two wool dyes and alternating steps.
const { PNG } = require('pngjs')
const fs = require('node:fs')
const image = new PNG({width:56,height:22})
const body=[
'      kkkk',
'     kWWwwk',
'    kWwwbrk',
'    kwwbssk',
'   kkbbbnksk',
'  khhkbbtsk',
' khHhhkbbk',
' khhHhkWwwk',
' khhhhkbwwk',
'  krrkbwbbsk',
'   kbbwwkbsk',
'   krbwwbkk',
'  krbwwbbw k',
'  kbbwwbrwk',
' krbbwbbrwk',
' krrrbbrrrk',
'  kkkkkkkk']
const feet=[['   kbbk ktk','   krk  ktk','  krk    kbk','  kkk    kkkk'],['     ktkbk','    ktkkrk','    kk krk','       kkkk']]
for(let i=0;i<4;i++){
 const palette={k:'261e1d',h:'a16a38',H:'f3c375',r:'553629',b:i<2?'825836':'455655',
  W:i<2?'fff1be':'a9c2ad',w:i<2?'dbb77d':'668e81',s:'e6aa77',t:'aa6946',n:'ffc783'}
 const lines=body.concat(feet[i%2])
 for(const [y,line] of lines.entries())for(const [x,c] of [...line].entries()){
   if(!palette[c]) continue
   const n=(y*56+i*14+x)*4
   image.data.writeUInt32BE(parseInt(palette[c]+'ff',16),n)
 }
}
fs.writeFileSync(__dirname+'/../../assets/region/travellers.png',PNG.sync.write(image))
