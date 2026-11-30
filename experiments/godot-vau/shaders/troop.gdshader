shader_type spatial;
// Soldiers in the presentation variant: vertex-coloured kit as before, plus readability at tactical distance —
// a side-coloured rim (fresnel) and a slight value lift that grow with camera distance, so a band reads against the
// ground without large markers. sel = 1 brightens the rim of the selected bands.
uniform vec3 side_color : source_color = vec3(0.96, 0.86, 0.58);
uniform float sel = 0.0;
uniform float rim_near = 28.0;
uniform float rim_far = 130.0;

void fragment() {
	float d = length(VERTEX);
	float k = smoothstep(rim_near, rim_far, d);
	vec3 c = COLOR.rgb;
	c = mix(c, c * 1.22 + vec3(0.035), k * 0.7);
	ALBEDO = c;
	ROUGHNESS = 0.88;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	EMISSION = side_color * (fr * (0.12 + 0.8 * k + 0.55 * sel) + k * 0.10 + sel * 0.06);
}
