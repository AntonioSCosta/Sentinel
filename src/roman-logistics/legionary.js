// Sentinel legionary for the logistics presentation scene.
//
// The body, clips, hair and outfit texture are the game's own CC0 character art (assets/chars), assembled here with the
// same rig builder the game uses (src/rig.js, imported read-only). The kit below is built for this bench only: no game
// module is modified and nothing here is registered in the game's own soldier tables.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import { makeRig, driveRig } from '../rig.js';

const CHAR_DIR = '../../assets/chars/';

const MAT = {
  bronze: new THREE.MeshStandardMaterial({ name: 'log_bronze', color: 0xa87a3c, metalness: 0.55, roughness: 0.5 }),
  iron: new THREE.MeshStandardMaterial({ name: 'log_iron', color: 0x8f969d, metalness: 0.7, roughness: 0.45 }),
  leather: new THREE.MeshStandardMaterial({ name: 'log_leather', color: 0x3a2616, roughness: 0.9 }),
  cloth: new THREE.MeshStandardMaterial({ name: 'log_canvas', color: 0x8d221f, roughness: 1, side: THREE.DoubleSide }),
  crest: new THREE.MeshStandardMaterial({ name: 'log_crest', color: 0x8d221f, roughness: 1, side: THREE.DoubleSide }),
  wood: new THREE.MeshStandardMaterial({ name: 'log_wood', color: 0x6b4a2e, roughness: 0.95 }),
};

const loadModule = async (file) => {
  const b64 = (await import(new URL(`${CHAR_DIR}${file}.glb.js`, import.meta.url).href)).default;
  const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  return bytes.buffer;
};

/** Body, clips, cropped hair and the mail outfit texture — shared by every legionary in the scene. */
export async function loadSentinelChars() {
  const loader = new GLTFLoader();
  const parse = async (file) => loader.parseAsync(await loadModule(file), '');
  const [body, a1, a2, hair] = await Promise.all(['body', 'anim_ual1', 'anim_ual2', 'hair_buzzed'].map(parse));
  const mail = await new THREE.TextureLoader().loadAsync(new URL(`${CHAR_DIR}body_roman_mail.jpg`, import.meta.url).href);
  mail.flipY = false;
  mail.colorSpace = THREE.SRGBColorSpace;
  mail.anisotropy = 4;
  return {
    body: body.scene,
    hair: { hair_buzzed: hair.scene },
    clips: [...a1.animations, ...a2.animations],
    textures: { roman_mail: mail },
    clone: cloneSkinned,
    split: [null, null],
  };
}

function helmet() {
  const g = new THREE.Group();
  g.name = 'montefortino';
  const bowl = new THREE.Mesh(new THREE.SphereGeometry(0.142, 16, 10, 0, Math.PI * 2, 0, Math.PI * 0.55), MAT.bronze);
  bowl.geometry.scale(1, 1.18, 1.06);
  bowl.position.y = 0.19;
  const brimMat = MAT.bronze.clone();
  brimMat.side = THREE.DoubleSide;
  const brim = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.175, 0.03, 18, 1, true), brimMat);
  brim.position.set(0, 0.2, -0.012);
  const knob = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.022, 0.05, 8), MAT.bronze);
  knob.position.y = 0.37;
  const ball = new THREE.Mesh(new THREE.SphereGeometry(0.018, 8, 6), MAT.bronze);
  ball.position.y = 0.4;
  const plume = new THREE.Group();
  plume.name = 'feathers';
  plume.position.y = 0.41;
  for (let i = 0; i < 3; i++) {
    const f = new THREE.PlaneGeometry(0.04, 0.3);
    f.translate(0, 0.15, 0);
    const o = new THREE.Mesh(f, MAT.crest);
    o.rotation.z = (i - 1) * 0.2;
    o.rotation.y = (i - 1) * 0.4;
    plume.add(o);
  }
  g.add(bowl, brim, knob, ball, plume);
  for (const sx of [-1, 1]) {
    for (const [y, z] of [[0.17, 0.075], [0.17, 0.015], [0.11, 0.045]]) {
      const disc = new THREE.Mesh(new THREE.CylinderGeometry(0.032, 0.032, 0.008, 10), MAT.bronze);
      disc.position.set(sx * 0.128, y, z);
      disc.rotation.z = Math.PI / 2;
      g.add(disc);
    }
  }
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

/** Oval, curved scutum (≈1.15 × 0.68 m): canvas face, wooden back, bronze rim, spina and umbo. */
function scutum() {
  const g = new THREE.Group();
  g.name = 'scutum';
  const W = 0.68, H = 1.15, R = 0.62;
  const bend = (x) => -(R - Math.sqrt(R * R - x * x));
  const geo = new THREE.PlaneGeometry(W, H, 12, 20);
  const pa = geo.attributes.position;
  for (let v = 0; v < pa.count; v++) {
    let x = pa.getX(v), y = pa.getY(v);
    const e = (x / (W / 2)) ** 2 + (y / (H / 2)) ** 2;
    if (e > 1) { const k = 1 / Math.sqrt(e); x *= k; y *= k; }
    pa.setXYZ(v, x, y, bend(x));
  }
  geo.computeVertexNormals();
  const face = new THREE.Mesh(geo, MAT.cloth);
  face.name = 'scutum-face';
  const backMat = MAT.wood.clone();
  backMat.side = THREE.BackSide;
  const back = new THREE.Mesh(geo.clone(), backMat);
  back.position.z = -0.012;
  const rim = [];
  for (let t = 0; t < 40; t++) {
    const a = (t / 40) * Math.PI * 2, x = Math.cos(a) * W / 2;
    rim.push(new THREE.Vector3(x, Math.sin(a) * H / 2, bend(x)));
  }
  const rimMesh = new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(rim, true), 40, 0.01, 4, true), MAT.bronze);
  const spina = new THREE.Mesh(new THREE.BoxGeometry(0.05, H * 0.9, 0.025), MAT.wood);
  spina.position.z = 0.012;
  const umboGeo = new THREE.SphereGeometry(0.085, 14, 8, 0, Math.PI * 2, 0, Math.PI / 2);
  umboGeo.rotateX(Math.PI / 2);
  umboGeo.scale(1, 1.4, 1);
  const umbo = new THREE.Mesh(umboGeo, MAT.iron);
  umbo.position.z = 0.025;
  g.add(face, back, rimMesh, spina, umbo);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  return g;
}

