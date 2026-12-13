shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Refraction and ripples adapted from shaders/vau/water.gdshader.
// Project both points into world space before comparing their elevations.
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float flow = 0.35;
uniform float refine = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * vec2(.155,.28);
	vec2 wave = texture(ripple, uv - vec2(TIME*flow*.16, TIME*.013)).rg - .5;
	wave += texture(ripple, uv.yx*1.6 + vec2(TIME*.025,-TIME*flow*.29)).gr - .5;
	vec3 n = normalize(vec3(wave.x*.44,1.,wave.y*.44));
	NORMAL = mat3(VIEW_MATRIX)*n;
	float z = texture(depth_tex,SCREEN_UV).r;
	vec4 floor_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1., z, 1.);
	vec3 bottom = (INV_VIEW_MATRIX * vec4(floor_view.xyz / floor_view.w,1.)).xyz;
	float depth = clamp(wpos.y-bottom.y,0.,3.);
	float deep = 1.-exp(-depth*2.15);
	float fresnel = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
	vec3 bed = textureLod(screen_tex,SCREEN_UV+wave*.018*deep,0.).rgb;
	vec3 pool = mix(vec3(.103,.178,.13),vec3(.013,.052,.059),deep);
	float edge = smoothstep(.015,.23,depth);
	float foam = (1.-smoothstep(.035,.18,depth)) * smoothstep(.048,.26,wave.x+wave.y);
	ALBEDO = pool + vec3(.32,.33,.29)*foam;
	EMISSION = bed * (.48 - .37*deep) * (1.-fresnel) + vec3(.004,.015,.017)*deep;
	ROUGHNESS = mix(.19,.28,refine) + .09*wave.y;
	SPECULAR = .54;
	ALPHA = clamp((.38+.52*deep+.28*fresnel)*edge + .3*foam,0.,.97);
}
