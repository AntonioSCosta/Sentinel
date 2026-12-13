// Both the exposed wall and the freestanding blocks share the same world-sized grain.
// Unpack the two tangent axes explicitly. The height field has no authored tangents.
uniform sampler2D t_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_rock : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

vec3 granite(vec3 p, vec3 n, float near_mix, out vec3 detail) {
	vec3 b = n*n;
	b *= b;
	b /= max(dot(b,vec3(1.0)), 0.0001);
	vec2 uv = vec2(p.x - p.z * 0.52, p.y * 0.93 + p.z * 0.39);
	vec2 field = vec2(texture(noise_tex, uv/42.0).r, texture(noise_tex, uv/12.5).r);
	vec3 q = p * 0.175 + (field.xyx-0.5) * vec3(0.13,0.07,0.16);
	vec3 rock = vec3(0.0);
	detail = vec3(0.0);
	if (b.x > 0.015) {
		rock += b.x * texture(t_rock,q.zy).rgb;
		detail.zy += b.x * (texture(n_rock,q.zy).rg*2.0-1.0);
	}
	if (b.y > 0.015) {
		rock += b.y * texture(t_rock,q.xz).rgb;
		detail.xz += b.y * (texture(n_rock,q.xz).rg*2.0-1.0);
	}
	if (b.z > 0.015) {
		rock += b.z * texture(t_rock,q.xy).rgb;
		detail.xy += b.z * (texture(n_rock,q.xy).rg*2.0-1.0);
	}
	float stain = texture(noise_tex, vec2(uv.x*.027+field.y*.049, p.y*.013+p.z*.004)+.13).r;
	float lichen = smoothstep(0.59,0.76, field.y + 0.10*n.y + (field.x-0.5)*0.49);
	rock = mix(rock, vec3(dot(rock,vec3(.29,.57,.14))), 0.58);
	rock *= mix(vec3(.245,.265,.31), vec3(.76,.732,.70), smoothstep(.18,.87,field.x));
	rock *= mix(.64,1.12,smoothstep(.22,.75,stain));
	// Oblique jointing and weathered seams. Low contrast on the sunlit caps.
	vec2 split = vec2(uv.x + .26*uv.y, uv.y*.63 - uv.x*.13);
	float fault = texture(noise_tex, split / 23. + field * .037).r;
	float seam = 1.-smoothstep(.004,.038 + fwidth(fault),abs(fault-.46));
	rock *= 1.-.33*seam*(1.-.8*abs(n.y));
	rock *= mix(vec3(1.0), vec3(.63,.69,.43), lichen);
	if (near_mix > .001) {
		vec2 face = b.y > 0.5 ? p.xz : (b.x > b.z ? p.zy : p.xy);
		float fleck = texture(grain, face/1.53).r;
		rock *= mix(1.0,clamp(fleck*6.4,.51,1.6),near_mix*.69);
	}
	return rock;
}
