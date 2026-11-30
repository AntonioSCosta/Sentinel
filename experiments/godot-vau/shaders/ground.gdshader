shader_type spatial;
// Presentation ground: the tactical palette (vertex colours baked by flora.js) is kept as the macro tint, so the
// readable layout of the battlefield does not change, but the surface is built from real PBR material (colour, normal,
// roughness) blended by a splat map computed from the tactical terrain kinds, with two tilings per layer to hide
// repetition, slope-driven rock, wet banks and road wear.
uniform sampler2D splat : filter_linear, repeat_disable;      // r grass, g dry, b rock, a road/trail
uniform sampler2D splat2 : filter_linear, repeat_disable;     // r wet (stream proximity), g leaf litter (woods)
uniform sampler2D t_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_grass : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_dry : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_rock : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_road : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_road : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 origin = vec2(-96.0, -96.0);
uniform vec2 extent = vec2(433.0, 373.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.55;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
varying vec3 wpos;
varying vec3 vcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR.rgb;
}

vec3 tri(sampler2D t, vec2 p, float s1, float s2) {   // two tilings with an offset rotation: no visible repetition
#ifdef GROUND_LITE
	return texture(t, p / s2).rgb;   // low preset: one tiling (the macro noise already breaks repetition at distance)
#else
	vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
	return mix(texture(t, p / s1).rgb, texture(t, q / s2 + 0.37).rgb, 0.5);
#endif
}

void fragment() {
	vec2 suv = (wpos.xz - origin) / extent;
	vec4 sp = texture(splat, suv);
	vec4 sp2 = texture(splat2, suv);
	float macro = texture(noise_tex, wpos.xz / 70.0).r;
	float meso = texture(noise_tex, wpos.xz / 9.0 + 0.3).r;
	// slope pushes rock in
	float slope = 1.0 - clamp(NORMAL.y, 0.0, 1.0);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float rock_w = clamp(sp.b + smoothstep(0.30, 0.55, 1.0 - wn.y), 0.0, 1.0);
	float w_g = sp.r * (1.0 - rock_w), w_d = sp.g * (1.0 - rock_w), w_r = rock_w, w_p = sp.a * (1.0 - rock_w * 0.6);
	float sum = max(w_g + w_d + w_r + w_p, 0.001);
	w_g /= sum; w_d /= sum; w_r /= sum; w_p /= sum;
	vec3 cg = tri(t_grass, wpos.xz, 3.2, 7.1), cd = tri(t_dry, wpos.xz, 2.6, 6.3), cr = tri(t_rock, wpos.xz, 2.2, 5.0), cp = tri(t_road, wpos.xz, 1.8, 4.3);
	vec3 alb = cg * w_g + cd * w_d + cr * w_r + cp * w_p;
	// keep the tactical palette as the macro tint (luminance-normalised so textures still carry the detail)
	float lum = dot(alb, vec3(0.299, 0.587, 0.114));
	vec3 tint = vcol / max(dot(vcol, vec3(0.299, 0.587, 0.114)), 0.01);
	alb = mix(alb, lum * tint * 1.25, tint_strength);
	alb *= 0.82 + 0.36 * macro + 0.12 * (meso - 0.5);                 // large-scale patchiness
	alb = mix(alb, alb * vec3(0.55, 0.52, 0.42), sp2.g * 0.55);        // leaf litter under woods
	alb = mix(alb, alb * vec3(0.5, 0.55, 0.5), sp2.r * 0.6);           // wet banks: darker, cooler
	ALBEDO = alb;
#ifndef GROUND_LITE   // low preset: no normal maps (8 texture samples per pixel instead of 28)
	vec3 nm = mix(mix(tri(n_grass, wpos.xz, 3.2, 7.1), tri(n_dry, wpos.xz, 2.6, 6.3), w_d / max(w_g + w_d, 0.001)), mix(tri(n_road, wpos.xz, 1.8, 4.3), tri(n_rock, wpos.xz, 2.2, 5.0), w_r), clamp(w_r + w_p, 0.0, 1.0));
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_strength;
#endif
	ROUGHNESS = mix(0.95, 0.45, sp2.r) * (0.9 + 0.1 * meso);
	SPECULAR = 0.25 + 0.4 * sp2.r;
}
