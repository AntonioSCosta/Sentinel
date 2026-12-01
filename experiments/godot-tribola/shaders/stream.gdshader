shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Tribola stream (based on shaders/vau/water.gdshader, godot-vau-live @ da87861): animated ripples, a refracted view
// of the bed through the screen texture, depth-based colour (clear at the edges, dark green-brown where deep), a
// fresnel sky sheen and soft foam where it runs shallow over stones.
uniform sampler2D ripple : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 shallow : source_color = vec3(0.46, 0.52, 0.40);
uniform vec3 deep : source_color = vec3(0.07, 0.12, 0.10);
uniform vec3 sky : source_color = vec3(0.72, 0.78, 0.84);
uniform float flow = 0.35;
varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = wpos.xz / 4.0;
	vec3 n1 = texture(ripple, uv + vec2(TIME * flow * 0.12, TIME * 0.02)).rgb;
	vec3 n2 = texture(ripple, uv * 1.9 + vec2(TIME * flow * 0.2, -TIME * 0.03)).rgb;
	vec3 nm = normalize(n1 + n2 - 1.0 + vec3(0.0, 0.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.7;
	// water thickness from the scene depth behind the surface
	float zb = texture(depth_tex, SCREEN_UV).r;
	vec4 vb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zb, 1.0);
	vb.xyz /= vb.w;
	float thickness = clamp(VERTEX.z - vb.z, 0.0, 4.0);
	float d = 1.0 - exp(-thickness * 2.2);
	vec2 off = (nm.xy - 0.5) * 0.025 * d;
	vec3 bed = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	vec3 tint = mix(shallow, deep, d);
	vec3 col = mix(bed * shallow * 1.6, tint, smoothstep(0.0, 0.9, d));
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	col = mix(col, sky, fres * 0.55);
	float foam = (1.0 - smoothstep(0.03, 0.18, thickness)) * smoothstep(0.55, 0.8, texture(ripple, uv * 3.0 + TIME * 0.1).r);
	col = mix(col, vec3(0.86, 0.86, 0.82), foam * 0.6);
	ALBEDO = col;
	EMISSION = col * 0.12;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	ALPHA = clamp(0.35 + d * 0.65 + fres * 0.2, 0.0, 1.0) * smoothstep(0.0, 0.05, thickness);
}
