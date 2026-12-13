shader_type spatial;
#include "res://shaders/near_fade.gdshaderinc"
#include "res://shaders/granite.gdshaderinc"

varying vec3 wp;
varying vec3 wn;
varying float tint;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	tint = fract(dot(MODEL_MATRIX[3].xz, vec2(.271,.483)));
}
void fragment() {
	if (-VERTEX.z < 1.65 && camera_cut(-VERTEX.z, camera_grain(FRAGCOORD.xy))) discard;
	vec3 n = normalize(wn);
	vec3 d;
	vec3 albedo = granite(wp, n, 1.0-smoothstep(12.0,46.0,length(VERTEX)),d);
	ALBEDO = albedo * mix(vec3(.77,.8,.83),vec3(1.1,1.03,.96),tint) * COLOR.r;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + (d - n*dot(n,d))*.84));
	AO = COLOR.r;
	ROUGHNESS = .83;
	SPECULAR = .21;
}
