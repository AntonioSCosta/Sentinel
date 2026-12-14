// Preserve the regular Godot download fallback. Small static files work on
// Web hosts that cap individual downloads or omit Content-Encoding.
const fs = require('node:fs'), z = require('node:zlib')
process.chdir(process.argv[2])
const packed = z.gzipSync(fs.readFileSync('index.wasm'), {level: 8})
const blocks = []
for(let i=0; i<packed.length; i+=1400000){
  const name = 'engine-'+blocks.length+'.bin'
  fs.writeFileSync(name,packed.subarray(i,i+1400000))
  blocks.push(name)
}
const bootstrap = `
GODOT_CONFIG.args=["--","--lang=en"];
if ('DecompressionStream' in window) {
  const request = window.fetch.bind(window);
  const names = ${JSON.stringify(blocks)};
  window.fetch = async (path,...opts) => {
    if (path !== 'index.wasm') return request(path,...opts);
    const message = document.querySelector('#loadtext');
    let ready=0;
    const pieces=await Promise.all(names.map(async name=>{
      const response=await request(name,{signal:AbortSignal.timeout(45000)});
      if(!response.ok) throw Error(name+' / HTTP '+response.status);
      const data=await response.arrayBuffer();
      message.textContent='Sentinel  ·  Motion & terrain  ·  '+(++ready)+' / '+names.length;
      return data;
    }));
    message.textContent='Sentinel  ·  Motion & terrain  ·  Godot 4';
    const body = new Blob(pieces).stream().pipeThrough(new DecompressionStream('gzip'));
    return new Response(body,{headers:{'Content-Type':'application/wasm'}});
  };
}
`
const html=fs.readFileSync('index.html','utf8')
  .replace('const engine = new Engine', bootstrap+'const engine = new Engine')
  .replace(/<img id="status-splash"[^>]+>/,'<strong id="loadtext" style="color:#edd599;text-align:center;font:24px Georgia,serif">Sentinel  ·  Motion & terrain</strong>')
  .replace('</style>','#status{align-items:center;justify-content:center;gap:20px;background:#141813} #status-progress{position:static;width:min(78vw,420px);accent-color:#c99e4f}</style>')
fs.writeFileSync('index.html',html)
