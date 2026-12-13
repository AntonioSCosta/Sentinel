shader_type spatial;
render_mode cull_disabled;
// Leaf and understory cards from the environment pack (alpha-masked, double sided), with the pack's own colour and
// normal maps, per-instance hue variation, wind sway weighted by height (after shaders/vau/foliage.gdshader),
// back-lighting so crowns glow against a low sun, and an opaque dithered LOD cross-fade (lod_dither.gdshaderinc).
#include "res://shaders/lod_dither.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float cutoff : hint_range(0.0, 1.0) = 0.4;
uniform float use_normal = 1.0;
uniform float wind : hint_range(0.0, 2.0) = 1.0;
uniform float sway_height = 6.0;
uniform float variation : hint_range(0.0, 0.5) = 0.22;
uniform vec3 backlight_tint : source_color = vec3(0.32, 0.38, 0.12);
uniform float b_refine = 0.0;
varying vec3 origin;
varying float inst_dist;
varying float vheight;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	origin = MODEL_MATRIX[3].xyz;
	inst_dist = lod_distance(origin);
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	// Shape the lighting around the crown instead of outlining individual planes.
	vec3 radial = VERTEX - vec3(0., sway_height * .8, 0.);
	NORMAL = normalize(mix(NORMAL, normalize(radial + vec3(0.,sway_height*.35,0.)), .54));
	vheight = k;
	k *= k;
	float ph = origin.x * 0.31 + origin.z * 0.23;
	float gust = mix(0.7 + 0.3 * sin(TIME * 0.4 + origin.x * 0.02),
		0.55 + 0.45 * sin(TIME * 0.27 + origin.z * 0.013) * (0.6 + 0.4 * sin(TIME * 1.9 + origin.x * 0.05)), b_refine);
	VERTEX.x += (sin(TIME * 1.3 + ph) * 0.07 + sin(TIME * 3.1 + ph * 1.7 + VERTEX.y) * 0.025) * k * wind * gust;
	VERTEX.z += (cos(TIME * 1.05 + ph) * 0.05 + sin(TIME * 2.7 + VERTEX.x) * 0.02) * k * wind * gust;
	if (b_refine > 0.5) {
		VERTEX.x += sin(TIME * 0.6 + origin.z * 0.07 + VERTEX.y * 2.0) * 0.012 * k * wind;
		VERTEX.z += cos(TIME * 0.5 + origin.x * 0.07 + VERTEX.y * 2.0) * 0.010 * k * wind;
	}
}

void fragment() {
	if (lod_discard(inst_dist, FRAGCOORD.xy, -VERTEX.z)) discard;
	vec4 tex = texture(albedo_tex, UV) * albedo;
	float r = h21(origin.xz);
	float var_b = mix(variation, variation * 1.45, b_refine);
	vec3 shift = vec3(1.0 + (r - 0.5) * var_b * 1.4, 1.0 + (h21(origin.zx + 3.1) - 0.5) * var_b, 1.0 - (r - 0.5) * var_b);
	// fake ambient occlusion: darken the base of each card, more so in B
	float ao = mix(1.0, 0.42 + 0.58 * smoothstep(.0,.96,vheight), b_refine);
	vec3 leaf = tex.rgb * shift * vec3(.83,.88,.84);
	leaf = mix(leaf,vec3(dot(leaf,vec3(.3,.59,.11))),.16);
	ALBEDO = leaf * ao * (sway_height > 3. ? .78 : 1.09);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = mix(0.82, 0.74, b_refine);
	SPECULAR = mix(0.2, 0.12, b_refine);
	vec3 bt = mix(backlight_tint, vec3(0.147, 0.158, 0.057), b_refine);
	BACKLIGHT = bt * (.18+.82*vheight);
}
