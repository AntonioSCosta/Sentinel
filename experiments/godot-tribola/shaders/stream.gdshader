shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Tribola stream (based on shaders/vau/water.gdshader, godot-vau-live @ da87861): animated ripples, a refracted view
// of the bed through the screen texture, depth-based colour (clear at the edges, dark green-brown where deep), a
// fresnel sky sheen and soft foam where it runs shallow over stones.
// refine = 1 (A1): the bed keeps its own colour instead of being lifted, the sheen is broader and dimmer (no hard
// sun glint), there is almost no emission, and the water thins into the bank over a wider band so the edge stops
// reading as a cut line.
uniform sampler2D ripple : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 shallow : source_color = vec3(0.46, 0.52, 0.40);
uniform vec3 deep : source_color = vec3(0.07, 0.12, 0.10);
uniform vec3 sky : source_color = vec3(0.72, 0.78, 0.84);
uniform float flow = 0.35;
uniform float refine : hint_range(0.0, 1.0) = 0.0;
varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = wpos.xz / 4.0;
	vec3 n1 = texture(ripple, uv + vec2(TIME * flow * 0.12, TIME * 0.02)).rgb;
	vec3 n2 = texture(ripple, uv * 1.9 + vec2(TIME * flow * 0.2, -TIME * 0.03)).rgb;
	vec3 nm = normalize(n1 + n2 - 1.0 + vec3(0.0, 0.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(0.7, 0.45, refine);
	// water thickness from the scene depth behind the surface
	float zb = texture(depth_tex, SCREEN_UV).r;
	vec4 vb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zb, 1.0);
	vb.xyz /= vb.w;
	float thickness = clamp(VERTEX.z - vb.z, 0.0, 4.0);
	float d = 1.0 - exp(-thickness * 2.2);
	vec2 off = (nm.xy - 0.5) * mix(0.025, 0.016, refine) * d;
	vec3 bed = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	vec3 tint = mix(shallow, deep, d);
	vec3 col = mix(bed * mix(1.6, 1.24, refine), tint, smoothstep(0.0, mix(0.9, 0.75, refine), d));
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, mix(4.0, 5.5, refine));
	col = mix(col, sky, fres * mix(0.55, 0.40, refine));
	float foam = (1.0 - smoothstep(mix(0.03, 0.02, refine), mix(0.18, 0.12, refine), thickness)) * smoothstep(0.55, 0.8, texture(ripple, uv * 3.0 + TIME * 0.1).r);
	col = mix(col, vec3(0.86, 0.86, 0.82), foam * mix(0.6, 0.34, refine));
	ALBEDO = col;
	EMISSION = col * mix(0.12, 0.02, refine);
	ROUGHNESS = mix(0.06, 0.11, refine) * mix(1.0, 0.75 + 0.5 * nm.y, refine);
	SPECULAR = mix(0.7, 0.38, refine);
	float edge = smoothstep(0.0, mix(0.05, 0.17, refine), thickness);
	ALPHA = clamp(mix(0.35, 0.26, refine) + d * mix(0.65, 0.62, refine) + fres * mix(0.2, 0.12, refine), 0.0, 1.0) * edge;
}
