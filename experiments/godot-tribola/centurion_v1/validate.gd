extends SceneTree
## Read-only checks on the imported assets and the independent review scene.
const CORE := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "HeadFront", "HeadTop_End"]
const SIDES := ["Shoulder", "Arm", "ForeArm", "Hand", "HandMiddle4", "UpLeg", "Leg", "Foot", "ToeBase", "Toe_End"]
const LIMITS := [[15000,20000],[6000,10000],[2000,4500]]
var errors: Array[String] = []
var results := []
var stage

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func sample_clip(player: AnimationPlayer, skel: Skeleton3D, clip: String) -> Dictionary:
	var anim := player.get_animation(clip)
	check(anim != null and anim.length > 0 and anim.loop_mode == Animation.LOOP_LINEAR,clip+" loop")
	player.play(clip,0.)
	player.advance(0)
	var steps := roundi(anim.length*60)
	var initial: Array[Quaternion] = []
	var previous: Array[Quaternion] = []
	var largest := 0.
	var seam := 0.
	var frozen := 0
	var max_frozen := 0
	var root_start := Vector3.ZERO
	var root_delta := 0.
	for i in range(steps*2+1):
		if i: player.advance(anim.length/steps)
		var step_angle := 0.
		for bone in skel.get_bone_count():
			var q := skel.get_bone_pose_rotation(bone).normalized()
			if not skel.get_bone_global_pose(bone).is_finite():
				check(false,clip+" nonfinite pose")
				return {}
			if i == 0:
				initial.append(q)
				previous.append(q)
			else:
				step_angle = maxf(step_angle, q.angle_to(previous[bone]))
				previous[bone] = q
				if i == steps:
					seam = maxf(seam,q.angle_to(initial[bone]))
		if i == 0: root_start = skel.get_bone_pose_position(0)
		if i == steps: root_delta = (skel.get_bone_pose_position(0)-root_start).length()
		if i > 0:
			frozen = frozen+1 if step_angle < .000001 else 0
			max_frozen = maxi(frozen,max_frozen)
			largest = maxf(largest,step_angle)
	check(player.is_playing() and largest > .0001,clip+" stopped")
	check(max_frozen <= 15,clip+" stationary over 250 ms")
	check(rad_to_deg(seam)<12 and root_delta<.02,clip+" loop closure")
	return {"duration_s":snappedf(anim.length,.0001),"max_step_deg":snappedf(rad_to_deg(largest),.001),
		"return_deg":snappedf(rad_to_deg(seam),.001),"return_mm":snappedf(root_delta*1000,.001),
		"stationary_frames":max_frozen}

func inspect_lod(level: int) -> void:
	stage.load_level(level)
	var model: Node3D = stage.model
	var skeletons := model.find_children("*","Skeleton3D",true,false)
	check(skeletons.size()==1,"Single armature")
	var skel := skeletons[0] as Skeleton3D
	check(skel.get_bone_count()==28,"28 bones")
	var names := CORE.duplicate()
	for side in ["Left","Right"]:
		for n in SIDES: names.append(side+n)
	for n in names: check(skel.find_bone("mixamorig_"+n)>=0,n)
	var tris := 0
	var surfaces := 0
	var materials := {}
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	for child in meshes:
		var inst := child as MeshInstance3D
		check(inst.skin!=null and inst.get_node(inst.skeleton)==skel,str(inst.name)+" skin")
		check(inst.get_active_material(0).vertex_color_use_as_albedo,str(inst.name)+" colour")
		materials[inst.get_active_material(0).get_instance_id()] = true
		for surface in inst.mesh.get_surface_count():
			surfaces += 1
			var arrays := inst.mesh.surface_get_arrays(surface)
			var n: int = arrays[Mesh.ARRAY_VERTEX].size()
			var idx = arrays[Mesh.ARRAY_INDEX]
			tris += int((idx.size() if idx!=null else n)/3.)
			check(arrays[Mesh.ARRAY_COLOR]!=null,str(inst.name)+" COLOR_0")
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			check(weights.size()==4*n,str(inst.name)+" influence count")
			for i in range(0,weights.size(),4):
				var total := weights[i]+weights[i+1]+weights[i+2]+weights[i+3]
				if absf(total-1.)>.0002:
					check(false,str(inst.name)+" weight sum "+str(total))
					break
	check(materials.size()==6,"Six shared PBR materials")
	check(tris>=LIMITS[level][0] and tris<=LIMITS[level][1],"LOD %d triangles %d" % [level,tris])
	var body := model.find_child("Veteran",true,false) as MeshInstance3D
	for shape in ["Grip_Left","Grip_Right"]:
		check(body.find_blend_shape_by_name(shape)>=0,shape)
	for enabled in [false,true]:
		stage.pieces.Sagum = enabled
		stage.pieces.Montefortino = enabled
		stage.apply_pieces()
		for key in ["Sagum","Fibula","Montefortino","Insignia"]:
			check(model.find_child(key,true,false).visible==enabled,key+" coupling")
	var anims := {}
	for clip in stage.CLIPS:
		anims[clip] = sample_clip(stage.player,skel,clip)
	var path := "res://centurion_v1/models/Centurion_LOD%d.glb" % level
	results.append({"lod":level,"sha256":FileAccess.get_sha256(path),"triangles":tris,"surfaces":surfaces,
		"materials":materials.size(),"bones":skel.get_bone_count(),"clips":anims})

func run() -> void:
	stage = load("res://centurion_v1/review.tscn").instantiate()
	root.add_child(stage)
	for level in 3: inspect_lod(level)
	stage.lineup()
	check(stage.companions.size()==2,"Tribola legacy comparison")
	stage.lineup()
	print(JSON.stringify({"engine":Engine.get_version_info().string,"fps":60,"cycles":2,
		"failures":errors,"levels":results},"  "))
	stage.free()
	quit(0 if errors.is_empty() else 1)
