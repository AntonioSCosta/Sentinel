// Lusitanian warrior for the environment prototype, assembled from the game's own CC0 character art (assets/chars) with
// the same rig builder the game uses (src/rig.js, imported read-only). Nothing here is registered in the game's soldier
// tables and no game module is modified.
//
// The kit is deliberately small and readable at tactical distance: a dark wool cloak, a caetra (small round shield) on
// the left arm, a falarica spear held upright in the right hand, and a short sword at the belt.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import { makeRig, driveRig } from '../rig.js';

const CHAR_DIR = '../../assets/chars/';
const MAT = {
  leather: new THREE.MeshStandardMaterial({ name: 'lus_leather', color: 0x4a3320, roughness: 0.92 }),
  wool: new THREE.MeshStandardMaterial({ name: 'lus_wool', color: 0x3d382a, roughness: 1, side: THREE.DoubleSide }),
  iron: new THREE.MeshStandardMaterial({ name: 'lus_iron', color: 0x8d949a, metalness: 0.65, roughness: 0.42 }),
  wood: new THREE.MeshStandardMaterial({ name: 'lus_wood', color: 0x6a4a2c, roughness: 0.95 }),
  bronze: new THREE.MeshStandardMaterial({ name: 'lus_bronze', color: 0x9c7434, metalness: 0.55, roughness: 0.5 }),
};

const loadModule = async (file) => {
  const b64 = (await import(new URL(`${CHAR_DIR}${file}.glb.js`, import.meta.url).href)).default;
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)).buffer;
};

/** The shared body, clips, hair and Lusitanian outfit textures. */
export async function loadLusitanianChars() {
  const loader = new GLTFLoader();
  const parse = async (file) => loader.parseAsync(await loadModule(file), '');
  const [body, a1, a2, long, beard] = await Promise.all(['body', 'anim_ual1', 'anim_ual2', 'hair_long', 'hair_beard'].map(parse));
  const files = ['body_lusitano', 'body_lusitano_b', 'body_lusitano_c', 'body_lusitano_d'];
  const textures = {};
  await Promise.all(files.map(async (f) => {
    const t = await new THREE.TextureLoader().loadAsync(new URL(`${CHAR_DIR}${f}.jpg`, import.meta.url).href);
    t.flipY = false;
    t.colorSpace = THREE.SRGBColorSpace;
    t.anisotropy = 4;
    textures[f] = t;
  }));
  return {
    body: body.scene,
    hair: { hair_long: long.scene, hair_beard: beard.scene },
    clips: [...a1.animations, ...a2.animations],
    textures,
    clone: cloneSkinned,
    split: [null, null],
  };
}

function caetra() {
  const g = new THREE.Group();
  g.name = 'caetra';
  const face = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.3, 0.035, 22), MAT.leather);
  face.rotation.x = Math.PI / 2;
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.012, 5, 24), MAT.bronze);
  const boss = new THREE.Mesh(new THREE.SphereGeometry(0.055, 12, 8, 0, Math.PI * 2, 0, Math.PI / 2), MAT.iron);
  boss.rotation.x = Math.PI / 2;
  boss.position.z = 0.03;
  boss.scale.set(1, 1.35, 1);
  g.add(face, rim, boss);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  return g;
}

function falarica() {
  const g = new THREE.Group();
  g.name = 'falarica';
  const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.016, 0.019, 2.05, 7), MAT.wood);
  shaft.position.y = 0.72;
  const tip = new THREE.Mesh(new THREE.ConeGeometry(0.035, 0.24, 7), MAT.iron);
  tip.position.y = 1.84;
  const butt = new THREE.Mesh(new THREE.ConeGeometry(0.024, 0.09, 6), MAT.iron);
  butt.position.y = -0.33;
  butt.rotation.x = Math.PI;
  g.add(shaft, tip, butt);
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

function cloak() {
  // a coarse wool rectangle hanging from the shoulders, bent so it does not read as a flat sheet
  const geo = new THREE.PlaneGeometry(0.64, 1.0, 5, 6);
  const p = geo.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i);
    p.setZ(i, -0.12 + Math.abs(x) * 0.18 + Math.cos(y * 2.2) * 0.025);
  }
  geo.computeVertexNormals();
  const m = new THREE.Mesh(geo, MAT.wool);
  m.name = 'cloak';
  m.position.set(0, 1.3, -0.02);
  m.castShadow = true;
  return m;
}

function sword() {
  const g = new THREE.Group();
  g.name = 'lus_sword';
  const sheath = new THREE.Mesh(new THREE.BoxGeometry(0.04, 0.5, 0.025), MAT.leather);
  sheath.position.set(0.15, 0.82, 0.03);
  sheath.rotation.z = -0.12;
  const hilt = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.025, 0.03), MAT.bronze);
  hilt.position.set(0.13, 1.06, 0.03);
  g.add(sheath, hilt);
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

/** One Lusitanian warrior, idle (or crouched in cover). Returns the Sentinel rig. */
export function makeLusitanian(assets, { outfit = 'body_lusitano', hair = 'hair_long', hairColor = 0x2a1d14 } = {}) {
  const rig = makeRig(THREE, cloneSkinned, { ...assets, textures: { ...assets.textures, lusitano: assets.textures[outfit] } }, {
    outfit: 'lusitano', hair: [hair], shielded: true, hairColor,
  });
  rig.root.name = 'lusitanian';

  const shield = caetra();
  rig.root.add(shield);
  rig.poseAt('Idle_Shield_Loop', 1);
  const hp = rig.bones.hand_l.getWorldPosition(new THREE.Vector3()).sub(rig.root.position);
  shield.position.set(hp.x + 0.02, hp.y + 0.02, hp.z + 0.1);
  rig.attachInPose('hand_l', shield, 'Idle_Shield_Loop', 1);

  const spear = falarica();
  rig.root.add(spear);
  rig.poseAt('Idle_Loop', 1);
  const hr = rig.bones.hand_r.getWorldPosition(new THREE.Vector3()).sub(rig.root.position);
  spear.position.set(hr.x, hr.y - 0.1, hr.z + 0.03);
  rig.attachInPose('hand_r', spear, 'Idle_Loop', 1);

  rig.attach('spine_02', cloak());
  rig.attach('spine_01', sword());
  return rig;
}

/** Idle guard, or a crouch in cover. dt = 1 snaps. */
export function poseLusitanian(rig, { crouch = false } = {}) {
  driveRig(THREE, rig, {
    speed: 0, side: 0, crouch, combat: false, throwK: -1, dead: false, hit: 0, f: {},
  }, 1);
}
