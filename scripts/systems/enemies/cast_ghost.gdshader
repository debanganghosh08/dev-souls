shader_type spatial;
render_mode cull_back, depth_draw_always, blend_mix, shadows_disabled;
// The Bell-Ringer: the same vertices as cast.gdshader, seen as cold breath on glass.

uniform vec3 tint : source_color = vec3(0.55, 0.62, 0.68);
uniform float body : hint_range(0.0, 1.0) = 0.16;
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float hurt : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;
varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 1.8);
	float drift = 0.75 + 0.25 * sin(rest.y * 9.0 - TIME * 0.9 + sin(rest.x * 7.0 + TIME * 0.4));
	ALBEDO = tint * (0.35 + 0.65 * dot(COLOR.rgb, vec3(0.33)));
	EMISSION = tint * (0.05 + edge * 0.22) * drift;
	ROUGHNESS = 1.0;
	ALPHA = clamp((body + edge * 0.6) * drift * smoothstep(0.02, 0.8, rest.y + 0.1), 0.0, 1.0) * (1.0 - fade) * (1.0 - heat * 0.0 - hurt * 0.0);
}
