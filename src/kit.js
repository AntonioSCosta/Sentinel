/**
 * The authored kit of the two soldiers of Etapa 0 (branch art/tribola-soldiers-v2).
 *
 * The pieces come from `assets/chars/soldado_{lusitano,legionario}.glb.js`, modelled in Blender in the bind pose of the
 * Quaternius body (65 bones) and exported on that same skeleton. Each piece carries, in its node extras, the bone it hangs
 * from — `Head`, `hand_l`, `hand_r`, `spine_01`, `calf_l` — so it is mounted rigidly with `rig.attach(bone, piece)`,
 * which keeps every existing animation and the three-layer split clips working.
 *
 * The velite keeps the procedural kit until the next step: the centurion wears the legionary's.
 */
export function kitFor(chars, kind) {
  if (chars && chars.kitOn === false) return null;   // the comparison switch: back to the procedural kit
  const kit = chars && chars.kit;
  if (!kit) return null;
  if (kind === 'lusitano') return kit.lusitano || null;
  if (kind === 'legio' || kind === 'centurion') return kit.legionario || null;
  return null;
}

/** Attach every piece of an authored kit to its bone; a disarmed man keeps no weapon and no shield. */
export function wearKit(rig, kit, { unarmed = false } = {}) {
  let attached = 0;
  for (const piece of kit) {
    const mount = piece.userData && piece.userData.mount;
    if (!mount || !rig.bones[mount]) continue;
    if (unarmed && (mount === 'hand_l' || mount === 'hand_r')) continue;   // his hands are empty
    const obj = piece.clone(true);
    obj.name = 'kit-' + (piece.userData.part || mount);
    obj.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; } });
    if (rig.attach) rig.attach(mount, obj); else { rig.root.add(obj); rig.bones[mount].attach(obj); }
    if (rig.cast) obj.traverse(o => { if (o.isMesh) rig.cast.push(o); });   // culled with the other shadow casters
    attached++;
  }
  return attached;
}
