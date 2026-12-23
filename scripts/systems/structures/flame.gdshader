shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// One fire on one upright card (FireLight.flame_mesh): tongues that climb, split and tear off, made of moving
// noise, so no two fires and no two moments look the same. Premultiplied alpha lets the body of the flame
// cover what is behind it a little, which is what keeps it a flame in daylight instead of an orange wash.

const vec2 CARD = vec2(1.6, 1.4); // must match FireLight.CARD: the flame proper is 1 x 1 inside it

uniform vec3 edge_colour : source_color = vec3(1.0, 0.16, 0.015);
uniform vec3 body_colour : source_color = vec3(1.0, 0.45, 0.07);
uniform vec3 core_colour : source_color = vec3(1.0, 0.80, 0.42);
uniform float brightness = 2.6;

varying flat vec2 fire; // x: a number of its own for each fire, y: how fast it burns

float hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell) + 32768) * uvec2(1597334673u, 3812015801u);
	return float((q.x ^ q.y) * 1597334673u) / 4294967295.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float tall = length(MODEL_MATRIX[1].xyz);
	// a small flame flickers, a great one rolls
	fire = vec2(fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 437.5) * 60.0, 1.0 / sqrt(max(tall, 0.12)));
	// Faces the camera but stays upright, and keeps the node's own scale.
	mat4 card = mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]);
	card[0] *= length(MODEL_MATRIX[0].xyz);
	card[1] *= tall;
	MODELVIEW_MATRIX = VIEW_MATRIX * card;
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * CARD.x, (1.0 - UV.y) * CARD.y);
	float t = TIME * fire.y;
	// Broad sway first, growing with height, then a finer tear on top of it.
	float sway = noise(vec2(p.x * 1.6 + fire.x, p.y * 1.7 - t * 1.5)) - 0.5;
	float lick = noise(vec2(p.x * 5.0 - fire.x, p.y * 3.1 - t * 2.5)) - 0.5;
	float x = p.x + (sway * 0.62 + lick * 0.24) * smoothstep(0.0, 0.7, p.y);
	// Three tongues side by side out of one bed, the middle one tallest; each breathes on its own.
	float body = 0.0;
	for (int i = 0; i < 3; i++) {
		float side = float(i) - 1.0;
		float breath = noise(vec2(t * 1.3 + float(i) * 17.0, fire.x));
		float height = (side == 0.0 ? 0.95 : 0.55) * (0.72 + 0.5 * breath);
		float y = p.y / height;
		float width = (side == 0.0 ? 0.27 : 0.2) * pow(max(1.0 - y, 0.0), 0.75) * (0.62 + 0.75 * smoothstep(0.0, 0.3, y));
		float d = 1.0 - abs(x - side * 0.17 * (1.0 - 0.5 * y)) / max(width, 0.001);
		body = max(body, d * step(y, 1.0));
	}
	// Holes and ragged edges, more of them the higher it climbs.
	float tear = noise(vec2(p.x * 7.5 + fire.x * 2.0, p.y * 4.2 - t * 3.3)) * 0.65
			+ noise(vec2(p.x * 15.0, p.y * 8.5 - t * 4.6 + fire.x)) * 0.35;
	float heat = clamp(body * 1.25 - tear * mix(0.25, 1.15, smoothstep(0.05, 0.95, p.y)), 0.0, 1.0);
	float shape = smoothstep(0.02, 0.30, heat) * smoothstep(0.0, 0.07, p.y);
	vec3 colour = mix(edge_colour, body_colour, smoothstep(0.05, 0.42, heat));
	colour = mix(colour, core_colour, smoothstep(0.38, 0.95, heat) * (1.0 - 0.55 * smoothstep(0.2, 0.9, p.y)));
	float haze = exp(-length(VERTEX) * 0.0035);
	ALBEDO = colour * shape * haze * brightness * (0.45 + 0.75 * heat);
	ALPHA = shape * haze * (0.35 + 0.45 * heat);
}
