shader_type spatial;
// One raindrop as the eye sees it (W-WEATHER): a thin streak as long as the drop falls in one exposure,
// faint, soft at both ends. Unshaded and tinted by `light` (the ambient and sun of the hour, handed in by
// WeatherFx), so rain at midnight is as dark as the night and a flash of lightning whitens it. A drop is
// thinner than a pixel beyond a few metres: the quad is widened to a pixel and a half there, so it neither
// crawls nor vanishes.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 light = vec3(0.5);
uniform vec3 tint : source_color = vec3(0.80, 0.82, 0.86);
uniform float opacity = 0.5;
uniform float width = 0.012;
uniform float fade_from = 16.0;
uniform float fade_to = 24.0;

varying float v_alpha;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float away = distance(centre, CAMERA_POSITION_WORLD);
	float pixel = 2.0 * away / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = max(width, pixel * 1.6);
	VERTEX.x = sign(VERTEX.x) * wide * 0.5 / max(length(MODEL_MATRIX[0].xyz), 0.001);
	// A drop at arm's length is a blur the eye hardly holds; the rain is the many further off.
	v_alpha = opacity * mix(0.3, 1.0, smoothstep(1.5, 8.0, away)) * smoothstep(0.5, 1.5, away) * (1.0 - smoothstep(fade_from, fade_to, away)) * (0.55 + 0.45 * INSTANCE_CUSTOM.x);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
	ALBEDO = tint * light;
	ALPHA = v_alpha * across * along;
}
