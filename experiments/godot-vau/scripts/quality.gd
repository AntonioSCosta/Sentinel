class_name Quality
## Graphics presets (low / medium / high), switchable at runtime (F2) or with `q=baixa|media|alta` (also low|medium|high).
## Every knob here is presentation only; none touches the simulation.

const LEVELS := ["low", "medium", "high"]
const ALIAS := {"baixa": "low", "media": "medium", "alta": "high"}
const P := {
	"low":    {"shadow_size": 1024, "splits": 1, "shadow_dist_k": 1.1, "troop_shadow_m": 0.0,   "grass_m": 0.0,   "lod_near": 35.0, "cull": 0.7,  "msaa": Viewport.MSAA_DISABLED, "scale3d": 1.0, "glow": false, "anim_full_m": 35.0, "anim_mid_m": 90.0,  "anim_far_m": 160.0, "ground_lite": true},
	"medium": {"shadow_size": 2048, "splits": 2, "shadow_dist_k": 1.6, "troop_shadow_m": 70.0,  "grass_m": 80.0,  "lod_near": 60.0, "cull": 1.0,  "msaa": Viewport.MSAA_2X,       "scale3d": 1.0, "glow": true,  "anim_full_m": 60.0, "anim_mid_m": 130.0, "anim_far_m": 220.0},
	"high":   {"shadow_size": 4096, "splits": 4, "shadow_dist_k": 1.8, "troop_shadow_m": 160.0, "grass_m": 115.0, "lod_near": 95.0, "cull": 1.25, "msaa": Viewport.MSAA_4X,       "scale3d": 1.0, "glow": true,  "anim_full_m": 110.0, "anim_mid_m": 220.0, "anim_far_m": 400.0},
}

static func normalize(q: String) -> String:
	q = ALIAS.get(q, q)
	return q if P.has(q) else "medium"

static func next(q: String) -> String:
	return LEVELS[(LEVELS.find(normalize(q)) + 1) % LEVELS.size()]

## Applies preset `q` to a running scene: viewport, sun, environment, landscape and troops.
static func apply(q: String, vp: Viewport, sun: DirectionalLight3D, env: Environment, land: Landscape, troops: TroopsLayer) -> Dictionary:
	var p: Dictionary = P[normalize(q)]
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_size"]), true)
	sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][int(p["splits"]) - 1]
	vp.msaa_3d = p["msaa"]; vp.scaling_3d_scale = float(p["scale3d"])
	if env.glow_enabled != bool(p["glow"]) and env.background_mode == Environment.BG_SKY: env.glow_enabled = bool(p["glow"])
	land.set_detail(float(p["lod_near"]), float(p["cull"]), float(p["grass_m"]))
	land.set_ground_lite(p.get("ground_lite", false))
	troops.lod = p.duplicate()
	return p
