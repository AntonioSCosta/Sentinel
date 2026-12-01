shader_type spatial;
render_mode cull_disabled;
// Procedural grass tufts: vertex colour (dark base, lighter tip) times the per-instance tint, a gentle wind sway
// weighted by blade height and soft back-lighting. Kept matte so blades in shade do not turn pale.
uniform float wind : hint_range(0.0, 2.0) = 1.4;
uniform float sway_height = 0.5;
varying vec3 origin;

void vertex() {
	origin = MODEL_MATRIX[3].xyz;
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	float ph = origin.x * 0.37 + origin.z * 0.29;
	VERTEX.x += sin(TIME * 1.7 + ph) * 0.05 * k * k * wind;
	VERTEX.z += cos(TIME * 1.3 + ph) * 0.04 * k * k * wind;
}

void fragment() {
	float r = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = COLOR.rgb * (0.85 + 0.3 * r);
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = COLOR.rgb * 0.35;
}
