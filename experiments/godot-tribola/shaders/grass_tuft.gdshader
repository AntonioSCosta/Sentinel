shader_type spatial;
render_mode cull_disabled;
// Procedural grass tufts: vertex colour (dark base, lighter tip) times the per-instance tint, a gentle wind sway
// weighted by blade height and soft back-lighting. Kept matte so blades in shade do not turn pale.
// refine = 1 (A1): the blade is shaded as one thin leaf rather than a painted cone — a darker foot, a small
// desaturation so the tufts sit in the ground colour, almost no specular and only a whisper of back-light.
uniform float wind : hint_range(0.0, 2.0) = 1.4;
uniform float sway_height = 0.5;
uniform float refine : hint_range(0.0, 1.0) = 0.0;
varying vec3 origin;
varying float vk;

void vertex() {
	origin = MODEL_MATRIX[3].xyz;
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	vk = k;
	float gust = .72 + .28 * sin(origin.x * .27 + origin.z * .16 - TIME * 1.4);
	float wind_amp = mix(1.0, .87 * gust, refine);
	float ph = origin.x * 0.37 + origin.z * 0.29;
	VERTEX.x += sin(TIME * 1.7 + ph) * 0.05 * k * k * wind * wind_amp;
	VERTEX.z += cos(TIME * 1.3 + ph) * 0.04 * k * k * wind * wind_amp;
}

void fragment() {
	float r = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	if (refine > 0.5) {
		// foot in the shadow of the clump, tip catching the light; a little hue spread between tufts
		float foot = mix(0.62, 1.0, smoothstep(0.0, 0.85, vk));
		vec3 tint = COLOR.rgb * (0.94 + 0.16 * r) * foot;
		float lum = dot(tint, vec3(0.299, 0.587, 0.114));
		tint = mix(tint, vec3(lum), 0.16);
		ALBEDO = tint * vec3(1.04,.93,.84);
		ROUGHNESS = 0.97;
		SPECULAR = 0.05;
		BACKLIGHT = tint * 0.16;
	} else {
		ALBEDO = COLOR.rgb * (0.85 + 0.3 * r);
		ROUGHNESS = 0.92;
		SPECULAR = 0.15;
		BACKLIGHT = COLOR.rgb * 0.35;
	}
}
