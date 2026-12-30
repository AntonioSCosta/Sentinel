shader_type canvas_item;
render_mode unshaded;

// Adapted from SENTINEL's approved regional_light.gdshader (Astra V0.5/V0.6) for R7-B.1.
// Provides natural directional sunlight, subtle drifting cloud shadow & biome warmth variation,
// time-of-day grading (dawn/dusk amber & moonlit night), atmospheric mist, and a soft,
// inviting cartographic fog of war that preserves terrain beauty without leaking hidden info.

uniform sampler2D knowledge : filter_linear, repeat_disable;
uniform vec2 company;
uniform vec2 extent;
uniform float sight;
uniform float dusk;
uniform float amber;
uniform float mist;
uniform bool atlas;

varying vec2 world_px;

void vertex() {
	world_px = VERTEX;
}

void fragment() {
	vec2 p = world_px;
	// Organic domain warp so sunlight, mist and fog edges never follow straight grid lines
	vec2 q = p + vec2(sin(p.y * 0.045) + cos(p.x * 0.031), cos(p.x * 0.052) + sin(p.y * 0.038)) * 8.5;

	float sun = sin(q.x * 0.012 + q.y * 0.018 + TIME * 0.07) * cos(q.y * 0.014 - TIME * 0.045);
	float wind = 0.5 + 0.5 * cos(q.x * 0.009 - q.y * 0.011 + TIME * 0.11 + sin(q.y * 0.022));
	vec3 c = COLOR.rgb * (0.99 + 0.075 * sun - 0.08 * wind);

	// Subtle macro biome variation on greenery so open meadows never look flat or repeated
	float green = smoothstep(0.01, 0.16, c.g - c.b);
	float field = 0.5 + 0.5 * sin(p.x * 0.009 + cos(q.y * 0.024) * 0.6 + sin(p.y * 0.016));
	c *= mix(vec3(1.0), mix(vec3(0.82, 1.01, 1.04), vec3(1.08, 1.02, 0.94), field), green);

	// Warm Iberian sun / dawn-evening golden amber
	c = mix(c, c * vec3(1.13, 0.92, 0.74) + vec3(0.035, 0.009, 0.0), amber);

	// Sombre moonlit night grading (matching SENTINEL's atmospheric night battles)
	float luma = dot(c, vec3(0.29, 0.55, 0.16));
	vec3 moon = mix(c, vec3(luma), 0.40) * vec3(0.45, 0.63, 0.82) + vec3(0.015, 0.044, 0.075);
	c = mix(c, moon, dusk);

	// Soft-edged cartographic fog of war:
	// - Currently visible around company: full clarity & warmth
	// - Previously explored outside sight: gently dimmed (-13%) while staying lush and readable
	// - Unknown territory: muted warm-slate parchment mist with gentle cloud drift (never black)
	vec2 uv_k = clamp(q / max(extent, vec2(1.0)), vec2(0.0), vec2(1.0));
	float known_mask = smoothstep(0.14, 0.84, texture(knowledge, uv_k).r);
	float hidden = 1.0 - known_mask;
	float faraway = smoothstep(sight - 24.0, sight + 28.0, distance(p, company));
	if (!atlas) {
		c *= 1.0 - 0.13 * faraway;
		float fog_luma = dot(c, vec3(0.29, 0.55, 0.16));
		vec3 fog = mix(c, vec3(fog_luma), 0.44) * vec3(0.81, 0.83, 0.82);
		fog += vec3(0.055, 0.052, 0.042) * (0.85 + wind * 0.75 + sun * 0.35);
		c = mix(c, fog, hidden);
	}

	// Restrained overcast / river-valley atmospheric mist
	c = mix(c, vec3(0.58, 0.64, 0.64) * (1.0 - dusk * 0.52), mist * (0.32 + 0.68 * wind));

	// Soft parchment atlas edge framing
	vec2 edge = min(p, extent - p);
	c *= 0.82 + 0.18 * smoothstep(0.0, 75.0, min(edge.x, edge.y));
	COLOR = vec4(c, COLOR.a);
}
