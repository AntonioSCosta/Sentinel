// Opaque LOD cross-fade. Both LOD meshes are drawn inside the band [lod_fade.x, lod_fade.y] (metres from the
// camera); each discards the complementary half of an interleaved pattern, so the switch dissolves without leaving the
// opaque pipeline (no alpha blending, no sorting). Distance is per instance (its origin), so a tree changes as a
// whole instead of showing a moving seam. lod_cam is a global uniform set every frame by main.gd.
#include "res://shaders/near_fade.gdshaderinc"
global uniform vec3 lod_cam;
uniform float lod_index = 0.0;            // 0 = near mesh (fades out), 1 = far mesh (fades in)
uniform vec2 lod_fade = vec2(110.0, 140.0);

// Godot culls the tile by its centre. Place individual fades inside the overlapping
// interval, even for an oak 40 m from the centre of its tile.
instance uniform vec3 lod_centre;
float lod_distance(vec3 origin) {
	float tile = distance(lod_centre, lod_cam);
	float width = max(.001, lod_fade.y - lod_fade.x);
	float offset = clamp((distance(origin, lod_cam) - tile) / 42., -1., 1.);
	return (tile - lod_fade.x) / width + offset * .32;
}

bool lod_discard(float inst_dist, vec2 frag, float depth) {
	float t = smoothstep(.32, .68, inst_dist);
	float grain = camera_grain(frag);
	if (camera_cut(depth, grain)) return true;
	return lod_index < .5 ? t > grain : t <= grain;
}
