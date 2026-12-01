shader_type spatial;
// Opaque trunks and branches of the pack trees with the pack's colour and normal maps and the same dithered LOD
// cross-fade as the leaves, so branches never pop in when the camera approaches.
#include "res://shaders/lod_dither.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float use_normal = 1.0;
uniform float roughness = 0.9;
varying float inst_dist;

void vertex() {
	inst_dist = distance(MODEL_MATRIX[3].xyz, lod_cam);
}

void fragment() {
	if (lod_discard(inst_dist, FRAGCOORD.xy)) discard;
	ALBEDO = texture(albedo_tex, UV).rgb * albedo.rgb;
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
}
