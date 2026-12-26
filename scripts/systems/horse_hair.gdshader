shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Mane, forelock and tail of the riding horse: cards from tools/build_horse.py, UV.x along the root, UV.y 0 at the root
// and 1 at the tip. The strands are cut out of the card here; they sway, and stream back with `rush` at a gallop.

uniform vec3 colour : source_color = vec3(0.03, 0.025, 0.02);
uniform vec3 tip : source_color = vec3(0.07, 0.05, 0.04);
uniform float dense = 46.0;
instance uniform float rush : hint_range(0.0, 1.0) = 0.0;
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float metre = 1.0 / max(length(MODEL_MATRIX[1].xyz), 0.0001);
	float loose = UV.y * UV.y;
	float t = TIME * (1.6 + rush * 5.0) + UV.x * 4.0 + VERTEX.z * 3.0;
	vec3 sway = vec3(sin(t) * 0.6 + sin(t * 2.3) * 0.25, sin(t * 1.7) * 0.2 * rush, cos(t * 0.8) * 0.4);
	VERTEX += (sway * (0.016 + 0.035 * rush) + vec3(0.0, 0.34, -1.0) * rush * 0.13) * loose * metre;
}

void fragment() {
	float lock = noise(vec2(UV.x * dense * 0.3, UV.y * 2.0));
	float strand = noise(vec2(UV.x * dense, UV.y * 5.0 + lock * 2.0));
	float fine = noise(vec2(UV.x * dense * 3.1, UV.y * 9.0));
	float keep = lock * 0.45 + strand * 0.4 + fine * 0.15;
	float thin = mix(0.12, 0.66, pow(UV.y, 1.6));
	if (keep < thin || hash(UV * 91.0) < fade) {
		discard;
	}
	vec3 c = mix(colour, tip, UV.y * 0.8) * mix(0.55, 1.35, strand * 0.6 + fine * 0.4);
	ALBEDO = c;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.42;
	SPECULAR = 0.4;
	BACKLIGHT = c * 0.5;
	AO = mix(0.7, 1.0, UV.y);
}
