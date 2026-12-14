// Opaque LOD cross-fade. Both LOD meshes are drawn inside the band [lod_fade.x, lod_fade.y] (metres from the
// camera); each discards the complementary half of a 4x4 Bayer pattern, so the switch dissolves without leaving the
// opaque pipeline (no alpha blending, no sorting). Distance is per instance (its origin), so a tree changes as a
// whole instead of showing a moving seam. lod_cam is a global uniform set every frame by main.gd.
global uniform vec3 lod_cam;
uniform float lod_index = 0.0;            // 0 = near mesh (fades out), 1 = far mesh (fades in)
uniform vec2 lod_fade = vec2(110.0, 140.0);

float lod_bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

bool lod_discard(float inst_dist, vec2 frag) {
	float t = clamp((inst_dist - lod_fade.x) / max(lod_fade.y - lod_fade.x, 0.001), 0.0, 1.0);
	float b = lod_bayer(frag);
	return lod_index < 0.5 ? t > b : t <= b;
}

// See-through (scripts/readability.gd, F7): vegetation between the camera and the fight dissolves in the same Bayer
// dither, never fully (a quarter of the pixels stay so the tree still reads). see_focus = (focus xyz, radius); w = 0 is off.
global uniform vec4 see_focus;

bool see_discard(vec3 wpos, vec2 frag) {
	if (see_focus.w <= 0.0) return false;
	vec3 a = lod_cam;
	vec3 ab = see_focus.xyz - a;
	float len2 = max(dot(ab, ab), 0.001);
	float u = dot(wpos - a, ab) / len2;
	if (u <= 0.0 || u >= 1.0) return false;           // behind the camera or beyond the focus
	float d = distance(wpos, a + ab * u);
	float r = see_focus.w * mix(0.55, 1.0, clamp(u, 0.0, 1.0));   // narrower near the lens, full around the fight
	float k = 1.0 - smoothstep(r * 0.45, r, d);
	k *= smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.9, 1.0, u));
	return k * 0.8 > lod_bayer(frag);
}
