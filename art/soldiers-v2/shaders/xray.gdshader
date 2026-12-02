// Silhouette of a soldier where something stands between him and the camera (canopy, heath, a tor): a second pass
// on the body that draws only the fragments lying well behind the depth already in the buffer. The 0.6 m margin keeps
// the soldier's own limbs from drawing over his body. Readability aid for the tactical view; off in the films.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.95, 0.85, 0.55, 0.5);
uniform float margin = 0.6;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene = -v.z / v.w;
	float self = -VERTEX.z;
	if (self < scene + margin) discard;
	// a soft rim so the silhouette reads as a shape, not a flat stain
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (0.55 + 0.45 * rim);
}
