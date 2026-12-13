// Fade only fragments immediately in front of the lens. The tactical camera and
// its cursor ray stay in sync, even while passing through an instanced canopy.
float camera_grain(vec2 frag) {
	return fract(52.982 * fract(dot(floor(frag), vec2(.06711056,.00583715))));
}

bool camera_cut(float depth, float grain) {
	return depth < 1.65 && smoothstep(.95, 1.65, depth) <= grain;
}
