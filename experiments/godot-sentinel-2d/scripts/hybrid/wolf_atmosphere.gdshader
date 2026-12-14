shader_type canvas_item;
render_mode unshaded;
// SENTINEL Hybrid Combat V2 — "Wolf Guerrilla" Atmospheric Grade & Mountain Mist.
// Reversible full-screen post-grade applied only in scenes/hybrid_combat.tscn.
// Strips storybook saturation, hardens contrast into iron/slate shadows, preserves steel/crimson/ember accents,
// and drifts low mountain mist along the gorge without obscuring combat silhouettes.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int mood = 0;        // 0 = Overcast Wolf Mist, 1 = Storm Rain, 2 = Wolf Night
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

	// 1. Selective desaturation: calm overly lush greens while keeping crimson/fire/steel sharp
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float green_excess = clamp((col.g - max(col.r, col.b)) * 2.4, 0.0, 1.0);
	float red_accent = clamp((col.r - max(col.g, col.b)) * 2.2, 0.0, 1.0);
	float base_desat = (mood == 0) ? 0.34 : ((mood == 1) ? 0.24 : 0.18);
	float desat = clamp(base_desat + green_excess * 0.36 - red_accent * 0.24, 0.0, 0.72);
	col = mix(col, vec3(lum), desat);

	// 2. Harden contrast & shift shadows into cold Iberian slate / iron (keeps silhouettes crisp inside groves!)
	col = clamp((col - 0.5) * 1.12 + 0.5, 0.0, 1.0);
	vec3 shadow_tint = (mood == 0) ? vec3(0.88, 0.91, 0.94) : ((mood == 1) ? vec3(0.82, 0.88, 0.94) : vec3(0.78, 0.84, 0.93));
	vec3 dark_floor = (mood == 0) ? vec3(0.045, 0.052, 0.060) : vec3(0.024, 0.034, 0.048);
	col = col * shadow_tint * ((mood == 0) ? 0.90 : ((mood == 1) ? 0.92 : 0.95));
	col = mix(dark_floor, col, smoothstep(0.0, 0.92, lum + 0.18));

	// 3. Drifting low mountain mist (stronger near upper/lower valleys, clean in center combat zone)
	vec2 m_uv1 = uv * vec2(3.6, 2.2) + vec2(time * 0.022, -time * 0.008);
	vec2 m_uv2 = uv * vec2(7.2, 4.4) + vec2(-time * 0.014, time * 0.011);
	float mist = noise(m_uv1) * 0.65 + noise(m_uv2) * 0.35;
	float edge_band = smoothstep(0.18, 0.88, abs(uv.y - 0.48) * 1.7 + abs(uv.x - 0.5) * 0.45);
	float mist_strength = ((mood == 0) ? 0.16 : ((mood == 1) ? 0.19 : 0.12)) * smoothstep(0.36, 0.82, mist) * (0.35 + 0.65 * edge_band);
	vec3 mist_col = (mood == 2) ? vec3(0.16, 0.22, 0.28) : vec3(0.46, 0.51, 0.54);
	col = mix(col, mist_col, mist_strength);

	// 4. Austere dark vignette (tightens softly in Tactical Pause; dark arterial pulse on hurt)
	vec2 centered = (uv - 0.5) * vec2(1.18, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.36, 0.92, dist);
	float vig_amt = 0.44 + paused * 0.18;
	col *= (1.0 - vig * vig_amt);
	if (paused > 0.01) {
		float pl = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(pl) * vec3(0.86, 0.90, 0.96), paused * 0.26);
	}
	if (hurt > 0.005) {
		col = mix(col, vec3(0.42, 0.03, 0.03), vig * hurt * 0.72);
	}

	COLOR = vec4(col, 1.0);
}
