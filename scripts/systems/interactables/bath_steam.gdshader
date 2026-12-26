shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Steam over warm water: two layers of soft noise climbing a card that always faces the eye.
uniform float strength = 0.16;
uniform vec3 tint : source_color = vec3(0.62, 0.64, 0.66);
global uniform float daylight;

// Whole numbers: a sine's last digits differ from one side of a cell to the other on some cards.
float hash(vec2 p) {
	ivec2 q = ivec2(p);
	uint h = uint(q.x) * 374761393u + uint(q.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65535.0;
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 to = normalize(vec3(CAMERA_POSITION_WORLD.x - MODEL_MATRIX[3].x, 0.0, CAMERA_POSITION_WORLD.z - MODEL_MATRIX[3].z) + vec3(0.0001, 0.0, 0.0));
	vec3 side = cross(vec3(0.0, 1.0, 0.0), to);
	vec3 at = MODEL_MATRIX[3].xyz + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 at = UV * vec2(2.6, 3.4);
	float n = noise(at + vec2(sin(TIME * 0.3) * 0.3, TIME * 0.42)) * noise(at * 1.9 + vec2(3.1, TIME * 0.7));
	float edge = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x) * smoothstep(0.0, 0.7, UV.y) * smoothstep(1.0, 0.86, UV.y);
	ALBEDO = tint * mix(0.35, 0.9, daylight);
	ALPHA = clamp(n * 2.2 * edge * strength * 2.0, 0.0, 0.6);
}
