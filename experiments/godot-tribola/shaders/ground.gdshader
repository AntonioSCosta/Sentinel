shader_type spatial;
// Tribola ground. Adapted from shaders/vau/ground.gdshader (godot-vau-live @ da87861): PBR blend of the Poly Haven
// layers with weights from the mesh (COLOR = grass, dry, rock, road; UV2 = wet, litter). Granite on steep faces is
// projected triplanar so the wall does not stretch. For a GTX 1060-class budget each layer is sampled once and only
// where its weight matters (dynamic branches); a low-frequency noise breaks repetition instead of a second tiling.
// refine = 1 (A1): the UVs are warped by the macro/meso noise, grass gets a second, rotated sampling so the 4 m
// tiling stops reading, the grass/earth boundary is jittered at metre scale, and the earth underfoot gets a finer
// grit. Three extra fetches, all inside the refined branch; the road, its layout and the vertex weights are untouched.
uniform sampler2D t_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_grass : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_dry : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D n_rock : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_road : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_road : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.1;
uniform vec3 grass_tint : source_color = vec3(0.80, 0.90, 0.56);
uniform vec3 dry_tint : source_color = vec3(1.0, 0.88, 0.66);
uniform vec3 rock_tint : source_color = vec3(0.70, 0.69, 0.66);
uniform float refine : hint_range(0.0, 1.0) = 0.0;
uniform vec3 camera_position : source_color;
varying vec3 wpos;
varying vec3 wnorm;
varying vec4 wts;
varying vec2 extra;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wts = COLOR;
	extra = UV2;
}

void fragment() {
	vec3 n = normalize(wnorm);
	float macro = texture(noise_tex, wpos.xz / 70.0).r;
	float meso = texture(noise_tex, wpos.xz / 9.0 + 0.3).r;
	float steep = smoothstep(0.66, 0.42, n.y);
	float w_r = clamp(wts.b + steep * (1.0 - wts.a), 0.0, 1.0);
	float w_p = wts.a * (1.0 - w_r * 0.6);
	float w_g = wts.r * (1.0 - w_r), w_d = wts.g * (1.0 - w_r);
	if (refine > 0.5) {
		// the painted weights meet along contour lines; a metre-scale patch noise lets grass and earth overlap so the
		// boundary frays instead of running as a clean line
		float patch = meso - 0.5;   // reuses the 9 m noise already sampled: no extra fetch
		w_g = clamp(w_g + patch * 0.10, 0.0, 1.0);
		w_d = clamp(w_d - patch * 0.06, 0.0, 1.0);
	}
	float sum = max(w_g + w_d + w_r + w_p, 0.001);
	w_g /= sum; w_d /= sum; w_r /= sum; w_p /= sum;
	vec2 p = wpos.xz;
	if (refine > 0.5) p += (vec2(macro, meso) - 0.5) * 1.7;   // breaks the texture grid without another tiling
	vec3 alb = vec3(0.0);
	vec3 nm = vec3(0.0);
	if (w_g > 0.02) {
		vec3 ga = texture(t_grass, p / 4.2).rgb;
		if (refine > 0.5) ga = mix(ga, texture(t_grass, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / 9.7).rgb, 0.28);
		alb += ga * grass_tint * w_g;
		nm += texture(n_grass, p / 4.2).rgb * w_g;
	}
	if (w_d > 0.02) { alb += texture(t_dry, p / 3.6).rgb * dry_tint * w_d; nm += texture(n_dry, p / 3.6).rgb * w_d; }
	if (w_p > 0.02) { alb += texture(t_road, p / 2.8).rgb * vec3(0.92, 0.84, 0.72) * w_p; nm += texture(n_road, p / 2.8).rgb * w_p; }
	if (w_r > 0.02) {
		vec3 b = pow(abs(n), vec3(4.0));
		b /= max(b.x + b.y + b.z, 0.0001);
		vec3 cr = vec3(0.0); vec3 nr = vec3(0.0);
		if (b.x > 0.05) { cr += texture(t_rock, wpos.zy / 3.4).rgb * b.x; nr += texture(n_rock, wpos.zy / 3.4).rgb * b.x; }
		if (b.y > 0.05) { cr += texture(t_rock, wpos.xz / 3.4).rgb * b.y; nr += texture(n_rock, wpos.xz / 3.4).rgb * b.y; }
		if (b.z > 0.05) { cr += texture(t_rock, wpos.xy / 3.4).rgb * b.z; nr += texture(n_rock, wpos.xy / 3.4).rgb * b.z; }
		float lum = dot(cr, vec3(0.299, 0.587, 0.114));
		cr = mix(cr, vec3(lum), 0.45) * rock_tint * (0.78 + 0.36 * texture(noise_tex, wpos.xz / 14.0 + wpos.y / 23.0).r);
		float streak = texture(noise_tex, vec2(wpos.x * 0.09, wpos.y * 0.012 + wpos.z * 0.002)).r;   // rain staining down the faces
		cr *= mix(1.0, 0.62 + 0.5 * smoothstep(0.3, 0.7, streak), steep * 0.8);
		cr = mix(cr, cr * vec3(0.78, 0.86, 0.62), smoothstep(0.55, 0.75, texture(noise_tex, wpos.xz / 5.0 + wpos.y / 7.0).r) * 0.5);   // lichen
		alb += cr * w_r; nm += nr * w_r;
	}
	// close-range detail: fine grit and pebbles under the camera, fading out by 30 m
	float near = 1.0 - smoothstep(6.0, 30.0, distance(wpos, camera_position));
	if (near > 0.01) {
		vec3 grit = texture(t_road, p / 0.75).rgb;
		float g = dot(grit, vec3(0.333)) / 0.42;
		float amp = 0.24 + 0.20 * w_r;
		alb *= mix(1.0, clamp(g, 0.55, 1.45), near * amp * (1.0 - w_p * 0.5));
		nm = mix(nm, texture(n_road, p / 0.75).rgb, near * 0.45 * (1.0 - w_r));
		if (refine > 0.5) alb *= mix(1.0, 0.90 + 0.18 * meso, near * 0.30 * (1.0 - w_r));   // a little more life in bare earth
	}
	alb *= 0.82 + 0.34 * macro + 0.12 * (meso - 0.5);
	alb = mix(alb, alb * vec3(0.55, 0.50, 0.40), extra.y * 0.6);
	alb = mix(alb, alb * vec3(0.42, 0.46, 0.40), extra.x * 0.7);
	ALBEDO = alb;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = mix(mix(0.95, 0.4, extra.x), 0.82, w_r) * (0.9 + 0.1 * meso);
	SPECULAR = 0.25 + 0.4 * extra.x;
}
