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
varying vec3 origin;
varying float inst_dist;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	origin = MODEL_MATRIX[3].xyz;
	inst_dist = distance(origin, lod_cam);
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	k *= k;
	float ph = origin.x * 0.31 + origin.z * 0.23;
	float gust = 0.7 + 0.3 * sin(TIME * 0.4 + origin.x * 0.02);
	VERTEX.x += (sin(TIME * 1.3 + ph) * 0.07 + sin(TIME * 3.1 + ph * 1.7 + VERTEX.y) * 0.025) * k * wind * gust;
	VERTEX.z += (cos(TIME * 1.05 + ph) * 0.05 + sin(TIME * 2.7 + VERTEX.x) * 0.02) * k * wind * gust;
}

void fragment() {
	if (lod_discard(inst_dist, FRAGCOORD.xy)) discard;
	vec4 tex = texture(albedo_tex, UV) * albedo;
	float r = h21(origin.xz);
	vec3 shift = vec3(1.0 + (r - 0.5) * variation * 1.4, 1.0 + (h21(origin.zx + 3.1) - 0.5) * variation, 1.0 - (r - 0.5) * variation);
	ALBEDO = tex.rgb * shift;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = 0.82;
	SPECULAR = 0.2;
	BACKLIGHT = backlight_tint;
}
