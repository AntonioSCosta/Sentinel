shader_type sky;
// Static high stratus. The sky's radiance map supplies the same colours to the stream and shaded slopes.
uniform sampler2D banks : filter_linear_mipmap, repeat_enable;
void sky() {
	vec3 d = EYEDIR;
	vec3 sun = LIGHT0_DIRECTION;
	float mu = max(0.,dot(d,sun));
	float a = clamp(d.y,0.,1.);
	float grazing = exp(-a*5.2);
	vec3 far_sky = mix(vec3(.46,.606,.805),vec3(1.24,.785,.42),pow(mu,4.0));
	vec3 light = mix(vec3(.056,.136,.254),far_sky,grazing);
	if (d.y > .001) {
		vec2 uv = d.xz*vec2(.13,.21)/(d.y+.035);
		float layer = texture(banks,uv).r*.76 + texture(banks,uv*2.3+.44).r*.24;
		float cover = smoothstep(.38,.60,layer)*smoothstep(.045,.24,a);
		vec3 cloud = mix(vec3(.194,.241,.287),vec3(1.07,.782,.57),pow(mu,5.));
		light = mix(light,cloud*(1.64-layer),cover*.91);
		light += vec3(1.,.68,.37) * (pow(mu,13.)*.66 + pow(mu,110.)*1.4 + pow(mu,950.)*2.4) * (1.-cover*.7);
		light += vec3(10.,7.4,4.)*smoothstep(.99987,.99996,mu)*(1.-cover*.72);
	} else {
		light = mix(far_sky,vec3(.146,.124,.107),smoothstep(.0,.32,-d.y));
	}
	COLOR = light;
}
