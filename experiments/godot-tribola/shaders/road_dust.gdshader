shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D billows : filter_linear_mipmap, repeat_enable;
varying float strength;
varying float phase;
void vertex() {
	phase = INSTANCE_CUSTOM.x;
	float age = fract(phase + TIME * (.066 + INSTANCE_CUSTOM.y*.032));
	vec3 centre = MODEL_MATRIX[3].xyz;
	centre += vec3(age*1.72, .12 + age*.56, sin(age*2.7 + phase*21.)*.46);
	float distance_m = distance(centre,CAMERA_POSITION_WORLD);
	float dust = INSTANCE_CUSTOM.w;
	float size_m = mix(.018,1.52,dust) * (.55 + age*.55 + INSTANCE_CUSTOM.z*.82);
	strength = sin(age*3.14159) * mix(.49,.062,dust);
	strength *= smoothstep(.7,3.,distance_m) * (1.-smoothstep(12.,34.,distance_m));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(centre,1.));
	VERTEX.xy *= vec2(size_m, size_m * (1.-.54*dust));
}
void fragment() {
	vec2 p = UV*2.-1.;
	float soft = max(0.,1.-dot(p,p));
	float grain = texture(billows,UV*.18 + vec2(phase,TIME*.004)).r;
	ALBEDO = vec3(1.,.72,.4);
	ALPHA = soft * soft * strength * smoothstep(.16,.64,grain);
}