/** Gladius hispaniensis in its scabbard on the right hip, as it hangs on the march. */
function scabbard() {
  const g = new THREE.Group();
  g.name = 'gladius-sheath';
  const sheath = new THREE.Mesh(new THREE.BoxGeometry(0.045, 0.62, 0.03), MAT.leather);
  sheath.position.set(-0.16, 0.78, 0.04);
  sheath.rotation.z = 0.16;
  const tip = new THREE.Mesh(new THREE.SphereGeometry(0.028, 8, 6), MAT.bronze);
  tip.position.set(-0.212, 0.47, 0.04);
  const guard = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.032, 0.04), MAT.bronze);
  guard.position.set(-0.128, 1.11, 0.04);
  const grip = new THREE.Mesh(new THREE.CylinderGeometry(0.013, 0.013, 0.1, 6), MAT.wood);
  grip.position.set(-0.116, 1.17, 0.04);
  const pommel = new THREE.Mesh(new THREE.SphereGeometry(0.025, 10, 8), MAT.bronze);
  pommel.position.set(-0.11, 1.23, 0.04);
  g.add(sheath, tip, guard, grip, pommel);
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

/** Wool tunic to mid-thigh with a short mail skirt over it, hanging from the pelvis. */
function skirt() {
  const g = new THREE.Group();
  g.name = 'skirt';
  const wool = new THREE.Mesh(new THREE.CylinderGeometry(0.19, 0.235, 0.5, 20, 1, true),
    new THREE.MeshStandardMaterial({ name: 'log_wool', color: 0x8e3a2a, roughness: 1, side: THREE.DoubleSide }));
  wool.position.y = 0.8;
  g.add(wool);
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

function belt() {
  const g = new THREE.Group();
  g.name = 'belt';
  const band = new THREE.Mesh(new THREE.TorusGeometry(1, 0.02, 6, 32).rotateX(Math.PI / 2).scale(0.18, 1, 0.142), MAT.leather);
  band.position.set(0, 1.0, -0.028);
  const buckle = new THREE.Mesh(new THREE.BoxGeometry(0.045, 0.05, 0.012), MAT.bronze);
  buckle.position.set(0, 1.0, 0.118);
  const sheath = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.2, 0.02), MAT.leather);
  sheath.position.set(0.14, 0.9, 0.06);
  sheath.rotation.z = -0.12;
  const hilt = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.012, 0.07, 6), MAT.bronze);
  hilt.position.set(0.15, 1.04, 0.06);
  g.add(band, buckle, sheath, hilt);
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

/**
 * One Mid-Republican legionary: mail-shirt body texture, cropped hair, Montefortino helmet with crest, scutum in the
 * left fist, gladius in the right, belt with pugio and a single bronze greave. Returns the Sentinel rig.
 */
export function makeLegionary(assets, { hairColor = 0x2a1d14 } = {}) {
  const rig = makeRig(THREE, cloneSkinned, assets, {
    outfit: 'roman_mail', hair: ['hair_buzzed'], shielded: true, hairColor,
  });
  rig.root.name = 'legionary';
  const skin = rig.body.getObjectByProperty('type', 'SkinnedMesh')?.material;

  const hk = helmet();
  hk.position.set(0, 1.59, -0.02);
  hk.scale.setScalar(0.84);
  rig.attach('Head', hk);

  const sc = scutum();
  rig.root.add(sc);
  rig.poseAt('Idle_Shield_Loop', 1);
  const hp = rig.bones.hand_l.getWorldPosition(new THREE.Vector3()).sub(rig.root.position);
  sc.position.set(hp.x + 0.02, hp.y - 0.02, hp.z + 0.13);
  rig.attachInPose('hand_l', sc, 'Idle_Shield_Loop', 1);

  rig.attach('spine_01', belt());
  rig.attach('spine_01', scabbard());
  // the tunic hangs from the pelvis and swings with the stride
  rig.attach('pelvis', skirt());

  const greaveMat = MAT.bronze.clone();
  greaveMat.side = THREE.DoubleSide;
  const greave = new THREE.Mesh(new THREE.CylinderGeometry(0.082, 0.07, 0.3, 12, 1, true, -Math.PI * 0.6, Math.PI * 1.2), greaveMat);
  greave.name = 'greave';
  greave.position.set(0.114, 0.33, -0.035);
  greave.scale.set(0.82, 1.05, 0.82);
  rig.attach('calf_l', greave);

  if (skin) skin.envMapIntensity = 0.6;
  return rig;
}

/** Blend a rig toward walking at `speed` m/s (0 = idle guard). dt = 1 snaps. */
export function poseLegionary(rig, speed, dt) {
  driveRig(THREE, rig, {
    speed, side: 0, crouch: false, combat: false, throwK: -1, dead: false, hit: 0, f: {},
  }, dt);
}
