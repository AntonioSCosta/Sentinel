shader_type spatial;
render_mode cull_disabled;
// Stream: animated micro-ripples from a noise normal, fresnel-driven opacity and a soft sun glint.
uniform sampler2D ripple : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 shallow : source_color = vec3(0.62, 0.74, 0.70);
uniform vec3 deep : source_color = vec3(0.16, 0.30, 0.30);
varying vec3 wpos;
varying vec3 vcol;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; vcol = COLOR.rgb; }
void fragment() {
	vec2 uv = wpos.xz / 5.0;
	vec3 n1 = texture(ripple, uv + vec2(TIME * 0.05, TIME * 0.02)).rgb;
	vec3 n2 = texture(ripple, uv * 1.7 + vec2(-TIME * 0.03, TIME * 0.045)).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0 + vec3(0.0, 0.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 col = mix(deep, shallow, 0.3 + 0.2 * clamp(length(vcol), 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	ALPHA = clamp(0.62 + fres * 0.35, 0.0, 0.95);
	EMISSION = col * 0.03;
}
