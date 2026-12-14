shader_type spatial;
// Opaque trunks and branches of the pack trees with the pack's colour and normal maps and the same dithered LOD
// cross-fade as the leaves, so branches never pop in when the camera approaches.
#include "res://shaders/lod_dither.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float use_normal = 1.0;
uniform float roughness = 0.9;
uniform float b_refine = 0.0;
varying float inst_dist;
varying vec3 origin;

void vertex() {
	origin = MODEL_MATRIX[3].xyz;
	inst_dist = distance(origin, lod_cam);
}

void fragment() {
	if (lod_discard(inst_dist, FRAGCOORD.xy)) discard;
	if (see_discard((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, FRAGCOORD.xy)) discard;
	vec3 col = texture(albedo_tex, UV).rgb * albedo.rgb;
	if (b_refine > 0.5) {
		float r = fract(sin(dot(origin.xz, vec2(127.1, 311.7))) * 43758.5453);
		col *= vec3(1.0 + (r - 0.5) * 0.18, 1.0 + (fract(sin(dot(origin.zx + 3.1, vec2(127.1, 311.7))) * 43758.5453) - 0.5) * 0.12, 1.0 - (r - 0.5) * 0.12);
		col *= 0.92 + 0.08 * clamp(origin.y / 12.0, 0.0, 1.0);
	}
	ALBEDO = col;
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = mix(roughness, roughness + 0.05, b_refine);
	SPECULAR = 0.25;
}
