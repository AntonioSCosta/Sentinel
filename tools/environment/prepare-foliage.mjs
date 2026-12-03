// Deriva as cores da vegetação das folhas que o jogo já usa (assets/textures/foliage, CC0), como o granito deriva
// a cor da pedra em texture_rocks: a folha é a mesma, o tom muda com a espécie e com o sítio.
//   node tools/environment/prepare-foliage.mjs
// Escreve art/environment/texturas/folhagem_<id>.png (512², com o alpha da folha) e não mexe nas originais.
// A giesta é amarela, a carqueja verde-escura, a urze acastanhada e o carvalho-negral verde-acinzentado; a erva
// seca é palha, a verde é o tom da relva do terreno e a da beira da água é mais escura e azulada.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = path.join(ROOT, 'assets/textures/foliage');
const DST = path.join(ROOT, 'art/environment/texturas');
const SIZE = 512;

// id: folha de origem e o multiplicador de tom (linear, aproximado: o resto vem da própria folha)
const TINTS = {
  folhagem_giesta: { src: 'shrub_leaves.png', tint: [1.30, 1.34, 0.66], lift: 0.06 },
  folhagem_carqueja: { src: 'shrub_leaves.png', tint: [0.72, 0.92, 0.66], lift: -0.03 },
  folhagem_urze: { src: 'shrub_leaves.png', tint: [1.10, 0.86, 0.70], lift: 0.02 },
  folhagem_folha_larga: { src: 'shrub_leaves.png', tint: [0.92, 1.04, 0.82], lift: 0.0 },
  folhagem_erva_alta: { src: 'grass_tuft.png', tint: [1.30, 1.16, 0.72], lift: 0.05 },
  folhagem_erva_baixa: { src: 'grass_tuft.png', tint: [0.94, 1.06, 0.80], lift: 0.0 },
  folhagem_erva_agua: { src: 'grass_tuft.png', tint: [0.74, 0.96, 0.78], lift: -0.03 },
};

fs.mkdirSync(DST, { recursive: true });
for (const [id, { src, tint, lift }] of Object.entries(TINTS)) {
  const file = path.join(SRC, src);
  if (!fs.existsSync(file)) {
    console.error(`prepare-foliage: falta ${path.relative(ROOT, file)}`);
    process.exit(1);
  }
  const { data, info } = await sharp(file)
    .resize(SIZE, SIZE, { fit: 'inside', withoutEnlargement: true })
    .ensureAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true });
  const out = Buffer.alloc(data.length);
  for (let i = 0; i < data.length; i += 4) {
    // a folha é sRGB; o tom aplica-se como uma luz colorida sobre a superfície, sem apagar o desenho
    for (let c = 0; c < 3; c++) {
      const v = data[i + c] / 255;
      out[i + c] = Math.max(0, Math.min(255, Math.round((v * tint[c] + lift) * 255)));
    }
    out[i + 3] = data[i + 3];   // o alpha é o da folha: é ele que faz a silhueta
  }
  const file_out = path.join(DST, `${id}.png`);
  await sharp(out, { raw: { width: info.width, height: info.height, channels: 4 } })
    .png({ compressionLevel: 9, palette: true, quality: 90 })   // a folha é uma máscara: a paleta chega
    .toFile(file_out);
  console.log(`prepare-foliage: ${path.relative(ROOT, file_out)} ${info.width}×${info.height} (${(fs.statSync(file_out).size / 1024).toFixed(0)} KB)`);
}
