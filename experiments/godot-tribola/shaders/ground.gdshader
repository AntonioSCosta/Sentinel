shader_type spatial;
// Tribola, from shaders/vau/ground.gdshader. Mesh masks still come from Valley.
// The first UV component is signed distance from the road.
#include "res://shaders/granite.gdshaderinc"
uniform sampler2D t_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_grass : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_dry : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_road : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_road : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float refine = 0.0;
uniform vec3 camera_position;
uniform sampler2D contacts : filter_linear_mipmap, repeat_disable;
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = VERTEX;
	wnorm = NORMAL;
}

void fragment() {
	vec3 n = normalize(wnorm);
	float range_m = distance(wpos,camera_position);
	float close = 1.0-smoothstep(9.0,38.0,range_m);
	vec2 p = wpos.xz;
	float broad = texture(noise_tex, p/154.0).r;
	float patch = texture(noise_tex, p/36.0 + .3).r;
	float grit = texture(noise_tex, p/6.4).r;
	float rough = (patch-.5)*.8 + (grit-.5)*.65;
	float wet = UV2.x;
	float litter = UV2.y;
	float steep = 1.0-smoothstep(.68,.87,n.y + .1*rough);
	float trail = clamp(COLOR.a + rough * COLOR.a * (1.-COLOR.a) * 2.4,0.,1.);
	float exposed = clamp(max(COLOR.b,steep)*(1.-trail),0.,1.);
	float dry = smoothstep(.09,.87, COLOR.g + (broad-.4)*.68 + rough*.58 + .17 - wet*.46);
	float grass = (1.-dry)*(1.-exposed)*(1.-trail);
	dry *= (1.-exposed)*(1.-trail);
	vec3 col = vec3(0.0);
	vec3 bump = vec3(0.0);
	p += (vec2(broad,patch)-.5)*.67*refine;
	if (grass > .005) {
		vec3 turf = texture(t_grass,p/4.15).rgb;
		float y = dot(turf,vec3(.25,.65,.1));
		vec3 olive = mix(vec3(.76,1.12,.54),vec3(1.92,1.58,.65),smoothstep(.26,.67,broad + .25*rough));
		col += mix(turf,vec3(y),.6) * olive * grass;
		bump.xz += (texture(n_grass,p/4.15).rg*2.-1.) * grass;
	}
	if (dry > .005) {
		vec2 soil_uv = mat2(vec2(.8,.6),vec2(-.6,.8))*p/3.6;
		col += texture(t_dry,soil_uv).rgb * vec3(1.27,1.14,.91) * dry;
		vec2 s = texture(n_dry,soil_uv).rg*2.-1.;
		bump.xz += vec2(.8*s.x+.6*s.y,.8*s.y-.6*s.x)*dry;
	}
	if (trail > .005) {
		// Interrupt the two wheel ruts with stones, wash them out near the ford.
		float r = abs(UV.x + .14*(patch-.5) + .043*(grit-.5));
		float width = max(.055, fwidth(r)*.65);
		float rut = (1.-smoothstep(.055,.105+width,abs(r-.76))) * smoothstep(.2,.52,patch);
		float verge = smoothstep(1.2,2.38,r + rough*.36);
		vec3 gravel = texture(t_road,p/2.5).rgb;
		vec3 dust = texture(t_dry,p/1.38).rgb;
		vec3 track = mix(dust,gravel,.22+.61*verge);
		track *= mix(vec3(1.67,1.46,1.19),vec3(1.05,.95,.84),verge);
		col += track * (1.-.39*rut) * trail;
		bump.xz += (texture(n_road,p/2.5).rg*2.-1.) * trail * (.34+.64*verge);
	}
	if (exposed > .005) {
		vec3 grain_n;
		vec3 rock = granite(wpos,n,close,grain_n);
		col += rock * exposed;
		bump += grain_n * exposed;
	}
	if (close > .005 && exposed < .9) {
		vec2 chips = texture(n_road,p/.88).rg*2.-1.;
		bump.xz += chips * close * .29;
		col *= 1. + close * (grit-.5)*.37;
	}
	col *= (1.0 + .56*(broad-.5) + .46*(patch-.5)) * (1.0 - litter*.37);
	col *= mix(vec3(1.),vec3(.47,.63,.54),wet*(1.-trail*.6));
	// Sub-canopy occlusion and soft shadows past the last cascade.
	vec2 coord = (wpos.xz+80.)/vec2(400.,320.);
	vec2 cover = texture(contacts,clamp(coord,vec2(0.),vec2(1.))).rg;
	float outside = max(abs(coord.x-.5),abs(coord.y-.5));
	float farland = smoothstep(.47,.59,outside);
	float shade = 1.-(.69*cover.r + .52*cover.g*smoothstep(104.,173.,range_m));
	col *= mix(vec3(1.),vec3(.49,.54,.63),farland);
	col *= mix(max(.21,shade),1.,farland);
	col *= 1. + .19*(grit-.5)*(1.-steep);
	ALBEDO = col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + (bump - n*dot(n,bump))*.83));
	ROUGHNESS = mix(.94,.59,wet) - exposed*.055;
	SPECULAR = .19 + wet*.15;
}
