class_name Atmosphere
extends Node3D
## Early-morning light in the gorge: a low warm sun up the valley, a pale sky, volumetric fog with a dense mist
## lying in the valley bottom, AgX tonemapping, soft shadows and quality presets (low, medium, high).
##
## A1 refinement (refine = true): a little more contrast between sunlight and shade, less bloom, a touch less
## saturation, and the global fog fades out smoothly as the camera climbs above the valley floor, so the tactical
## view reads. At soldier height nothing of the original atmosphere changes; the mist banks stay where they are and
## only thin out with height. `set_refine(false)` restores the exact T0.1 values, so the demo can flip between them.

const PRESETS := ["low", "medium", "high"]

## Fog the tactical camera sees once it is well above the floor (A1). The thin haze keeps the far hills from
## looking like a cut-out without washing out the units.
const FOG_TACTICAL := 0.00045
const VOL_TACTICAL := 0.00060
const AERIAL_TACTICAL := 0.45
const H_SOLDIER := 8.0    # metres above the ground where the transition starts
const H_TACTICAL := 55.0  # ...and where it has fully turned into the clear tactical air

var env := Environment.new()
var sun := DirectionalLight3D.new()
var mist: Array[FogVolume] = []
var preset := "medium"
var refine := false
var _mist_base: Array[float] = []
var _h := 0.0   # smoothed 0..1: how far above soldier height the camera is

func _init() -> void:
	name = "Atmosphere"

func build(valley: Valley) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.80, 0.78, 0.74)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.20, 0.19, 0.16)
	sky_mat.ground_horizon_color = Color(0.70, 0.68, 0.62)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new(); sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true; env.ssao_radius = 1.6; env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_albedo = Color(0.86, 0.88, 0.92)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 180.0
	env.volumetric_fog_sky_affect = 0.25
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.adjustment_enabled = true
	var we := WorldEnvironment.new(); we.environment = env; we.name = "WorldEnvironment"
	add_child(we)

	# Sun low in the east-north-east, raking down the valley and across the granite wall.
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-16.0, 62.0, 0.0)
	sun.light_color = Color(1.0, 0.84, 0.64)
	sun.light_angular_distance = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)

	# Mist banks lying along the valley floor (denser at the gorge and over the stream).
	for x in [-40.0, 20.0, 80.0, 128.0, 176.0, 236.0, 290.0]:
		var fv := FogVolume.new()
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var narrow := 1.0 - 0.55 * exp(-pow((x - Valley.GORGE_X) / 40.0, 2.0))
		fv.size = Vector3(78.0, 6.0, 44.0 * narrow)
		fv.position = Vector3(x, valley.floor_height(x) + 0.4, valley.stream_z(x) - 2.0)
		var fm := FogMaterial.new()
		fm.density = 0.045 if absf(x - Valley.GORGE_X) < 60.0 else 0.028
		fm.albedo = Color(0.90, 0.92, 0.95)
		fm.height_falloff = 0.8
		fm.edge_fade = 2.5
		fv.material = fm
		_mist_base.append(fm.density)
		add_child(fv); mist.append(fv)
	apply_preset(preset)

func _fog_base() -> float:
	return 0.0016 if preset == "low" else 0.0011

## Light, tonemapping and fog for the current mode and preset. The original branch is the T0.1 look down to the
## last decimal; the refined branch only changes what the A1 brief asked for.
func _apply_look() -> void:
	if refine:
		sun.light_energy = 2.30
		env.ambient_light_energy = 0.74
		env.tonemap_exposure = 1.07
		env.glow_intensity = 0.42
		env.glow_bloom = 0.03
		env.glow_hdr_threshold = 1.20
		env.adjustment_contrast = 1.12
		env.adjustment_saturation = 1.00
		env.fog_light_color = Color(0.67, 0.73, 0.80)
		env.volumetric_fog_density = lerpf(0.0024, VOL_TACTICAL, _h)
		env.fog_density = lerpf(_fog_base(), FOG_TACTICAL, _h)
		env.fog_aerial_perspective = lerpf(0.6, AERIAL_TACTICAL, _h)
	else:
		sun.light_energy = 2.20
		env.ambient_light_energy = 0.75
		env.tonemap_exposure = 1.00
		env.glow_intensity = 0.55
		env.glow_bloom = 0.06
		env.glow_hdr_threshold = 1.10
		env.adjustment_contrast = 1.10
		env.adjustment_saturation = 1.06
		env.fog_light_color = Color(0.66, 0.72, 0.80)
		env.volumetric_fog_density = 0.0022
		env.fog_density = _fog_base()
		env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.2
	for i in mist.size():
		mist[i].material.density = _mist_base[i] * (1.0 - 0.96 * _h) if refine else _mist_base[i]

## Camera height above the ground drives the atmosphere: mist and fog thin out over H_SOLDIER..H_TACTICAL metres.
## Smoothed so a zoom never pops the fog. Also tracks the height in the original mode, so a flip is seamless.
func update_height(cam_y: float, ground_y: float, dt: float) -> void:
	var t := smoothstep(H_SOLDIER, H_TACTICAL, maxf(0.0, cam_y - ground_y))
	_h += (t - _h) * (1.0 - exp(-dt / 0.30) if dt > 0.0 else 1.0)
	if not refine: return
	env.fog_density = lerpf(_fog_base(), FOG_TACTICAL, _h)
	env.volumetric_fog_density = lerpf(0.0024, VOL_TACTICAL, _h)
	env.fog_aerial_perspective = lerpf(0.6, AERIAL_TACTICAL, _h)
	for i in mist.size():
		mist[i].material.density = _mist_base[i] * (1.0 - 0.96 * _h)

func set_refine(on: bool) -> void:
	refine = on
	_apply_look()

func apply_preset(p: String) -> void:
	preset = p
	match p:
		"low":
			env.volumetric_fog_enabled = false
			env.ssao_enabled = false
			env.glow_enabled = false
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 150.0
			for fv in mist: fv.visible = false
		"medium":
			env.volumetric_fog_enabled = true
			env.ssao_enabled = true
			env.glow_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 130.0
			for fv in mist: fv.visible = true
		"high":
			env.volumetric_fog_enabled = true
			env.ssao_enabled = true
			env.glow_enabled = true
			env.ssil_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 240.0
			for fv in mist: fv.visible = true
	if p != "high": env.ssil_enabled = false
	_apply_look()
