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
