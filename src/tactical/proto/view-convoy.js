import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone } from 'three/addons/utils/SkeletonUtils.js';

const assets = new URL('../../../assets/roman-logistics/', import.meta.url);
// Bind the two visible bundle slots to distinct groups of the existing cargo props.
const secondBundle = /^(cargo_(amphora_[23]|sack_2|crate|rope))_L[01]$/;

export async function loadConvoyView(scene, map) {
  const loader = new GLTFLoader();
  const [manifest, cart, ox, yoke, sack, crate] = await Promise.all([
    fetch(new URL('manifest.json', assets)).then(r => {
      if (!r.ok) throw new Error('Convoy asset manifest unavailable');
      return r.json();
    }),
    ...['cart', 'ox', 'yoke', 'sack_grain', 'crate'].map(id => loader.loadAsync(new URL(`models/${id}.glb`, assets).href)),
  ]);
  const visuals = new Map(), loose = new Map();

  function team() {
    const root = new THREE.Group();
    const wagon = cart.scene.clone(true), hitch = yoke.scene.clone(true);
    hitch.position.fromArray(manifest.hitch.yoke.position);
    hitch.rotation.fromArray(manifest.hitch.yoke.rotation);
    root.add(wagon, hitch);
    const animals = [manifest.hitch.ox.left, manifest.hitch.ox.right].map(position => {
      const model = clone(ox.scene);
      model.position.fromArray(position);
      root.add(model);
      const mixer = new THREE.AnimationMixer(model);
      const actions = Object.fromEntries(ox.animations.map(clip => [clip.name, mixer.clipAction(clip)]));
      return { mixer, actions, current: null };
    });
    const wheels = [], lodNodes = [], props = [];
    root.traverse(node => {
      if (/^log_.*_LOD[01]$/.test(node.name)) lodNodes.push(node);
      if (/^wheel_[LR]_L[01]$/.test(node.name)) wheels.push(node);
      if (/^cargo_/.test(node.name)) props.push({ node, slot: secondBundle.test(node.name) ? '2' : '1' });
      if (node.isMesh) { node.castShadow = true; node.receiveShadow = true; }
    });
    scene.add(root);
    return { root, animals, wheels, lodNodes, props };
  }

  function sync(frame, dt, near, camera) {
    for (const { root } of visuals.values()) root.visible = false;
    for (const { model } of loose.values()) model.visible = false;
    for (const entry of frame?.carts ?? []) {
      let v = visuals.get(entry.id);
      if (!v) { v = team(); visuals.set(entry.id, v); }
      const { x, y, facing } = entry, dx = Math.cos(facing), dy = Math.sin(facing);
      const rear = map.heightAt(x - dx, y - dy), front = map.heightAt(x + dx * 3, y + dy * 3);
      v.root.visible = true;
      v.root.position.set(x, map.heightAt(x, y), y);
      v.root.rotation.set(-Math.atan2(front - rear, 4), Math.PI / 2 - facing, 0, 'YXZ');
      const lod = camera.position.distanceTo(v.root.position) < near ? 'LOD0' : 'LOD1';
      for (const node of v.lodNodes) node.visible = node.name.endsWith(lod);
      const slots = new Set(entry.bundles.map(bundle => bundle.id.at(-1)));
      for (const { node, slot } of v.props) node.visible = slots.has(slot);
      for (const wheel of v.wheels) wheel.rotation.x = -entry.distanceTravelled / manifest.hitch.cart.wheelRadius;
      for (const animal of v.animals) {
        const clip = entry.moving ? 'Walk' : 'Idle';
        if (animal.current !== clip) {
          animal.actions[animal.current]?.fadeOut(0.12);
          animal.actions[clip].reset().fadeIn(0.12).play();
          animal.current = clip;
        }
        animal.mixer.update(dt);
      }
    }
    for (const bundle of frame?.looseCargo ?? []) {
      let v = loose.get(bundle.id);
      if (!v) {
        const source = bundle.type === 'provisions' ? sack : crate;
        const model = source.scene.children.find(n => n.name.endsWith('_LOD0')).clone(true);
        scene.add(model);
        v = { model };
        loose.set(bundle.id, v);
      }
      v.model.visible = true;
      v.model.position.set(bundle.x, map.heightAt(bundle.x, bundle.y), bundle.y);
    }
  }

  function reset() {
    for (const { root, animals } of visuals.values()) {
      for (const { mixer } of animals) mixer.stopAllAction();
      scene.remove(root);
    }
    for (const { model } of loose.values()) scene.remove(model);
    visuals.clear(); loose.clear();
  }

  return { sync, reset };
}
