shader_type spatial;
// Vegetation, rocks and walls for the presentation variant: the same exported meshes and instance colours, plus
// per-instance colour variation (no two crowns identical), wind sway weighted by height, and a soft rim on leaves.
uniform float wind : hint_range(0.0, 2.0) = 1.0;
uniform float sway_height = 3.0;
uniform float variation : hint_range(0.0, 0.4) = 0.18;
uniform float rock = 0.0;
varying vec3 wpos;
varying float lvy;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	k *= k;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float ph = origin.x * 0.31 + origin.z * 0.23;
	VERTEX.x += (sin(TIME * 1.35 + ph) * 0.045 + sin(TIME * 2.9 + ph * 1.7) * 0.015) * k * wind * (1.0 - rock);
	VERTEX.z += (cos(TIME * 1.1 + ph) * 0.035) * k * wind * (1.0 - rock);
	wpos = origin;
	lvy = VERTEX.y;
}

void fragment() {
	float r = h21(wpos.xz);
	vec3 c = COLOR.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 shift = vec3(1.0 + (r - 0.5) * variation * 1.6, 1.0 + (h21(wpos.zx + 3.1) - 0.5) * variation, 1.0 - (r - 0.5) * variation * 1.2);
	vec3 base = c * shift * (0.82 + 0.3 * h21(wpos.xz * 1.7));
	float lum2 = dot(base, vec3(0.299, 0.587, 0.114));
	vec3 vivid = mix(vec3(lum2), base, 1.0 + 0.9 * (1.0 - rock));               // richer foliage hue
	float grad = 0.78 + 0.32 * clamp(lvy / 5.0, 0.0, 1.0);                      // darker toward the trunk and lower crown
	float leaf = smoothstep(0.7, 1.0, c.g / max(c.r, 0.0001)) * (1.0 - rock);
	vec3 leafc = vec3(lum2) * vec3(0.85, 1.3, 0.5) * 1.7;
	ALBEDO = mix(vivid, leafc, 0.8 * leaf) * mix(1.0, grad, 1.0 - rock);
	ROUGHNESS = rock > 0.5 ? 0.9 : 0.7;
	RIM = 0.12 * (1.0 - rock); RIM_TINT = 1.0;
}
