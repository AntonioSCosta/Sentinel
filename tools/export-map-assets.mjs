// Pós-processamento das peças do mapa 3D: GLB exportado do Blender → GLB do jogo (+ .glb.js para o anfitrião do artefacto).
//   node tools/export-map-assets.mjs <entrada.glb> <saida.glb> [--max-tex 1024] [--no-compress] [--alpha]
// dedup, prune, weld, quantize e compressão meshopt (EXT_meshopt_compression); texturas em JPEG redimensionadas.
// --no-compress fica para as peças que também têm de abrir noutro motor (a biblioteca de ambiente é lida pelo
// Godot, cujo importador glTF não suporta EXT_meshopt_compression nem KHR_mesh_quantization).
// --alpha fica para a vegetação: as texturas com transparência contam-se em PNG (o JPEG perdia o alpha) e os
// materiais que as usam passam a MASK com corte a 0,5. Sem a opção o caminho é o de sempre (tudo em JPEG).
// Escreve também <saida>.js (base64, como os personagens: o anfitrião do artefacto não serve binários).
import fs from 'node:fs';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, prune, weld, quantize, reorder, meshopt, textureCompress } from '@gltf-transform/functions';
import { MeshoptEncoder, MeshoptDecoder } from 'meshoptimizer';
import sharp from 'sharp';

const [, , IN, OUT, ...rest] = process.argv;
if (!IN || !OUT) { console.error('uso: node tools/export-map-assets.mjs <entrada.glb> <saida.glb> [--max-tex 1024]'); process.exit(2); }
const maxTex = Number(rest[rest.indexOf('--max-tex') + 1]) || 1024;   // 1024: densidade de ~130 px/m, a do mapa
const noCompress = rest.includes('--no-compress');
const alpha = rest.includes('--alpha');

await MeshoptEncoder.ready; await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder });
const doc = await io.read(IN);
await doc.transform(
  dedup(), prune(), weld(),
  ...(alpha ? [] : [textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [maxTex, maxTex], quality: 82 })]),
  ...(noCompress ? [] : [reorder({ encoder: MeshoptEncoder }), quantize(), meshopt({ encoder: MeshoptEncoder, level: 'medium' })]),
);

if (alpha) {
  // sharp não reencoda umas em JPEG e outras em PNG numa só passagem: cada textura vê se o alpha é preciso
  const transparent = new Set();
  for (const texture of doc.getRoot().listTextures()) {
    const image = texture.getImage();
    if (!image) continue;
    const meta = await sharp(image).metadata();
    const stats = meta.hasAlpha ? await sharp(image).stats() : null;
    const cut = !!stats && stats.channels.length === 4 && stats.channels[3].min < 250;
    const pipeline = sharp(image).resize(maxTex, maxTex, { fit: 'inside', withoutEnlargement: true });
    // a folha é uma máscara: a paleta corta o tamanho sem estragar a silhueta (o JPEG perdia o alpha)
    const bytes = cut ? await pipeline.png({ compressionLevel: 9, palette: true, quality: 90 }).toBuffer()
                      : await pipeline.jpeg({ quality: 82 }).toBuffer();
    texture.setImage(new Uint8Array(bytes)).setMimeType(cut ? 'image/png' : 'image/jpeg');
    if (cut) transparent.add(texture);
  }
  for (const material of doc.getRoot().listMaterials()) {
    if (!transparent.has(material.getBaseColorTexture())) continue;
    material.setAlphaMode('MASK').setAlphaCutoff(0.5).setDoubleSided(true);
  }
}
await io.write(OUT, doc);
const bin = fs.readFileSync(OUT);
fs.writeFileSync(OUT + '.js', `// Gerado por tools/export-map-assets.mjs a partir de ${IN.split('/').pop()}. Não editar.\nexport default "${bin.toString('base64')}";\n`);
const tex = doc.getRoot().listTextures().map(t => `${t.getName() || t.getURI()} ${t.getImage().byteLength >> 10} KB`);
console.log(`${OUT}: ${(bin.length / 1024).toFixed(0)} KB (.glb.js ${(fs.statSync(OUT + '.js').size / 1024).toFixed(0)} KB)`);
console.log('  texturas:', tex.join(', '));
