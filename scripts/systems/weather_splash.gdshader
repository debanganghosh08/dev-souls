shader_type spatial;
// Where a drop lands (W-WEATHER): a ring that opens flat on the surface and a short pale jet, gone in a fifth
// of a second. A camera-facing quad a hand wide; INSTANCE_CUSTOM.y is the age as a share of its life.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 light = vec3(0.5);
uniform vec3 tint : source_color = vec3(0.8, 0.84, 0.9);
uniform float opacity = 0.85;
uniform float fade_from = 9.0;
uniform float fade_to = 16.0;

varying float v_age;
varying float v_alpha;

void vertex() {
	v_age = INSTANCE_CUSTOM.y;
	float away = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	v_alpha = opacity * (1.0 - smoothstep(fade_from, fade_to, away)) * smoothstep(0.4, 1.5, away);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	// The ring lies on the ground, so the eye sees it squashed; it opens as it ages.
	float r = length(vec2(p.x, (p.y + 0.55) * 3.2));
	float open = mix(0.2, 0.9, v_age);
	float ring = smoothstep(0.22, 0.0, abs(r - open)) * (1.0 - v_age);
	// The jet: thin, upward, quickest to go.
	float jet = smoothstep(0.1, 0.0, abs(p.x)) * smoothstep(-0.55, -0.4, p.y) * smoothstep(mix(0.1, 0.7, v_age), -0.4, p.y) * (1.0 - smoothstep(0.0, 0.6, v_age));
	ALBEDO = tint * light;
	ALPHA = v_alpha * clamp(ring * 0.7 + jet, 0.0, 1.0);
}
