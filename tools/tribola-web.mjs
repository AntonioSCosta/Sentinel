// Static, allowlisted export. No project tree, models, manifests or user data.
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { join, resolve, dirname, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../',import.meta.url));
const dest = resolve(process.argv[2] || 'reports/tribola');
const app = 'prototypes/tribola-mobile/';
const visited = new Set();
async function copy(path) {
  if (visited.has(path)) return;
  if (!/^(src\/(tactical|i18n|campaign)\/|prototypes\/tribola-mobile\/)[\w./-]+\.(js|css)$/.test(path) || path.includes('..')) throw Error(path);
  visited.add(path);
  const source = await readFile(join(root,path),'utf8');
  await mkdir(dirname(join(dest,path)),{recursive:true});
  await writeFile(join(dest,path), source, {flag:'wx'});
  for (const [,file] of source.matchAll(/from ['"](\.[^'"]+\.js)['"]/g))
    await copy(relative(root,resolve(root,dirname(path),file)).replaceAll('\\','/'));
}
await copy(app+'play.js');
await copy(app+'screen.css');
const fonts=['cinzel-latin-500-normal','cinzel-latin-700-normal','eb-garamond-latin-400-normal','eb-garamond-latin-600-normal'];
for (const path of [app+'valley.jpg',app+'pass.jpg',app+'fonts-OFL.txt', ...fonts.map(f=>'vendor/fonts/files/'+f+'.woff2')]) {
  await mkdir(dirname(join(dest,path)),{recursive:true});
  await writeFile(join(dest,path),await readFile(join(root,path)),{flag:'wx'});
  visited.add(path);
}
const html = (await readFile(join(root,app,'index.html'),'utf8')).replace('href="screen.css"','href="'+app+'screen.css"').replace('src="play.js"','src="'+app+'play.js"');
await writeFile(join(dest,'index.html'),html,{flag:'wx'});
console.log('Exported index and '+visited.size+' dependencies');
