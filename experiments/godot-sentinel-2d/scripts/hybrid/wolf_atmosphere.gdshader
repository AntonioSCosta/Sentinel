shader_type canvas_item;
render_mode unshaded;
// SENTINEL Hybrid Combat V2 — Natural Atmospheric Color Grade.
// Subtle, restrained Iberian mountain tone: calms bright storybook greens without artificial
// dark smog overlays, keeping Astra's terrain, natural tree shadows, and warriors crisp and raw.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int mood = 0;        // 0 = Overcast Mist, 1 = Storm Rain, 2 = Night
uniform float time = 0.0;
uniform float hurt = 0.0;
uniform float paused = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_tex, uv).rgb;

	// 1. Subtle natural desaturation of bright yellow-greens; preserve natural earth, steel, crimson & fire
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float green_excess = clamp((col.g - max(col.r, col.b)) * 2.2, 0.0, 1.0);
	float red_accent = clamp((col.r - max(col.g, col.b)) * 2.0, 0.0, 1.0);
	float base_desat = (mood == 0) ? 0.22 : ((mood == 1) ? 0.14 : 0.10);
	float desat = clamp(base_desat + green_excess * 0.26 - red_accent * 0.18, 0.0, 0.54);
	col = mix(col, vec3(lum), desat);

	// 2. Clean, raw lighting balance (never crushes terrain shadows into pitch-black patches)
	col = clamp((col - 0.5) * 1.05 + 0.5, 0.0, 1.0);
	vec3 mood_tint = (mood == 0) ? vec3(0.94, 0.96, 0.98) : ((mood == 1) ? vec3(0.90, 0.94, 0.98) : vec3(0.88, 0.92, 0.98));
	col *= mood_tint;

	// 3. Whisper-light drifting ridge mist near the upper/lower horizon only (center stays 100% crisp)
	vec2 m_uv = uv * vec2(3.2, 2.0) + vec2(time * 0.018, -time * 0.006);
	float mist = noise(m_uv);
	float edge_band = smoothstep(0.32, 0.95, abs(uv.y - 0.5) * 1.85);
	float mist_amt = ((mood == 0) ? 0.07 : ((mood == 1) ? 0.09 : 0.05)) * smoothstep(0.45, 0.88, mist) * edge_band;
	vec3 mist_col = (mood == 2) ? vec3(0.18, 0.24, 0.30) : vec3(0.54, 0.58, 0.60);
	col = mix(col, mist_col, mist_amt);

	// 4. Very light, natural edge vignette (no heavy artificial dark border)
	vec2 centered = (uv - 0.5) * vec2(1.12, 1.0);
	float vig = smoothstep(0.48, 0.96, length(centered));
	col *= (1.0 - vig * (0.16 + paused * 0.12));
	if (paused > 0.01) {
		float pl = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(pl) * vec3(0.92, 0.94, 0.97), paused * 0.20);
	}
	if (hurt > 0.005) {
		col = mix(col, vec3(0.40, 0.04, 0.04), vig * hurt * 0.55);
	}

	COLOR = vec4(col, 1.0);
}
