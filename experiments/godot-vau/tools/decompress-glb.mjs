// Derives plain glTF 2.0 files from the meshopt-compressed Sentinel GLBs (Godot 4.7.2 cannot import EXT_meshopt_compression
// or KHR_mesh_quantization). The originals are only read. Usage: node tools/decompress-glb.mjs
import { NodeIO } from '@gltf-transform/core';
import { EXTMeshoptCompression, KHRMeshQuantization } from '@gltf-transform/extensions';
import { dequantize } from '@gltf-transform/functions';
import { MeshoptDecoder } from 'meshoptimizer';
import path from 'node:path';
const ROOT = new URL('../../../', import.meta.url).pathname, OUT = new URL('../assets/map/', import.meta.url).pathname;
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions([EXTMeshoptCompression, KHRMeshQuantization]).registerDependencies({ 'meshopt.decoder': MeshoptDecoder });
for (const name of ['guerreiros', 'casa_redonda']) {
  const doc = await io.read(path.join(ROOT, 'assets/map/models', `${name}.glb`));
  await doc.transform(dequantize());
  for (const ext of doc.getRoot().listExtensionsUsed()) ext.dispose();   // drop the (now unused) compression/quantization declarations
  await io.write(path.join(OUT, `${name}.glb`), doc);
  console.log(name, 'written');
}
