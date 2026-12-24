shader_type spatial;
// A flake of snow or of ash (W-WEATHER): a soft camera-facing fleck, unshaded and tinted by `light` like the
// rain, never smaller than a pixel. `ember` of them (ash only) still glow a dull orange by their own light.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 light = vec3(0.5);
uniform vec3 tint : source_color = vec3(0.9, 0.92, 0.96);
uniform float opacity = 0.7;
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ember_colour : source_color = vec3(1.0, 0.36, 0.08);
uniform float fade_from = 14.0;
uniform float fade_to = 22.0;

varying float v_alpha;
varying float v_glow;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float away = distance(centre, CAMERA_POSITION_WORLD);
	float size = length(MODEL_MATRIX[0].xyz);
	float pixel = 2.0 * away / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float grow = max(1.0, pixel * 1.4 / max(size, 0.0001));
	VERTEX.xy *= grow;
	float life = INSTANCE_CUSTOM.y;
	v_alpha = opacity / (grow * grow) * smoothstep(0.4, 1.6, away) * (1.0 - smoothstep(fade_from, fade_to, away)) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.85, 1.0, life));
	v_glow = step(1.0 - ember, fract(float(INSTANCE_ID) * 0.61803)) * (1.0 - smoothstep(0.2, 0.9, life));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = mix(tint * light, ember_colour * 1.6, v_glow);
	ALPHA = v_alpha * (1.0 - smoothstep(0.35, 1.0, r));
}
