// Impacto estimado da paisagem de demonstração (art/environment/demo/scripts/landscape.gd) com a vegetação V2.
// Lê os triângulos reais de assets/environment/models/vegetacao.glb e granito.glb e aplica-os às peças que a
// paisagem planta (o mesmo número em cada corrida, semente 147).
//   node tools/environment/estimate-vegetation.mjs [--lod0-share 0.3]
// O vale do jogo não é tocado: isto é só a paisagem isolada de 100 × 100 m.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';

const i = process.argv.indexOf('--lod0-share');
const LOD0_SHARE = i > 0 ? Number(process.argv[i + 1]) : 0.3;

// quantas peças a paisagem planta: as mesmas contas de landscape.gd (_scatter)
const MIX = {
  carvalho_01: 4, carvalho_02: 6, carvalho_03: 8,
  mato_giesta: 22, mato_carqueja: 22, mato_urze: 22, mato_folha_larga: 24,
  erva_alta: 300, erva_baixa: 300, erva_agua: 300,
  feto_01: 70, sub_bosque_01: 60, sub_bosque_02: 60,
  rocha_01: 8, rocha_02: 8, rocha_03: 8, rocha_04: 8, rocha_05: 7, rocha_06: 7,
  formacao_tor: 4, formacao_blocos: 4, formacao_crista: 4,
  detalhe_pedra_01: 18, detalhe_pedra_02: 18, detalhe_cascalho: 17, detalhe_laje: 17,
};

const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const tris = {};
for (const file of ['assets/environment/models/vegetacao.glb', 'assets/environment/models/granito.glb']) {
  const doc = await io.read(file);
  for (const node of doc.getRoot().listNodes()) {
    const m = /^mapa_(.+)_a_LOD([012])$/.exec(node.getName() || '');
    if (!m || !node.getMesh()) continue;
    let n = 0;
    for (const prim of node.getMesh().listPrimitives()) n += (prim.getIndices()?.getCount() ?? 0) / 3;
    tris[`${m[1]}|LOD${m[2]}`] = n;
  }
}

const total = (lod) => Object.entries(MIX).reduce((s, [id, count]) => s + count * (tris[`${id}|${lod}`] || 0), 0);
const all0 = total("LOD0"), all1 = total("LOD1");
const mix = Math.round(all0 * LOD0_SHARE + all1 * (1 - LOD0_SHARE));

console.log('paisagem de 100 × 100 m, vegetação V2 (uma corrida, semente 147)');
console.log(`peças: ${Object.values(MIX).reduce((a, b) => a + b, 0)} instâncias em ${Object.keys(MIX).length} tipos`);
console.log(`todas em LOD0 (pior caso):  ${Math.round(all0)} triângulos`);
console.log(`${(LOD0_SHARE * 100).toFixed(0)} % LOD0 / ${((1 - LOD0_SHARE) * 100).toFixed(0)} % LOD1:  ${mix} triângulos`);
console.log(`todas em LOD1:              ${Math.round(all1)} triângulos`);
console.log('a erva em LOD0 (900 tufos × 78) é ~70 000 triângulos: é o maior custo, e corta-se com o nevoeiro');
