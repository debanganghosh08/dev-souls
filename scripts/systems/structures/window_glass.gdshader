shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The panes of a window with a fire behind it (kit_forms.gd "glow"): old green glass in diamonds of lead. By day the
// room is darker than the sky and the glass shows the sky; as the light goes the fire comes through, brightest low in
// the window, a little different in every pane and never quite still. Mapped in world space along the wall's face.

// 0..1 how much daylight there is outside (project.godot [shader_globals], written by daynight.gd).
global uniform float daylight;

uniform vec3 fire : source_color = vec3(1.0, 0.44, 0.12);
uniform vec3 glass : source_color = vec3(0.13, 0.17, 0.15);
uniform float strength = 2.6;
uniform float by_day = 0.015;     // share of the fire still seen at noon
uniform float pane = 0.17;        // metres from lead to lead
uniform float lead = 0.075;       // width of the lead as a share of a pane

varying vec3 v_world;
varying vec3 v_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 along = normalize(cross(vec3(0.0, 1.0, 0.0), normalize(v_normal) + vec3(0.0001, 0.0, 0.0)));
	vec2 at = vec2(dot(v_world, along), v_world.y * 0.72);
	vec2 grid = vec2(at.x + at.y, at.x - at.y) / (pane * 1.414);
	vec2 cell = floor(grid);
	vec2 in_cell = abs(fract(grid) - 0.5) * 2.0;
	// The lead keeps its width up close and fades into its own average far off, where it would only shimmer.
	float px = max(length(fwidth(grid)), 0.0001);
	float bar = smoothstep(1.0 - lead * 2.0 - px, 1.0 - lead * 2.0 + px, max(in_cell.x, in_cell.y));
	bar = mix(bar, lead * 2.0, smoothstep(0.35, 0.9, px));
	float own = hash21(cell);
	float flicker = 0.90 + 0.07 * sin(TIME * 2.3 + v_world.x * 0.7) + 0.05 * sin(TIME * 5.9 + v_world.z * 1.3);
	float through = mix(1.0, by_day, smoothstep(0.05, 0.6, daylight));

	ALBEDO = mix(glass * (0.35 + 0.5 * own), vec3(0.035, 0.036, 0.038), bar);
	// Each quarry was set by hand at its own small angle, so each shows another piece of sky.
	vec3 tilt = vec3(own - 0.5, hash21(cell + 7.3) - 0.5, 0.0) * 0.10 * (1.0 - bar);
	NORMAL = normalize(NORMAL + tilt);
	ROUGHNESS = mix(0.16, 0.7, bar);
	METALLIC = 0.0;
	SPECULAR = 0.45;
	EMISSION = fire * strength * through * flicker * (0.45 + 0.75 * own) * (1.0 - bar);
}
